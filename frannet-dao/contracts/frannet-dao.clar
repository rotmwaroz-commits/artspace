;; FranNet DAO - Micro-Franchise Ownership
;; Single-contract implementation: DAO membership, governance, franchises, unit purchases,
;; and revenue-per-unit accounting. No cross-contract calls or trait usage.

;; ------------------------------------
;; Constants and Error Codes
;; ------------------------------------
(define-constant ERR-NOT-ADMIN u100)
(define-constant ERR-ALREADY-MEMBER u101)
(define-constant ERR-NOT-MEMBER u102)
(define-constant ERR-INVALID-STAKE u103)
(define-constant ERR-FRANCHISE-NOT-FOUND u200)
(define-constant ERR-FRANCHISE-INACTIVE u201)
(define-constant ERR-INSUFFICIENT-UNITS u202)
(define-constant ERR-INVALID-PARAMS u203)
(define-constant ERR-ALREADY-VOTED u300)
(define-constant ERR-PROPOSAL-NOT-FOUND u301)
(define-constant ERR-VOTING-CLOSED u302)
(define-constant ERR-VOTING-NOT-STARTED u303)
(define-constant ERR-PROPOSAL-EXECUTED u304)
(define-constant ERR-QUORUM-NOT-MET u305)

(define-constant KIND-NOOP u0)         ;; no on-chain effect
(define-constant KIND-ACTIVATE u1)     ;; activate a franchise (franchise-id must be (some ...))
(define-constant KIND-DEACTIVATE u2)   ;; deactivate a franchise (franchise-id must be (some ...))

(define-constant RPU-PRECISION u1000000) ;; precision scale for revenue-per-unit

;; ------------------------------------
;; Data Variables
;; ------------------------------------
(define-data-var dao-admin principal tx-sender)
(define-data-var next-franchise-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var quorum-percent uint u20)         ;; votes needed = total-stake * quorum-percent / 100
(define-data-var proposal-duration uint u720)     ;; blocks
(define-data-var total-stake uint u0)

;; ------------------------------------
;; Data Maps
;; ------------------------------------
(define-map members principal
  {
    stake: uint,
    joined: bool
  }
)

(define-map franchises uint
  {
    name: (string-ascii 48),
    description: (string-ascii 200),
    price-per-unit: uint,
    total-units: uint,
    units-sold: uint,
    active: bool
  }
)

(define-map franchise-stats uint
  {
    revenue-per-unit: uint
  }
)

(define-map holdings { franchise-id: uint, owner: principal }
  {
    units: uint,
    credited-rpu: uint,  ;; snapshot of revenue-per-unit at last sync
    dividends: uint      ;; accumulated, ledgered amount
  }
)

(define-map proposals uint
  {
    title: (string-ascii 80),
    description: (string-ascii 200),
    kind: uint,
    franchise-id: (optional uint),
    proposer: principal,
    start-height: uint,
    end-height: uint,
    yes: uint,
    no: uint,
    executed: bool
  }
)

(define-map votes { proposal-id: uint, voter: principal }
  {
    weight: uint,
    choice: bool
  }
)

;; ------------------------------------
;; Helpers
;; ------------------------------------
(define-read-only (is-admin (who principal))
  (ok (is-eq who (var-get dao-admin)))
)

(define-read-only (is-member (who principal))
  (let ((m (map-get? members who)))
    (ok (is-some m))
  )
)

(define-private (get-proposal-window (pid uint))
  (match (map-get? proposals pid)
    proposal (ok { start: (get start-height proposal), end: (get end-height proposal) })
    (err ERR-PROPOSAL-NOT-FOUND)
  )
)

(define-private (min-quorum (total uint))
  ;; floor(total * quorum-percent / 100)
  (let ((q (var-get quorum-percent)))
    (/ (* total q) u100)
  )
)

