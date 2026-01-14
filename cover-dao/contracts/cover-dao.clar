;; CoverDAO - Decentralized Insurance Platform (Pool-based Risk Sharing)
;; Single-contract implementation: no traits, no cross-contract calls.
;; Members contribute STX to a shared pool, purchase cover, and vote on claims.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant ERR-NOT-OWNER u100)
(define-constant ERR-NON-POSITIVE u101)
(define-constant ERR-INSUFFICIENT u102)
(define-constant ERR-NO-POLICY u103)
(define-constant ERR-POLICY-EXPIRED u104)
(define-constant ERR-EXCEEDS-COVERAGE u105)
(define-constant ERR-CLAIM-NOT-FOUND u106)
(define-constant ERR-ALREADY-VOTED u107)
(define-constant ERR-NOT-PENDING u108)
(define-constant ERR-NOT-LOCKED-OVER u109)
(define-constant ERR-PAUSED u110)
(define-constant ERR-ZERO-SHARES u111)
(define-constant ERR-BAD-PARAM u112)

(define-constant STATUS-PENDING u0)
(define-constant STATUS-APPROVED u1)     ;; reached thresholds; payout executed
(define-constant STATUS-REJECTED u2)
(define-constant STATUS-PAID u3)         ;; alias of approved with payout complete
(define-constant STATUS-CANCELLED u4)

(define-constant BPS-DENOM u10000)
(define-constant PERCENT-DENOM u100)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data variables
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-data-var contract-owner principal tx-sender)
(define-data-var paused bool false)

;; Governance/insurance parameters (tunable by owner)
(define-data-var premium-rate-bps uint u500)              ;; 5% of coverage
(define-data-var quorum-percent uint u20)                 ;; 20% of total shares
(define-data-var approval-percent uint u60)               ;; 60% of votes cast
(define-data-var lock-period-blocks uint u10)             ;; blocks to wait before withdraw
(define-data-var max-coverage uint u100000000)            ;; 100 STX in microstacks
(define-data-var voting-period-blocks uint u144)          ;; ~1 day @ 10min blocks

;; Pool accounting (internal)
(define-data-var pool-stx uint u0)                        ;; tracked STX (uSTX)
(define-data-var total-shares uint u0)                    ;; governance/withdraw shares

;; Claim ids
(define-data-var next-claim-id uint u1)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Contributor record
(define-map contributors
  { user: principal }
  { shares: uint, total-contributed: uint, locked-until: uint })

;; Active policy per user (max one for simplicity)
(define-map policies
  { user: principal }
  { coverage: uint, expires-at: uint, premium-paid: uint })

;; Claims by id
(define-map claims
  { id: uint }
  { claimant: principal,
    amount: uint,
    details: (string-ascii 200),
    status: uint,
    approvals: uint,
    rejections: uint,
    filed-at: uint,
    resolved-at: uint })

;; Votes keyed by (claim-id, voter)
(define-map votes
  { id: uint, voter: principal }
  { approve: bool, weight: uint })

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-contract)
  (as-contract tx-sender))

(define-read-only (is-owner (who principal))
  (ok (is-eq who (var-get contract-owner))))

(define-private (assert-not-paused)
  (if (var-get paused)
      (err ERR-PAUSED)
      (ok true)))

(define-private (assert-owner)
  (if (is-eq tx-sender (var-get contract-owner))
      (ok true)
      (err ERR-NOT-OWNER)))

(define-read-only (get-params)
  { owner: (var-get contract-owner),
    paused: (var-get paused),
    premium-rate-bps: (var-get premium-rate-bps),
    quorum-percent: (var-get quorum-percent),
    approval-percent: (var-get approval-percent),
    lock-period-blocks: (var-get lock-period-blocks),
    max-coverage: (var-get max-coverage),
    voting-period-blocks: (var-get voting-period-blocks) })

(define-read-only (get-contributor (user principal))
  (default-to { shares: u0, total-contributed: u0, locked-until: u0 }
    (map-get? contributors { user: user })))

(define-read-only (get-policy (user principal))
  (map-get? policies { user: user }))

(define-read-only (get-claim (id uint))
  (map-get? claims { id: id }))

(define-read-only (get-pool)
  { pool-stx: (var-get pool-stx), total-shares: (var-get total-shares) })

(define-private (mul-div (x uint) (num uint) (den uint))
  (if (is-eq den u0)
      u0
      (/ (* x num) den)))

(define-read-only (now) block-height)

(define-read-only (has-voted (id uint) (who principal))
  (is-some (map-get? votes { id: id, voter: who })))

(define-read-only (is-member (who principal))
  (> (get shares (get-contributor who)) u0))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Admin functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (set-paused (flag bool))
  (begin
    (try! (assert-owner))
    (var-set paused flag)
    (ok flag)))

