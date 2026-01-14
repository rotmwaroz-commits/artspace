;; FoodNet - Blockchain Local Food Co-ops (Shared governance of groceries)
;; Single-contract design: no cross-contract calls, no traits.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants (errors, limits, kinds)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant ERR-ALREADY-MEMBER u100)
(define-constant ERR-NOT-MEMBER u101)
(define-constant ERR-INACTIVE u102)
(define-constant ERR-AMOUNT-ZERO u103)

(define-constant ERR-PROPOSAL-NOT-FOUND u200)
(define-constant ERR-ALREADY-VOTED u201)
(define-constant ERR-PROPOSAL-CLOSED u202)
(define-constant ERR-PROPOSAL-EXECUTED u203)
(define-constant ERR-DURATION-OUT-OF-RANGE u204)
(define-constant ERR-KIND-INVALID u205)

(define-constant ERR-ITEM-NOT-FOUND u300)

(define-constant MIN-DURATION u10)     ;; minimum voting window in blocks
(define-constant MAX-DURATION u10080)  ;; ~1 week at 1 block/minute

;; Proposal kinds
(define-constant KIND-ADD-ITEM u1)
(define-constant KIND-RESTOCK u2)
(define-constant KIND-UPDATE-PRICE u3)
(define-constant KIND-REMOVE-ITEM u4)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data model
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Members: principal -> tuple
(define-map members
  principal
  { joined-height: uint,
    active: bool,
    credits: uint })

;; Items: item-id -> tuple
(define-map items
  uint
  { name: (string-ascii 64),
    unit: (string-ascii 32),
    quantity: uint,
    price: uint })

;; Proposals: proposal-id -> tuple
(define-map proposals
  uint
  { proposer: principal,
    kind: uint,
    description: (string-ascii 128),
    item-id: (optional uint),
    name: (optional (string-ascii 64)),
    unit: (optional (string-ascii 32)),
    qty: (optional uint),
    price: (optional uint),
    yes: uint,
    no: uint,
    executed: bool })

;; Votes: composite key -> bool (support=true/false)
(define-map votes
  { proposal-id: uint, voter: principal }
  bool)

;; Sequence counters and parameters
(define-data-var next-item-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var quorum-pct uint u20) ;; default 20%
(define-data-var active-members uint u0)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Read-only helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (is-member (who principal))
  (is-some (map-get? members who)))

(define-read-only (is-active (who principal))
  (match (map-get? members who)
    m (get active m)
    false))

(define-read-only (get-member (who principal))
  (map-get? members who))

(define-read-only (get-item (id uint))
  (map-get? items id))

(define-read-only (get-proposal (pid uint))
  (map-get? proposals pid))

(define-read-only (get-counts)
  { next-item-id: (var-get next-item-id),
    next-proposal-id: (var-get next-proposal-id),
    active-members: (var-get active-members),
    quorum-pct: (var-get quorum-pct) })

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Internal helpers (private)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-private (ceil-div-100 (n uint) (pct uint))
  ;; returns ceil(n * pct / 100)
  (if (is-eq pct u0)
      u0
      (/ (+ (* n pct) u99) u100)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Membership & credits
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (join)
  (begin
    (match (map-get? members tx-sender)
      m
      (if (get active m)
          (err ERR-ALREADY-MEMBER)
          (begin
            (map-set members tx-sender
              { joined-height: (get joined-height m),
                active: true,
                credits: (get credits m) })
            (var-set active-members (+ (var-get active-members) u1))
            (ok true)))
      (begin
        (map-set members tx-sender
          { joined-height: u0,
            active: true,
            credits: u0 })
        (var-set active-members (+ (var-get active-members) u1))
        (ok true)))))

(define-public (leave)
  (begin
    (match (map-get? members tx-sender)
      m
      (if (get active m)
          (begin
            (map-set members tx-sender
              { joined-height: (get joined-height m),
                active: false,
                credits: (get credits m) })
            (var-set active-members (if (> (var-get active-members) u0)
                                        (- (var-get active-members) u1)
                                        u0))
            (ok true))
          (err ERR-INACTIVE))
      (err ERR-NOT-MEMBER))) )