;; ------------------------------------
;; Member Management
;; ------------------------------------
(define-public (register-member (initial-stake uint))
  (begin
    (if (is-eq initial-stake u0)
        (err ERR-INVALID-STAKE)
        (ok true))
    (if (is-some (map-get? members tx-sender))
        (err ERR-ALREADY-MEMBER)
        (ok true))
    (map-set members tx-sender { stake: initial-stake, joined: true })
    (var-set total-stake (+ (var-get total-stake) initial-stake))
    (ok { member: tx-sender, stake: initial-stake })
  )
)

(define-public (set-stake (new-stake uint))
  (match (map-get? members tx-sender)
    m (begin
        (let ((old (get stake m)))
          (map-set members tx-sender { stake: new-stake, joined: true })
          (if (> old new-stake)
              (var-set total-stake (- (var-get total-stake) (- old new-stake)))
              (var-set total-stake (+ (var-get total-stake) (- new-stake old))))
          (ok { old: old, new: new-stake })
        )
      )
    (err ERR-NOT-MEMBER)
  )
)

;; ------------------------------------
;; Franchise Management (Admin)
;; ------------------------------------
(define-public (create-franchise
    (name (string-ascii 48))
    (description (string-ascii 200))
    (price-per-unit uint)
    (total-units uint)
  )
  (begin
    (if (is-eq (unwrap-panic (is-admin tx-sender)) false)
        (err ERR-NOT-ADMIN)
        (ok true))
    (let ((id (var-get next-franchise-id)))
      (map-set franchises id
        {
          name: name,
          description: description,
          price-per-unit: price-per-unit,
          total-units: total-units,
          units-sold: u0,
          active: false
        })
      (map-set franchise-stats id { revenue-per-unit: u0 })
      (var-set next-franchise-id (+ id u1))
      (ok id)
    )
  )
)

(define-public (set-franchise-active (id uint) (active bool))
  (begin
    (if (is-eq (unwrap-panic (is-admin tx-sender)) false)
        (err ERR-NOT-ADMIN)
        (ok true))
    (match (map-get? franchises id)
      f (begin
          (map-set franchises id
            {
              name: (get name f),
              description: (get description f),
              price-per-unit: (get price-per-unit f),
              total-units: (get total-units f),
              units-sold: (get units-sold f),
              active: active
            })
          (ok active)
        )
      (err ERR-FRANCHISE-NOT-FOUND)
    )
  )
)

(define-public (update-franchise-meta
    (id uint)
    (name (string-ascii 48))
    (description (string-ascii 200))
    (price-per-unit uint)
  )
  (begin
    (if (is-eq (unwrap-panic (is-admin tx-sender)) false)
        (err ERR-NOT-ADMIN)
        (ok true))
    (match (map-get? franchises id)
      f (begin
          (map-set franchises id
            {
              name: name,
              description: description,
              price-per-unit: price-per-unit,
              total-units: (get total-units f),
              units-sold: (get units-sold f),
              active: (get active f)
            })
          (ok id)
        )
      (err ERR-FRANCHISE-NOT-FOUND)
    )
  )
)

;; ------------------------------------
;; Unit Purchases and Revenue Accounting
;; ------------------------------------
(define-public (buy-units (franchise-id uint) (units uint))
  (if (or (is-eq units u0) (is-eq (is-some (map-get? members tx-sender)) false))
      (err ERR-INVALID-PARAMS)
      (match (map-get? franchises franchise-id)
        f
          (let ((available (- (get total-units f) (get units-sold f))))
            (if (is-eq (get active f) false)
                (err ERR-FRANCHISE-INACTIVE)
                (if (< available units)
                    (err ERR-INSUFFICIENT-UNITS)
                    (let (
                          (hk { franchise-id: franchise-id, owner: tx-sender })
                          (rpu (get revenue-per-unit (unwrap-panic (map-get? franchise-stats franchise-id))))
                         )
                      (match (map-get? holdings hk)
                        h
                          (begin
                            (map-set holdings hk
                              {
                                units: (+ (get units h) units),
                                credited-rpu: rpu,
                                dividends: (get dividends h)
                              })
                            (map-set franchises franchise-id
                              {
                                name: (get name f),
                                description: (get description f),
                                price-per-unit: (get price-per-unit f),
                                total-units: (get total-units f),
                                units-sold: (+ (get units-sold f) units),
                                active: (get active f)
                              })
                            (ok units)
                          )
                        (begin
                          (map-set holdings hk { units: units, credited-rpu: rpu, dividends: u0 })
                          (map-set franchises franchise-id
                            {
                              name: (get name f),
                              description: (get description f),
                              price-per-unit: (get price-per-unit f),
                              total-units: (get total-units f),
                              units-sold: (+ (get units-sold f) units),
                              active: (get active f)
                            })
                          (ok units)
                        )
                      )
                    )
                )
            )
          )
        (err ERR-FRANCHISE-NOT-FOUND)
      )
  )
)

