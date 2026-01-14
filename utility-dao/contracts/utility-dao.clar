;; UtilityDAO - Local Utility DAO for shared power/water systems
;; One-contract implementation. No cross-contract calls, no traits.
;; Clarity version declared in Clarinet.toml (v3), compatible with v2 features used here.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants and error codes
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant ERR-NOT-INIT u100)
(define-constant ERR-ALREADY-INIT u101)
(define-constant ERR-UNAUTHORIZED u102)
(define-constant ERR-NOT-MEMBER u103)
(define-constant ERR-ALREADY-MEMBER u104)
(define-constant ERR-NOT-ACTIVE u105)
(define-constant ERR-PROPOSAL-NOT-FOUND u106)
(define-constant ERR-WINDOW u107)
(define-constant ERR-ALREADY-VOTED u108)
(define-constant ERR-CANCELED u109)
(define-constant ERR-EXECUTED u110)
(define-constant ERR-QUORUM u111)
(define-constant ERR-REJECTED u112)
(define-constant ERR-TOO-MUCH u113)
(define-constant ERR-INSUFFICIENT-FUNDS u114)
(define-constant ERR-BAD-PARAMS u115)

;; Utility types
(define-constant UTILITY-POWER u0)
(define-constant UTILITY-WATER u1)