(define-public (set-params
    (new-premium-rate-bps uint)
    (new-quorum-percent uint)
    (new-approval-percent uint)
    (new-lock-period-blocks uint)
    (new-max-coverage uint)
    (new-voting-period-blocks uint))
  (begin
    (try! (assert-owner))
    (if (> new-approval-percent PERCENT-DENOM) (err ERR-BAD-PARAM) (ok true))
    (if (> new-quorum-percent PERCENT-DENOM) (err ERR-BAD-PARAM) (ok true))
    (var-set premium-rate-bps new-premium-rate-bps)
    (var-set quorum-percent new-quorum-percent)
    (var-set approval-percent new-approval-percent)
    (var-set lock-period-blocks new-lock-period-blocks)
    (var-set max-coverage new-max-coverage)
    (var-set voting-period-blocks new-voting-period-blocks)
    (ok true)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Pool: contribute and withdraw
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (contribute (amount uint))
  (begin
    (try! (assert-not-paused))
    (if (is-eq amount u0) (err ERR-NON-POSITIVE) (ok true))
    (let
      (
        (recipient (get-contract))
        (lock-until (+ block-height (var-get lock-period-blocks)))
        (entry (get-contributor tx-sender))
        (prev-shares (get shares entry))
        (prev-total (get total-contributed entry))
      )
      (match (stx-transfer? amount tx-sender recipient)
        okv
          (begin
            (var-set pool-stx (+ (var-get pool-stx) amount))
            (var-set total-shares (+ (var-get total-shares) amount))
            (map-set contributors { user: tx-sender }
              { shares: (+ prev-shares amount),
                total-contributed: (+ prev-total amount),
                locked-until: lock-until })
            (print { event: "contribute", from: tx-sender, amount: amount })
            (ok (+ prev-shares amount)))
        errv (err ERR-INSUFFICIENT))))

(define-public (withdraw (amount uint))
  (begin
    (try! (assert-not-paused))
    (if (is-eq amount u0) (err ERR-NON-POSITIVE) (ok true))
    (let
      (
        (caller tx-sender)
        (entry (get-contributor caller))
        (shares (get shares entry))
        (locked-until (get locked-until entry))
      )
      (if (< shares amount) (err ERR-INSUFFICIENT)
      (if (< block-height locked-until) (err ERR-NOT-LOCKED-OVER)
      (if (< (var-get pool-stx) amount) (err ERR-INSUFFICIENT)
        (let
          (
            (new-shares (- shares amount))
            (new-pool (- (var-get pool-stx) amount))
          )
          (begin
            (var-set pool-stx new-pool)
            (var-set total-shares (- (var-get total-shares) amount))
            (map-set contributors { user: caller }
              { shares: new-shares,
                total-contributed: (get total-contributed entry),
                locked-until: locked-until })
            (as-contract (stx-transfer? amount tx-sender caller))
            (print { event: "withdraw", to: caller, amount: amount })
            (ok new-shares))))))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Policies and premiums
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (purchase-cover (coverage uint) (duration uint))
  (begin
    (try! (assert-not-paused))
    (if (or (is-eq coverage u0) (is-eq duration u0)) (err ERR-NON-POSITIVE) (ok true))
    (if (> coverage (var-get max-coverage)) (err ERR-EXCEEDS-COVERAGE) (ok true))
    (let
      (
        (rate (var-get premium-rate-bps))
        (premium (mul-div coverage rate BPS-DENOM))
        (recipient (get-contract))
        (expiry (+ block-height duration))
      )
      (match (stx-transfer? premium tx-sender recipient)
        okv
          (begin
            (var-set pool-stx (+ (var-get pool-stx) premium))
            (map-set policies { user: tx-sender }
              { coverage: coverage, expires-at: expiry, premium-paid: premium })
            (print { event: "purchase-cover", who: tx-sender, coverage: coverage, premium: premium, expires: expiry })
            (ok true))
        errv (err ERR-INSUFFICIENT))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Claims and voting
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (file-claim (amount uint) (details (string-ascii 200)))
  (begin
    (try! (assert-not-paused))
    (if (is-eq amount u0) (err ERR-NON-POSITIVE) (ok true))
    (let
      (
        (policy? (map-get? policies { user: tx-sender }))
      )
      (match policy?
        policy
          (begin
            (if (> block-height (get expires-at policy)) (err ERR-POLICY-EXPIRED) (ok true))
            (if (> amount (get coverage policy)) (err ERR-EXCEEDS-COVERAGE) (ok true))
            (let
              (
                (id (var-get next-claim-id))
              )
              (begin
                (map-set claims { id: id }
                  { claimant: tx-sender,
                    amount: amount,
                    details: details,
                    status: STATUS-PENDING,
                    approvals: u0,
                    rejections: u0,
                    filed-at: block-height,
                    resolved-at: u0 })
                (var-set next-claim-id (+ id u1))
                (print { event: "file-claim", id: id, by: tx-sender, amount: amount })
                (ok id))))
        (err (err ERR-NO-POLICY)))))

(define-public (vote-claim (id uint) (approve bool))
  (begin
    (try! (assert-not-paused))
    (let
      (
        (claim? (map-get? claims { id: id }))
      )
      (match claim?
        claim
          (begin
            (if (not (is-eq (get status claim) STATUS-PENDING)) (err ERR-NOT-PENDING) (ok true))
            (if (has-voted id tx-sender) (err ERR-ALREADY-VOTED) (ok true))
            (let
              (
                (entry (get-contributor tx-sender))
                (weight (get shares entry))
              )
              (if (is-eq weight u0)
                  (err ERR-ZERO-SHARES)
                  (begin
                    (map-set votes { id: id, voter: tx-sender } { approve: approve, weight: weight })
                    (if approve
                      (map-set claims { id: id } (merge claim { approvals: (+ (get approvals claim) weight) }))
                      (map-set claims { id: id } (merge claim { rejections: (+ (get rejections claim) weight) })))
                    (print { event: "vote", id: id, voter: tx-sender, approve: approve, weight: weight })
                    (ok weight)))))
        (err (err ERR-CLAIM-NOT-FOUND))))))

(define-read-only (tally (id uint))
  (match (map-get? claims { id: id })
    claim { approvals: (get approvals claim), rejections: (get rejections claim), status: (get status claim) }
    { approvals: u0, rejections: u0, status: u0 }))

(define-private (meets-quorum (votes-weight uint))
  (let ((total (var-get total-shares)) (q (var-get quorum-percent)))
    (>= (* votes-weight PERCENT-DENOM) (* q total))))

(define-private (meets-approval (approvals uint) (votes-weight uint))
  (let ((a (var-get approval-percent)))
    (if (is-eq votes-weight u0)
        false
        (>= (* approvals PERCENT-DENOM) (* a votes-weight)))))

(define-public (finalize-claim (id uint))
  (let
    (
      (claim? (map-get? claims { id: id }))
    )
    (match claim?
      claim
        (begin
          (if (not (is-eq (get status claim) STATUS-PENDING)) (err ERR-NOT-PENDING) (ok true))
          (let
            (
              (approvals (get approvals claim))
              (rejections (get rejections claim))
              (votes-weight (+ approvals rejections))
              (total (var-get total-shares))
              (quorum (meets-quorum votes-weight))
              (approve? (meets-approval approvals votes-weight))
              (deadline (+ (get filed-at claim) (var-get voting-period-blocks)))
            )
            (if (and (not quorum) (> block-height deadline))
                ;; Voting period over: allow rejection if quorum not met
                (begin
                  (map-set claims { id: id } (merge claim { status: STATUS-REJECTED, resolved-at: block-height }))
                  (print { event: "finalize", id: id, outcome: "rejected-timeout" })
                  (ok false))
                (if (and quorum approve?)
                    (let ((payout (min (get amount claim) (var-get pool-stx))) (to (get claimant claim)))
                      (if (is-eq payout u0)
                          (begin
                            (map-set claims { id: id } (merge claim { status: STATUS-APPROVED, resolved-at: block-height }))
                            (print { event: "finalize", id: id, outcome: "approved-no-funds" })
                            (ok true))
                          (begin
                            (var-set pool-stx (- (var-get pool-stx) payout))
                            (as-contract (stx-transfer? payout tx-sender to))
                            (map-set claims { id: id } (merge claim { status: STATUS-PAID, resolved-at: block-height }))
                            (print { event: "finalize", id: id, outcome: "paid", payout: payout })
                            (ok true))))
                    ;; quorum not reached yet, or approvals insufficient
                    (err ERR-NOT-PENDING)))))
      (err (err ERR-CLAIM-NOT-FOUND)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; View helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (policy-active (user principal))
  (match (map-get? policies { user: user })
    p (ok (<= block-height (get expires-at p)))
    (ok false)))

(define-read-only (can-withdraw (user principal) (amount uint))
  (let ((entry (get-contributor user)))
    (ok (and (>= (get shares entry) amount)
             (>= block-height (get locked-until entry))))))

(define-read-only (claim-status (id uint))
  (match (map-get? claims { id: id })
    c (ok (get status c))
    (err ERR-CLAIM-NOT-FOUND)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; End
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