(define-public (record-revenue (franchise-id uint) (amount uint))
  (begin
    (if (is-eq (unwrap-panic (is-admin tx-sender)) false)
        (err ERR-NOT-ADMIN)
        (ok true))
    (match (map-get? franchises franchise-id)
      f (let ((s (unwrap-panic (map-get? franchise-stats franchise-id)))
              (supply (get total-units f)))
          (if (is-eq supply u0)
              (ok u0)
              (let ((delta (/ (* amount RPU-PRECISION) supply)))
                (map-set franchise-stats franchise-id
                  { revenue-per-unit: (+ (get revenue-per-unit s) delta) })
                (ok (get revenue-per-unit (unwrap-panic (map-get? franchise-stats franchise-id))))
              )
          )
        )
      (err ERR-FRANCHISE-NOT-FOUND)
    )
  )
)

(define-public (sync-holding (franchise-id uint))
  (let ((hk { franchise-id: franchise-id, owner: tx-sender }))
    (match (map-get? holdings hk)
      h (let ((fs (unwrap-panic (map-get? franchise-stats franchise-id)))
              (rpu (get revenue-per-unit fs)))
          (let ((delta (/ (* (get units h) (- rpu (get credited-rpu h))) RPU-PRECISION)))
            (map-set holdings hk
              {
                units: (get units h),
                credited-rpu: rpu,
                dividends: (+ (get dividends h) delta)
              })
            (ok delta)
          )
        )
      (err ERR-INVALID-PARAMS)
    )
  )
)

(define-public (claim-dividends (franchise-id uint))
  (let ((hk { franchise-id: franchise-id, owner: tx-sender }))
    (match (map-get? holdings hk)
      h (begin
(ignore (unwrap! (sync-holding franchise-id) u0))
          (let ((h2 (unwrap-panic (map-get? holdings hk))))
            ;; In this simplified design, dividends remain ledgered on-chain without transfer.
            (ok (get dividends h2))
          )
        )
      (err ERR-INVALID-PARAMS)
    )
  )
)

;; ------------------------------------
;; Governance
;; ------------------------------------
(define-public (propose
    (title (string-ascii 80))
    (description (string-ascii 200))
    (kind uint)
    (franchise-id (optional uint))
  )
  (begin
    (if (is-eq (is-some (map-get? members tx-sender)) true)
        (ok true)
        (err ERR-NOT-MEMBER))
    (let ((pid (var-get next-proposal-id))
          (start block-height)
          (end (+ block-height (var-get proposal-duration))))
      (map-set proposals pid
        {
          title: title,
          description: description,
          kind: kind,
          franchise-id: franchise-id,
          proposer: tx-sender,
          start-height: start,
          end-height: end,
          yes: u0,
          no: u0,
          executed: false
        })
      (var-set next-proposal-id (+ pid u1))
      (ok pid)
    )
  )
)