;; Vote choices
(define-constant VOTE-NO u0)
(define-constant VOTE-YES u1)
(define-constant VOTE-ABSTAIN u2)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data variables and maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-data-var initialized bool false)
(define-data-var owner principal 'SP000000000000000000002Q6VF78)

;; Governance parameters (owner/admin adjustable)
(define-data-var voting-period uint u0)              ;; blocks
(define-data-var min-quorum uint u0)                 ;; absolute number of votes (yes+no+abstain)
(define-data-var membership-fee uint u0)             ;; STX to deposit on join
(define-data-var max-disbursement uint u0)           ;; max STX per proposal

(define-data-var next-proposal-id uint u1)
(define-data-var total-members uint u0)

;; Members: principal -> {joined-at, voting-power, is-admin, active}
(define-map members principal
  {
    joined-at: uint,
    voting-power: uint,
    is-admin: bool,
    active: bool
  }
)

;; Proposals: id -> tuple
(define-map proposals uint
  {
    proposer: principal,
    title: (string-ascii 64),
    description: (string-ascii 512),
    utility-type: uint,            ;; UTILITY-POWER or UTILITY-WATER
    amount: uint,                  ;; requested STX
    recipient: principal,
    start-block: uint,
    end-block: uint,
    executed: bool,
    canceled: bool,
    yes-votes: uint,
    no-votes: uint,
    abstain-votes: uint
  }
)

;; Votes: (proposal-id, voter) -> {choice, weight}
(define-map votes
  {
    id: uint,
    voter: principal
  }
  {
    choice: uint,
    weight: uint
  }
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (is-initialized)
  (ok (var-get initialized))
)

(define-read-only (is-admin (who principal))
  (match (map-get? members who)
    some-member (ok (get is-admin some-member))
    (ok false)
  )
)

(define-read-only (is-active-member (who principal))
  (match (map-get? members who)
    some-member (ok (and (get active some-member) (> (get voting-power some-member) u0)))
    (ok false)
  )
)

(define-read-only (get-config)
  (ok {
    initialized: (var-get initialized),
    voting-period: (var-get voting-period),
    min-quorum: (var-get min-quorum),
    membership-fee: (var-get membership-fee),
    max-disbursement: (var-get max-disbursement)
  })
)

(define-read-only (get-total-members)
  (ok (var-get total-members))
)

(define-read-only (get-member (who principal))
  (ok (map-get? members who))
)

(define-read-only (get-proposal (id uint))
  (ok (map-get? proposals id))
)

(define-read-only (get-vote (id uint) (who principal))
  (ok (map-get? votes { id: id, voter: who }))
)

(define-read-only (get-treasury-balance)
  (ok (stx-get-balance (as-contract tx-sender)))
)

(define-read-only (now)
  (ok block-height)
)

(define-private (assert-initialized)
  (if (var-get initialized)
      (ok true)
      (err ERR-NOT-INIT))
)

(define-private (only-admin (who principal))
  (match (map-get? members who)
    some-member (if (get is-admin some-member)
                    (ok true)
                    (err ERR-UNAUTHORIZED))
    (err ERR-UNAUTHORIZED)
  )
)

(define-private (only-active-member (who principal))
  (match (map-get? members who)
    some-member (if (and (get active some-member) (> (get voting-power some-member) u0))
                    (ok true)
                    (err ERR-NOT-ACTIVE))
    (err ERR-NOT-MEMBER)
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Administrative functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (init-dao (p-voting-period uint) (p-min-quorum uint) (p-membership-fee uint) (p-max-disbursement uint))
  (begin
    (asserts! (not (var-get initialized)) (err ERR-ALREADY-INIT))
    (asserts! (not (or (is-eq p-voting-period u0) (is-eq p-max-disbursement u0))) (err ERR-BAD-PARAMS))
    (var-set voting-period p-voting-period)
    (var-set min-quorum p-min-quorum)
    (var-set membership-fee p-membership-fee)
    (var-set max-disbursement p-max-disbursement)
    (var-set owner tx-sender)
    ;; make the initializer the first admin member with voting-power 1
    (map-set members tx-sender
      {
        joined-at: block-height,
        voting-power: u1,
        is-admin: true,
        active: true
      }
    )
    (var-set total-members u1)
    (var-set initialized true)
    (ok true)
  )
)

(define-public (set-params (p-voting-period uint) (p-min-quorum uint) (p-membership-fee uint) (p-max-disbursement uint))
  (begin
    (unwrap! (assert-initialized) ERR-NOT-INIT)
    (unwrap! (only-admin tx-sender) ERR-UNAUTHORIZED)
    (asserts! (not (or (is-eq p-voting-period u0) (is-eq p-max-disbursement u0))) (err ERR-BAD-PARAMS))
    (var-set voting-period p-voting-period)
    (var-set min-quorum p-min-quorum)
    (var-set membership-fee p-membership-fee)
    (var-set max-disbursement p-max-disbursement)
    (ok true)
  )
)

(define-public (set-admin (who principal) (flag bool))
  (begin
    (unwrap! (assert-initialized) ERR-NOT-INIT)
    (unwrap! (only-admin tx-sender) ERR-UNAUTHORIZED)
    (match (map-get? members who)
      none (err ERR-NOT-MEMBER)
      some-member (begin
        (map-set members who {
          joined-at: (get joined-at some-member),
          voting-power: (get voting-power some-member),
          is-admin: flag,
          active: (get active some-member)
        })
        (ok true)
      )
    )
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Membership & treasury
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (join-dao)
  (begin
    (unwrap! (assert-initialized) ERR-NOT-INIT)
    (match (map-get? members tx-sender)
      some-member (asserts! (not (get active some-member)) (err ERR-ALREADY-MEMBER))
      none true
    )
    (if (> (var-get membership-fee) u0)
      (unwrap! (stx-transfer? (var-get membership-fee) tx-sender (as-contract tx-sender)) ERR-INSUFFICIENT-FUNDS)
      true
    )
    (map-set members tx-sender {
      joined-at: block-height,
      voting-power: u1,
      is-admin: false,
      active: true
    })
    (var-set total-members (+ (var-get total-members) u1))
    (ok true)
  )
)

(define-public (leave-dao)
  (begin
    (unwrap! (assert-initialized) ERR-NOT-INIT)
    (unwrap! (only-active-member tx-sender) ERR-NOT-ACTIVE)
    (map-set members tx-sender {
      joined-at: block-height,
      voting-power: u0,
      is-admin: false,
      active: false
    })
    (var-set total-members (- (var-get total-members) u1))
    (ok true)
  )
)

(define-public (deposit (amount uint))
  (begin
    (unwrap! (assert-initialized) ERR-NOT-INIT)
    (asserts! (> amount u0) (err ERR-BAD-PARAMS))
    (unwrap! (stx-transfer? amount tx-sender (as-contract tx-sender)) ERR-INSUFFICIENT-FUNDS)
    (ok true)
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Proposals & voting
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (propose (title (string-ascii 64)) (description (string-ascii 512)) (utility-type uint) (recipient principal) (amount uint))
  (begin
    (unwrap! (assert-initialized) ERR-NOT-INIT)
    (unwrap! (only-active-member tx-sender) ERR-NOT-ACTIVE)
    (asserts! (and (> amount u0) (<= amount (var-get max-disbursement))) (err ERR-TOO-MUCH))
    (asserts! (or (is-eq utility-type UTILITY-POWER) (is-eq utility-type UTILITY-WATER)) (err ERR-BAD-PARAMS))
    (let ((id (var-get next-proposal-id))
          (start block-height)
          (end (+ block-height (var-get voting-period))))
      (begin
        (map-set proposals id {
          proposer: tx-sender,
          title: title,
          description: description,
          utility-type: utility-type,
          amount: amount,
          recipient: recipient,
          start-block: start,
          end-block: end,
          executed: false,
          canceled: false,
          yes-votes: u0,
          no-votes: u0,
          abstain-votes: u0
        })
        (var-set next-proposal-id (+ id u1))
        (ok id)
      )
    )
  )
)

(define-public (vote (id uint) (choice uint))
  (begin
    (unwrap! (assert-initialized) ERR-NOT-INIT)
    (unwrap! (only-active-member tx-sender) ERR-NOT-ACTIVE)
    (match (map-get? proposals id)
      none (err ERR-PROPOSAL-NOT-FOUND)
      p (begin
          (asserts! (not (or (get canceled p) (get executed p))) (err ERR-WINDOW))
          (asserts! (and (>= block-height (get start-block p)) (<= block-height (get end-block p))) (err ERR-WINDOW))
          (asserts! (or (is-eq choice VOTE-YES) (is-eq choice VOTE-NO) (is-eq choice VOTE-ABSTAIN)) (err ERR-BAD-PARAMS))
          (match (map-get? votes { id: id, voter: tx-sender })
            some-vote (err ERR-ALREADY-VOTED)
            none (let ((weight (unwrap-panic (match (map-get? members tx-sender)
                                              m (some (get voting-power m))
                                              none none))))
                   (begin
                     (map-set votes { id: id, voter: tx-sender } { choice: choice, weight: weight })
                     (map-set proposals id {
                       proposer: (get proposer p),
                       title: (get title p),
                       description: (get description p),
                       utility-type: (get utility-type p),
                       amount: (get amount p),
                       recipient: (get recipient p),
                       start-block: (get start-block p),
                       end-block: (get end-block p),
                       executed: (get executed p),
                       canceled: (get canceled p),
                       yes-votes: (+ (get yes-votes p) (if (is-eq choice VOTE-YES) weight u0)),
                       no-votes: (+ (get no-votes p) (if (is-eq choice VOTE-NO) weight u0)),
                       abstain-votes: (+ (get abstain-votes p) (if (is-eq choice VOTE-ABSTAIN) weight u0))
                     })
                     (ok true)
                   )
            )
          )
      )
    )
  )
)

(define-read-only (can-execute (id uint))
  (match (map-get? proposals id)
    none (ok false)
    p (let ((total (+ (+ (get yes-votes p) (get no-votes p)) (get abstain-votes p)))
            (passed (> (get yes-votes p) (get no-votes p)))
            (window-over (>= block-height (get end-block p))))
        (ok (and window-over (not (get executed p)) (not (get canceled p)) (>= total (var-get min-quorum)) passed))
      )
  )
)

(define-public (execute (id uint))
  (begin
    (unwrap! (assert-initialized) ERR-NOT-INIT)
    (match (map-get? proposals id)
      none (err ERR-PROPOSAL-NOT-FOUND)
      p (let (
              (total (+ (+ (get yes-votes p) (get no-votes p)) (get abstain-votes p)))
              (amount (get amount p))
              (recipient (get recipient p))
              (window-over (>= block-height (get end-block p)))
            )
          (begin
            (asserts! (not (get canceled p)) (err ERR-CANCELED))
            (asserts! (not (get executed p)) (err ERR-EXECUTED))
            (asserts! window-over (err ERR-WINDOW))
            (asserts! (>= total (var-get min-quorum)) (err ERR-QUORUM))
            (asserts! (> (get yes-votes p) (get no-votes p)) (err ERR-REJECTED))
            (asserts! (<= amount (var-get max-disbursement)) (err ERR-TOO-MUCH))
            ;; ensure treasury sufficient
            (asserts! (>= (stx-get-balance (as-contract tx-sender)) amount) (err ERR-INSUFFICIENT-FUNDS))
            ;; perform transfer as contract principal
            (unwrap! (as-contract (stx-transfer? amount tx-sender recipient)) ERR-INSUFFICIENT-FUNDS)
            (map-set proposals id {
              proposer: (get proposer p),
              title: (get title p),
              description: (get description p),
              utility-type: (get utility-type p),
              amount: (get amount p),
              recipient: (get recipient p),
              start-block: (get start-block p),
              end-block: (get end-block p),
              executed: true,
              canceled: (get canceled p),
              yes-votes: (get yes-votes p),
              no-votes: (get no-votes p),
              abstain-votes: (get abstain-votes p)
            })
            (ok true)
          )
      )
    )
  )
)

(define-public (cancel (id uint))
  (begin
    (unwrap! (assert-initialized) ERR-NOT-INIT)
    (match (map-get? proposals id)
      none (err ERR-PROPOSAL-NOT-FOUND)
      p (begin
          (asserts! (not (get executed p)) (err ERR-EXECUTED))
          (asserts! (not (get canceled p)) (err ERR-CANCELED))
          (asserts! (or (is-eq tx-sender (get proposer p)) (unwrap-panic (is-admin tx-sender))) (err ERR-UNAUTHORIZED))
          (map-set proposals id {
            proposer: (get proposer p),
            title: (get title p),
            description: (get description p),
            utility-type: (get utility-type p),
            amount: (get amount p),
            recipient: (get recipient p),
            start-block: (get start-block p),
            end-block: (get end-block p),
            executed: (get executed p),
            canceled: true,
            yes-votes: (get yes-votes p),
            no-votes: (get no-votes p),
            abstain-votes: (get abstain-votes p)
          })
          (ok true)
        )
    )
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Convenience view functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (proposal-tallies (id uint))
  (match (map-get? proposals id)
    none (ok none)
    p (ok (some {
          yes: (get yes-votes p),
          no: (get no-votes p),
          abstain: (get abstain-votes p),
          total: (+ (+ (get yes-votes p) (get no-votes p)) (get abstain-votes p))
        }))
  )
)

(define-read-only (proposal-window (id uint))
  (match (map-get? proposals id)
    none (ok none)
    p (ok (some {
          start: (get start-block p),
          end: (get end-block p),
          current: block-height,
          open: (and (<= (get start-block p) block-height) (<= block-height (get end-block p)))
        }))
  )
)

(define-read-only (proposal-status (id uint))
  (match (map-get? proposals id)
    none (ok none)
    p (let ((total (+ (+ (get yes-votes p) (get no-votes p)) (get abstain-votes p)))
            (passed (> (get yes-votes p) (get no-votes p)))
            (window-over (>= block-height (get end-block p))))
        (ok (some {
          executed: (get executed p),
          canceled: (get canceled p),
          window-over: window-over,
          quorum-met: (>= total (var-get min-quorum)),
          passed: passed
        }))
      )
  )
)

(define-read-only (member-can-vote (id uint) (who principal))
  (match (map-get? proposals id)
    none (ok false)
    p (let ((open (and (<= (get start-block p) block-height) (<= block-height (get end-block p)))))
        (if (not open) (ok false)
          (match (map-get? members who)
            none (ok false)
            m (ok (and (get active m) (> (get voting-power m) u0) (is-none (map-get? votes { id: id, voter: who }))))
          )
        )
      )
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; End of contract
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
