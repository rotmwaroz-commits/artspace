;; EduVote - E-Voting for Public Schools
;; Single-contract implementation. No cross-contract calls, no traits.

;; Error codes
(define-constant ERR-NOT-INIT u100)
(define-constant ERR-ALREADY-INIT u101)
(define-constant ERR-UNAUTHORIZED u102)
(define-constant ERR-NOT-PARENT u103)
(define-constant ERR-ALREADY-PARENT u104)
(define-constant ERR-BAD-PARAMS u105)
(define-constant ERR-PROP-NOT-FOUND u106)
(define-constant ERR-WINDOW u107)
(define-constant ERR-ALREADY-VOTED u108)
(define-constant ERR-CANCELED u109)
(define-constant ERR-EXECUTED u110)
(define-constant ERR-QUORUM u111)
(define-constant ERR-REJECTED u112)

;; Voting constants
(define-constant VOTE-NO u0)
(define-constant VOTE-YES u1)
(define-constant VOTE-ABSTAIN u2)

;; State
(define-data-var initialized bool false)
(define-data-var owner principal 'SP000000000000000000002Q6VF78)
(define-data-var voting-period uint u0)
(define-data-var min-quorum uint u0)
(define-data-var next-proposal-id uint u1)
(define-data-var total-parents uint u0)

;; Parents map
(define-map parents principal { joined-at: uint, active: bool })

;; Proposals map
(define-map proposals uint {
  proposer: principal,
  title: (string-ascii 64),
  description: (string-ascii 512),
  start-block: uint,
  end-block: uint,
  executed: bool,
  canceled: bool,
  yes: uint,
  no: uint,
  abstain: uint
})

;; Votes map
(define-map votes { id: uint, voter: principal } { choice: uint, weight: uint })

;; Read-only helpers
(define-read-only (is-parent (who principal))
  (match (map-get? parents who) p (get active p) false)
)

(define-read-only (get-config)
  { initialized: (var-get initialized), owner: (var-get owner), voting-period: (var-get voting-period), min-quorum: (var-get min-quorum) }
)

(define-read-only (get-parent (who principal)) (map-get? parents who))
(define-read-only (get-proposal (id uint)) (map-get? proposals id))
(define-read-only (get-vote (id uint) (who principal)) (map-get? votes { id: id, voter: who }))
(define-read-only (now) block-height)

;; Admin
(define-public (init-system (p-voting-period uint) (p-min-quorum uint))
  (if (var-get initialized)
      (err ERR-ALREADY-INIT)
      (if (<= p-voting-period u0)
          (err ERR-BAD-PARAMS)
          (begin
            (var-set voting-period p-voting-period)
            (var-set min-quorum p-min-quorum)
            (var-set owner tx-sender)
            (var-set initialized true)
            (ok true)
          )
      )
  )
)

(define-public (set-params (p-voting-period uint) (p-min-quorum uint))
  (if (not (var-get initialized))
      (err ERR-NOT-INIT)
      (if (not (is-eq tx-sender (var-get owner)))
          (err ERR-UNAUTHORIZED)
          (if (<= p-voting-period u0)
              (err ERR-BAD-PARAMS)
              (begin
                (var-set voting-period p-voting-period)
                (var-set min-quorum p-min-quorum)
                (ok true)
              )
          )
      )
  )
)

(define-public (transfer-ownership (new-owner principal))
  (if (not (var-get initialized))
      (err ERR-NOT-INIT)
      (if (not (is-eq tx-sender (var-get owner)))
          (err ERR-UNAUTHORIZED)
          (begin (var-set owner new-owner) (ok true))
      )
  )
)

;; Parents
(define-public (register-parent)
  (if (not (var-get initialized))
      (err ERR-NOT-INIT)
      (match (map-get? parents tx-sender)
        p (if (get active p)
               (err ERR-ALREADY-PARENT)
               (begin (map-set parents tx-sender { joined-at: block-height, active: true }) (var-set total-parents (+ (var-get total-parents) u1)) (ok true)))
        (begin (map-set parents tx-sender { joined-at: block-height, active: true }) (var-set total-parents (+ (var-get total-parents) u1)) (ok true))
      )
  )
)

(define-public (unregister-parent)
  (if (not (var-get initialized))
      (err ERR-NOT-INIT)
      (match (map-get? parents tx-sender)
        p (if (get active p)
               (begin (map-set parents tx-sender { joined-at: (get joined-at p), active: false }) (var-set total-parents (- (var-get total-parents) u1)) (ok true))
               (err ERR-NOT-PARENT))
        (err ERR-NOT-PARENT)
      )
  )
)

;; Proposals
(define-public (submit-policy (title (string-ascii 64)) (description (string-ascii 512)))
  (if (not (var-get initialized))
      (err ERR-NOT-INIT)
      (if (not (is-parent tx-sender))
          (err ERR-NOT-PARENT)
          (let ((id (var-get next-proposal-id)) (start block-height) (end (+ block-height (var-get voting-period))))
            (begin
              (map-set proposals id { proposer: tx-sender, title: title, description: description, start-block: start, end-block: end, executed: false, canceled: false, yes: u0, no: u0, abstain: u0 })
              (var-set next-proposal-id (+ id u1))
              (ok id)
            )
          )
      )
  )
)

(define-public (cast-vote (id uint) (choice uint))
  (if (not (var-get initialized))
      (err ERR-NOT-INIT)
      (if (not (is-parent tx-sender))
          (err ERR-NOT-PARENT)
          (let ((p-opt (map-get? proposals id)))
            (if (is-none p-opt)
                (err ERR-PROP-NOT-FOUND)
                (let ((p (unwrap-panic p-opt)))
                  (if (or (get canceled p) (get executed p))
                      (err ERR-WINDOW)
                      (if (not (and (>= block-height (get start-block p)) (<= block-height (get end-block p))))
                          (err ERR-WINDOW)
                          (if (not (or (is-eq choice VOTE-YES) (is-eq choice VOTE-NO) (is-eq choice VOTE-ABSTAIN)))
                              (err ERR-BAD-PARAMS)
                              (if (is-some (map-get? votes { id: id, voter: tx-sender }))
                                  (err ERR-ALREADY-VOTED)
                                  (let ((weight u1))
                                    (begin
                                      (map-set votes { id: id, voter: tx-sender } { choice: choice, weight: weight })
                                      (map-set proposals id { proposer: (get proposer p), title: (get title p), description: (get description p), start-block: (get start-block p), end-block: (get end-block p), executed: (get executed p), canceled: (get canceled p), yes: (+ (get yes p) (if (is-eq choice VOTE-YES) weight u0)), no: (+ (get no p) (if (is-eq choice VOTE-NO) weight u0)), abstain: (+ (get abstain p) (if (is-eq choice VOTE-ABSTAIN) weight u0)) })
                                      (ok true)
                                    )
                                  )
                              )
                          )
                      )
                  )
                )
            )
          )
  )
)
)

(define-read-only (can-finalize (id uint))
  (match (map-get? proposals id)
    p (let ((total (+ (+ (get yes p) (get no p)) (get abstain p))) (window-over (>= block-height (get end-block p)))) (and window-over (not (get executed p)) (not (get canceled p)) (>= total (var-get min-quorum)) (> (get yes p) (get no p))))
    false
  )
)

(define-public (finalize (id uint))
  (if (not (var-get initialized))
      (err ERR-NOT-INIT)
      (match (map-get? proposals id)
        p (let ((total (+ (+ (get yes p) (get no p)) (get abstain p))))
            (if (or (get canceled p) (get executed p))
                (err ERR-EXECUTED)
                (if (< block-height (get end-block p))
                    (err ERR-WINDOW)
                    (if (< total (var-get min-quorum))
                        (err ERR-QUORUM)
                        (if (<= (get yes p) (get no p))
                            (err ERR-REJECTED)
                            (begin
                              (map-set proposals id { proposer: (get proposer p), title: (get title p), description: (get description p), start-block: (get start-block p), end-block: (get end-block p), executed: true, canceled: (get canceled p), yes: (get yes p), no: (get no p), abstain: (get abstain p) })
                              (ok true)
                            )
                        )
                    )
                )
            )
        )
        (err ERR-PROP-NOT-FOUND)
      )
  )
)

(define-public (cancel (id uint))
  (if (not (var-get initialized))
      (err ERR-NOT-INIT)
      (match (map-get? proposals id)
        p (if (get executed p)
               (err ERR-EXECUTED)
               (if (get canceled p)
                   (err ERR-CANCELED)
                   (if (or (is-eq tx-sender (get proposer p)) (is-eq tx-sender (var-get owner)))
                       (begin (map-set proposals id { proposer: (get proposer p), title: (get title p), description: (get description p), start-block: (get start-block p), end-block: (get end-block p), executed: (get executed p), canceled: true, yes: (get yes p), no: (get no p), abstain: (get abstain p) }) (ok true))
                       (err ERR-UNAUTHORIZED)
                   )
               )
          )
        (err ERR-PROP-NOT-FOUND)
      )
  )
)

;; Views
(define-read-only (proposal-tally (id uint))
  (match (map-get? proposals id)
    p (some { yes: (get yes p), no: (get no p), abstain: (get abstain p), total: (+ (+ (get yes p) (get no p)) (get abstain p)) })
    none
  )
)

(define-read-only (proposal-window (id uint))
  (match (map-get? proposals id)
    p (some { start: (get start-block p), end: (get end-block p), current: block-height, open: (and (>= block-height (get start-block p)) (<= block-height (get end-block p))) })
    none
  )
)

(define-read-only (parent-can-vote (id uint) (who principal))
  (match (map-get? proposals id)
    p (let ((open (and (>= block-height (get start-block p)) (<= block-height (get end-block p)))))
        (if (not open) false
          (match (map-get? parents who)
            pr (and (get active pr) (is-none (map-get? votes { id: id, voter: who })))
            false
          )
        )
      )
    false
  )
)
)