(define-public (vote (proposal-id uint) (choice bool))
  (match (map-get? members tx-sender)
    m (let ((stake (get stake m)))
         (match (map-get? proposals proposal-id)
           p (begin
               (if (< block-height (get start-height p)) (err ERR-VOTING-NOT-STARTED) (ok true))
               (if (> block-height (get end-height p)) (err ERR-VOTING-CLOSED) (ok true))
               (if (is-some (map-get? votes { proposal-id: proposal-id, voter: tx-sender }))
                   (err ERR-ALREADY-VOTED)
                   (ok true))
               (map-set votes { proposal-id: proposal-id, voter: tx-sender }
                 { weight: stake, choice: choice })
               (if choice
                   (map-set proposals proposal-id
                     {
                       title: (get title p),
                       description: (get description p),
                       kind: (get kind p),
                       franchise-id: (get franchise-id p),
                       proposer: (get proposer p),
                       start-height: (get start-height p),
                       end-height: (get end-height p),
                       yes: (+ (get yes p) stake),
                       no: (get no p),
                       executed: (get executed p)
                     })
                   (map-set proposals proposal-id
                     {
                       title: (get title p),
                       description: (get description p),
                       kind: (get kind p),
                       franchise-id: (get franchise-id p),
                       proposer: (get proposer p),
                       start-height: (get start-height p),
                       end-height: (get end-height p),
                       yes: (get yes p),
                       no: (+ (get no p) stake),
                       executed: (get executed p)
                     }))
               (ok stake)
             )
           (err ERR-PROPOSAL-NOT-FOUND)
         )
       )
    (err ERR-NOT-MEMBER)
  )
)

(define-public (finalize-proposal (proposal-id uint))
  (match (map-get? proposals proposal-id)
    p (begin
        (if (get executed p) (err ERR-PROPOSAL-EXECUTED) (ok true))
        (if (<= block-height (get end-height p)) (err ERR-VOTING-CLOSED) (ok true))
        (let ((total (+ (get yes p) (get no p)))
              (needed (min-quorum (var-get total-stake))))
          (if (< total needed) (err ERR-QUORUM-NOT-MET) (ok true))
          (let ((passed (> (get yes p) (get no p))))
            (if passed
                (begin
                  ;; Execute minimal effects for specific kinds
                  (if (and (is-eq (get kind p) KIND-ACTIVATE) (is-some (get franchise-id p)))
                      (ignore (set-franchise-active (unwrap-panic (get franchise-id p)) true))
                      (ok true))
                  (if (and (is-eq (get kind p) KIND-DEACTIVATE) (is-some (get franchise-id p)))
                      (ignore (set-franchise-active (unwrap-panic (get franchise-id p)) false))
                      (ok true))
                )
                (ok false))
            (map-set proposals proposal-id
              {
                title: (get title p),
                description: (get description p),
                kind: (get kind p),
                franchise-id: (get franchise-id p),
                proposer: (get proposer p),
                start-height: (get start-height p),
                end-height: (get end-height p),
                yes: (get yes p),
                no: (get no p),
                executed: true
              })
            (ok passed)
          )
        )
      )
    (err ERR-PROPOSAL-NOT-FOUND)
  )
)

;; ------------------------------------
;; Read-Only Views
;; ------------------------------------
(define-read-only (get-member (who principal))
  (default-to { stake: u0, joined: false } (map-get? members who))
)

(define-read-only (get-franchise (id uint))
  (default-to
    {
      name: "",
      description: "",
      price-per-unit: u0,
      total-units: u0,
      units-sold: u0,
      active: false
    }
    (map-get? franchises id)
  )
)

(define-read-only (get-franchise-stats (id uint))
  (default-to { revenue-per-unit: u0 } (map-get? franchise-stats id))
)

(define-read-only (get-holding (franchise-id uint) (owner principal))
  (default-to { units: u0, credited-rpu: u0, dividends: u0 }
    (map-get? holdings { franchise-id: franchise-id, owner: owner }))
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-quorum-percent)
  (var-get quorum-percent)
)

(define-public (set-quorum-percent (q uint))
  (begin
    (if (is-eq (unwrap-panic (is-admin tx-sender)) false)
        (err ERR-NOT-ADMIN)
        (ok true))
    (if (> q u100) (err ERR-INVALID-PARAMS) (ok true))
    (var-set quorum-percent q)
    (ok q)
  )
)

(define-read-only (constants)
  {
    rpu-precision: RPU-PRECISION,
    proposal-duration: (var-get proposal-duration),
    quorum-percent: (var-get quorum-percent)
  }
)