(define-public (add-credits (amount uint))
  (begin
    (if (<= amount u0) (err ERR-AMOUNT-ZERO)
      (match (map-get? members tx-sender)
        m
        (if (get active m)
            (begin
              (map-set members tx-sender
                { joined-height: (get joined-height m),
                  active: true,
                  credits: (+ (get credits m) amount) })
              (ok (+ (get credits m) amount)))
            (err ERR-INACTIVE))
        (err ERR-NOT-MEMBER)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Proposals: submit, vote, execute
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (submit-proposal
    (kind uint)
    (item-id (optional uint))
    (name (optional (string-ascii 64)))
    (unit (optional (string-ascii 32)))
    (qty (optional uint))
    (price (optional uint))
    (duration uint)
    (description (string-ascii 128)))
  (begin
    (match (map-get? members tx-sender)
      m
      (if (not (get active m))
          (err ERR-INACTIVE)
          (begin
            (let ((pid (var-get next-proposal-id)))
              ;; Validate by kind
              (begin
                  (if (is-eq kind KIND-ADD-ITEM)
                      (begin
                        (asserts! (is-some name) (err ERR-KIND-INVALID))
                        (asserts! (is-some unit) (err ERR-KIND-INVALID))
                        (asserts! (is-some qty) (err ERR-KIND-INVALID))
                        (asserts! (is-some price) (err ERR-KIND-INVALID))
                        true)
                      true)
                  (if (is-eq kind KIND-RESTOCK)
                      (asserts! (is-some item-id) (err ERR-KIND-INVALID))
                      true)
                  (if (is-eq kind KIND-UPDATE-PRICE)
                      (begin
                        (asserts! (is-some item-id) (err ERR-KIND-INVALID))
                        (asserts! (is-some price) (err ERR-KIND-INVALID))
                        true)
                      true)
                  (if (is-eq kind KIND-REMOVE-ITEM)
                      (asserts! (is-some item-id) (err ERR-KIND-INVALID))
                      true)
                  (asserts! (or (is-eq kind KIND-ADD-ITEM)
                                (is-eq kind KIND-RESTOCK)
                                (is-eq kind KIND-UPDATE-PRICE)
                                (is-eq kind KIND-REMOVE-ITEM))
                           (err ERR-KIND-INVALID))
                  (map-set proposals pid
                    { proposer: tx-sender,
                      kind: kind,
                      description: description,
                      item-id: item-id,
                      name: name,
                      unit: unit,
                      qty: qty,
                      price: price,
                      yes: u0,
                      no: u0,
                      executed: false })
                  (var-set next-proposal-id (+ pid u1))
                  (ok pid))))))
      (err ERR-NOT-MEMBER)))
)

(define-public (vote (pid uint) (support bool))
  (begin
    (match (map-get? members tx-sender)
      m
      (if (not (get active m))
          (err ERR-INACTIVE)
          (let ((prop-opt (map-get? proposals pid)))
          (match prop-opt p
            (let (
              (already (map-get? votes { proposal-id: pid, voter: tx-sender }))
              )
              (if (is-some already)
                  (err ERR-ALREADY-VOTED)
                  (begin
                    (map-set votes { proposal-id: pid, voter: tx-sender } support)
                    (if support
                        (map-set proposals pid
                              { proposer: (get proposer p),
                                kind: (get kind p),
                                description: (get description p),
                                item-id: (get item-id p),
                                name: (get name p),
                                unit: (get unit p),
                                qty: (get qty p),
                                price: (get price p),
                                yes: (+ (get yes p) u1),
                                no: (get no p),
                                executed: (get executed p) })
                        (map-set proposals pid
                              { proposer: (get proposer p),
                                kind: (get kind p),
                                description: (get description p),
                                item-id: (get item-id p),
                                name: (get name p),
                                unit: (get unit p),
                                qty: (get qty p),
                                price: (get price p),
                                yes: (get yes p),
                                no: (+ (get no p) u1),
                                executed: (get executed p) }))
                    (ok { yes: (get yes (unwrap! (map-get? proposals pid) (err ERR-PROPOSAL-NOT-FOUND))),
                          no: (get no (unwrap! (map-get? proposals pid) (err ERR-PROPOSAL-NOT-FOUND))) })))) )
            (err ERR-PROPOSAL-NOT-FOUND)))
      (err ERR-NOT-MEMBER)))
))


(define-public (execute (pid uint))
  (let ((prop-opt (map-get? proposals pid)))
    (match prop-opt p
      (begin
        (if (get executed p) (err ERR-PROPOSAL-EXECUTED)
          (let ((members (var-get active-members))
                (pct (var-get quorum-pct))
                (yes (get yes p))
                (no (get no p)))
            (let ((threshold (ceil-div-100 members pct)))
                  (if (and (>= yes threshold) (> yes no))
                      (begin
                        ;; Apply effect by kind
                        (if (is-eq (get kind p) KIND-ADD-ITEM)
                            (let ((new-id (var-get next-item-id))
                                  (n (unwrap! (get name p) (err ERR-KIND-INVALID)))
                                  (u (unwrap! (get unit p) (err ERR-KIND-INVALID)))
                                  (q (unwrap! (get qty p) (err ERR-KIND-INVALID)))
                                  (pr (unwrap! (get price p) (err ERR-KIND-INVALID))))
                              (begin
                                (map-set items new-id
                                  { name: n, unit: u, quantity: q, price: pr })
                                (var-set next-item-id (+ new-id u1))))
                            true)
                        (if (is-eq (get kind p) KIND-RESTOCK)
                            (let ((iid (unwrap! (get item-id p) (err ERR-KIND-INVALID)))
                                  (q (unwrap! (get qty p) (err ERR-KIND-INVALID))))
                              (let ((item-opt (map-get? items iid)))
                                (match item-opt it
                                  (map-set items iid
                                    { name: (get name it),
                                      unit: (get unit it),
                                      quantity: (+ (get quantity it) q),
                                      price: (get price it) })
                                  (err ERR-ITEM-NOT-FOUND))))
                            true)
                        (if (is-eq (get kind p) KIND-UPDATE-PRICE)
                            (let ((iid (unwrap! (get item-id p) (err ERR-KIND-INVALID)))
                                  (pr (unwrap! (get price p) (err ERR-KIND-INVALID))))
                              (let ((item-opt (map-get? items iid)))
                                (match item-opt it
                                  (map-set items iid
                                    { name: (get name it),
                                      unit: (get unit it),
                                      quantity: (get quantity it),
                                      price: pr })
                                  (err ERR-ITEM-NOT-FOUND))))
                            true)
                        (if (is-eq (get kind p) KIND-REMOVE-ITEM)
                            (let ((iid (unwrap! (get item-id p) (err ERR-KIND-INVALID))))
                              (let ((item-opt (map-get? items iid)))
                                (match item-opt it
                                  (begin (map-delete items iid) true)
                                  (err ERR-ITEM-NOT-FOUND))))
                            true)
                        ;; Mark proposal executed
                        (map-set proposals pid
                          { proposer: (get proposer p),
                            kind: (get kind p),
                            description: (get description p),
                            item-id: (get item-id p),
                            name: (get name p),
                            unit: (get unit p),
                            qty: (get qty p),
                            price: (get price p),
                            yes: (get yes p),
                            no: (get no p),
                            executed: true })
                        (ok true))
                      (err ERR-PROPOSAL-CLOSED))))
      (err ERR-PROPOSAL-NOT-FOUND))))
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Convenience getters / views
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (quorum-threshold)
  (ceil-div-100 (var-get active-members) (var-get quorum-pct)))

(define-read-only (proposal-open? (pid uint))
  (let ((p (map-get? proposals pid)))
    (match p pr
      (not (get executed pr))
      false)))

(define-read-only (member-credits (who principal))
  (let ((m (map-get? members who)))
    (match m v (get credits v) u0)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; End of FoodNet
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; title: foodnet
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

