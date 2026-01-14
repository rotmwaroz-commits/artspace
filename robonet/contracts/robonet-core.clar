;; RoboNet Core - Tokenized Robotics-as-a-Service DAO (single-contract)
;; - Internal fungible token (RBT)
;; - Machine registry (list, update, list/unlist)
;; - Rental escrow & settlement with platform fee
;; - Simple token-weighted governance to update parameters
;;
;; Notes:
;; - No cross-contract calls
;; - No traits
;; - Clarity v3

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants & Error Codes
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant BPS-10000 u10000)
(define-constant DEFAULT-PLATFORM-FEE-BPS u200)        ;; 2%
(define-constant DEFAULT-VOTING-PERIOD u144)           ;; 144 blocks (~1 day)
(define-constant DEFAULT-QUORUM-BPS u2000)             ;; 20%
(define-constant DEFAULT-MAX-DURATION u1000)           ;; Max rental blocks

;; Errors
(define-constant ERR-NOT-BOOTSTRAPPED u100)
(define-constant ERR-ONLY-ADMIN u101)
(define-constant ERR-ALREADY-BOOTSTRAPPED u102)

(define-constant ERR-MACHINE-EXISTS u200)
(define-constant ERR-MACHINE-NOT-FOUND u201)
(define-constant ERR-NOT-MACHINE-OWNER u202)

(define-constant ERR-INSUFFICIENT-BALANCE u300)
(define-constant ERR-INSUFFICIENT-ALLOWANCE u301)

(define-constant ERR-NOT-LISTED u400)
(define-constant ERR-INVALID-DURATION u401)

(define-constant ERR-RENTAL-NOT-FOUND u500)
(define-constant ERR-RENTAL-NOT-ACTIVE u501)
(define-constant ERR-RENTAL-NOT-AUTHORIZED u502)

(define-constant ERR-PROPOSAL-NOT-FOUND u600)
(define-constant ERR-VOTING-CLOSED u601)
(define-constant ERR-ALREADY-VOTED u602)
(define-constant ERR-EXECUTION-NOT-ALLOWED u603)
(define-constant ERR-BAD-PARAM u604)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Vars
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Bootstrap/roles
(define-data-var is-bootstrapped bool false)
(define-data-var admin (optional principal) none)
(define-data-var treasury (optional principal) none)

;; Token parameters and supply
(define-data-var total-supply uint u0)

;; Protocol parameters
(define-data-var platform-fee-bps uint DEFAULT-PLATFORM-FEE-BPS)
(define-data-var voting-period uint DEFAULT-VOTING-PERIOD)
(define-data-var quorum-bps uint DEFAULT-QUORUM-BPS)
(define-data-var max-duration uint DEFAULT-MAX-DURATION)

;; IDs
(define-data-var next-rental-id uint u1)
(define-data-var next-proposal-id uint u1)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Token storage
(define-map balances { owner: principal } { balance: uint })
(define-map allowances { owner: principal, spender: principal } { amount: uint })

;; Machines: keyed by machine-id
(define-map machines { id: uint }
  { owner: principal, hourly: uint, deposit: uint, listed: bool })

;; Rentals: keyed by rental-id
(define-map rentals { id: uint }
  {
    renter: principal,
    machine-id: uint,
    start-height: uint,
    agreed-duration: uint,
    escrow-cost: uint,
    escrow-deposit: uint,
    active: bool
  })

;; Governance: proposals and votes
;; kind: u1 => update platform-fee-bps
(define-map proposals { id: uint }
  {
    proposer: principal,
    kind: uint,
    new-value: uint,
    start-height: uint,
    end-height: uint,
    executed: bool,
    for: uint,
    against: uint
  })

(define-map votes { proposal-id: uint, voter: principal } { supported: bool })

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helpers - Option unwrapping and arithmetic
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (is-admin (who principal))
  (match (var-get admin)
    admin-opt (is-eq admin-opt who)
    false))

(define-private (require-bootstrapped)
  (if (var-get is-bootstrapped)
      (ok true)
      (err ERR-NOT-BOOTSTRAPPED)))

(define-private (require-admin)
  (match (var-get admin)
    admin-opt (if (is-eq admin-opt tx-sender)
                    (ok true)
                    (err ERR-ONLY-ADMIN))
    (err ERR-NOT-BOOTSTRAPPED)))

(define-read-only (balance-of (who principal))
  (default-to u0 (get balance (map-get? balances { owner: who }))))

(define-read-only (allowance-of (own principal) (sp principal))
  (default-to u0 (get amount (map-get? allowances { owner: own, spender: sp }))))

(define-private (set-balance (who principal) (new-bal uint))
  (map-set balances { owner: who } { balance: new-bal }))

(define-private (inc-balance (who principal) (amount uint))
  (let ((cur (balance-of who)))
    (set-balance who (+ cur amount))))

(define-private (dec-balance (who principal) (amount uint))
  (let ((cur (balance-of who)))
    (if (>= cur amount)
        (begin (set-balance who (- cur amount)) (ok true))
        (err ERR-INSUFFICIENT-BALANCE))))

(define-private (spend-allowance (own principal) (sp principal) (amount uint))
  (let ((cur (allowance-of own sp)))
    (if (>= cur amount)
        (begin (map-set allowances { owner: own, spender: sp } { amount: (- cur amount) }) (ok true))
        (err ERR-INSUFFICIENT-ALLOWANCE))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public: Bootstrap & Admin
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (bootstrap (admin principal) (treasury principal))
  (begin
    (if (var-get is-bootstrapped) (err ERR-ALREADY-BOOTSTRAPPED)
      (begin
        (var-set admin (some admin))
        (var-set treasury (some treasury))
        (var-set is-bootstrapped true)
        (ok true)))))

(define-public (mint (to principal) (amount uint))
  (begin
    (try! (require-bootstrapped))
    (try! (require-admin))
    (inc-balance to amount)
    (var-set total-supply (+ (var-get total-supply) amount))
    (ok true)))

(define-public (set-params (new-voting-period uint) (new-quorum-bps uint) (new-max-duration uint))
  (begin
    (try! (require-bootstrapped))
    (try! (require-admin))
    (if (> new-quorum-bps BPS-10000) (err ERR-BAD-PARAM)
      (begin
        (var-set voting-period new-voting-period)
        (var-set quorum-bps new-quorum-bps)
        (var-set max-duration new-max-duration)
        (ok true)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public: Fungible Token (RBT)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (transfer (to principal) (amount uint))
  (begin
    (try! (require-bootstrapped))
    (try! (dec-balance tx-sender amount))
    (inc-balance to amount)
    (ok true)))

(define-public (approve (spender principal) (amount uint))
  (begin
    (try! (require-bootstrapped))
    (map-set allowances { owner: tx-sender, spender: spender } { amount: amount })
    (ok true)))

(define-public (transfer-from (from principal) (to principal) (amount uint))
  (begin
    (try! (require-bootstrapped))
    (try! (spend-allowance from tx-sender amount))
    (try! (dec-balance from amount))
    (inc-balance to amount)
    (ok true)))

(define-read-only (ft-name) "RoboNet Token")
(define-read-only (ft-symbol) "RBT")
(define-read-only (ft-decimals) u6)
(define-read-only (get-total-supply) (var-get total-supply))
(define-read-only (get-balance (who principal)) (balance-of who))
(define-read-only (get-allowance (own principal) (sp principal)) (allowance-of own sp))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public: Machines
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (register-machine (machine-id uint) (hourly uint) (deposit uint))
  (begin
    (try! (require-bootstrapped))
    (match (map-get? machines { id: machine-id })
      existing (err ERR-MACHINE-EXISTS)
      (begin
        (map-insert machines { id: machine-id }
          { owner: tx-sender, hourly: hourly, deposit: deposit, listed: false })
        (ok true)))))

(define-public (update-machine (machine-id uint) (hourly uint) (deposit uint))
  (begin
    (try! (require-bootstrapped))
    (match (map-get? machines { id: machine-id })
      none (err ERR-MACHINE-NOT-FOUND)
      some-m
        (if (is-eq (get owner some-m) tx-sender)
            (begin
              (map-set machines { id: machine-id }
                { owner: (get owner some-m), hourly: hourly, deposit: deposit, listed: (get listed some-m) })
              (ok true))
            (err ERR-NOT-MACHINE-OWNER)))))

(define-public (set-listed (machine-id uint) (listed bool))
  (begin
    (try! (require-bootstrapped))
    (match (map-get? machines { id: machine-id })
      none (err ERR-MACHINE-NOT-FOUND)
      some-m
        (if (is-eq (get owner some-m) tx-sender)
            (begin
              (map-set machines { id: machine-id }
                { owner: (get owner some-m), hourly: (get hourly some-m), deposit: (get deposit some-m), listed: listed })
              (ok true))
            (err ERR-NOT-MACHINE-OWNER)))))

(define-read-only (get-machine (machine-id uint))
  (map-get? machines { id: machine-id }))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public: Rentals
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (start-rental (machine-id uint) (duration uint))
  (let (
        (rid (var-get next-rental-id))
      )
    (begin
      (try! (require-bootstrapped))
      (if (or (is-eq duration u0) (> duration (var-get max-duration))) (err ERR-INVALID-DURATION)
        (match (map-get? machines { id: machine-id })
          none (err ERR-MACHINE-NOT-FOUND)
          m
            (if (get listed m)
                (let ((hourly (get hourly m)) (deposit (get deposit m))
                      (cost (* hourly duration))
                      (total (+ (* hourly duration) deposit)))
                  (begin
                    (try! (dec-balance tx-sender total))
                    (map-insert rentals { id: rid }
                      { renter: tx-sender,
                        machine-id: machine-id,
                        start-height: block-height,
                        agreed-duration: duration,
                        escrow-cost: cost,
                        escrow-deposit: deposit,
                        active: true })
                    (var-set next-rental-id (+ rid u1))
                    (ok rid)))
                (err ERR-NOT-LISTED)))))))

(define-public (end-rental (rental-id uint) (actual-duration uint) (succeeded bool))
  (begin
    (try! (require-bootstrapped))
    (match (map-get? rentals { id: rental-id })
      none (err ERR-RENTAL-NOT-FOUND)
      r
        (if (not (get active r))
            (err ERR-RENTAL-NOT-ACTIVE)
            (match (map-get? machines { id: (get machine-id r) })
              none (err ERR-MACHINE-NOT-FOUND)
              m
                (let ((renter (get renter r))
                      (owner (get owner m)))
                  (if (or (is-eq tx-sender renter) (is-eq tx-sender owner))
                      (let ((hourly (get hourly m))
                            (agreed (get agreed-duration r))
                            (escrow-cost (get escrow-cost r))
                            (escrow-deposit (get escrow-deposit r))
                            (bill-duration (if (> actual-duration agreed) agreed actual-duration))
                            (pay (* hourly bill-duration))
                            (fee-bps (var-get platform-fee-bps))
                            (fee (/ (* pay fee-bps) BPS-10000))
                            (owner-amt (if (> pay fee) (- pay fee) u0))
                            (unused-cost (if (> escrow-cost pay) (- escrow-cost pay) u0))
                            (deposit-to-owner (if succeeded u0 escrow-deposit))
                            (deposit-refund (if succeeded escrow-deposit u0))
                            (renter-refund (+ unused-cost deposit-refund)))
                        (begin
                          (map-set rentals { id: rental-id }
                            { renter: renter,
                              machine-id: (get machine-id r),
                              start-height: (get start-height r),
                              agreed-duration: agreed,
                              escrow-cost: u0,
                              escrow-deposit: u0,
                              active: false })
                          (when (> owner-amt u0) (inc-balance owner owner-amt))
                          (when (> deposit-to-owner u0) (inc-balance owner deposit-to-owner))
                          (when (> renter-refund u0) (inc-balance renter renter-refund))
                          (match (var-get treasury)
                            none (ok true)
                            t (when (> fee u0) (inc-balance t fee)))
                          (ok true)))
                      (err ERR-RENTAL-NOT-AUTHORIZED)))))))

(define-read-only (get-rental (rental-id uint))
  (map-get? rentals { id: rental-id }))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public: Governance (simple parameter change)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (propose-fee (new-fee-bps uint))
  (let ((pid (var-get next-proposal-id)))
    (begin
      (try! (require-bootstrapped))
      (if (> new-fee-bps BPS-10000) (err ERR-BAD-PARAM)
        (begin
          (map-insert proposals { id: pid }
            { proposer: tx-sender,
              kind: u1,
              new-value: new-fee-bps,
              start-height: block-height,
              end-height: (+ block-height (var-get voting-period)),
              executed: false,
              for: u0,
              against: u0 })
          (var-set next-proposal-id (+ pid u1))
          (ok pid))))))

(define-public (vote (proposal-id uint) (support bool))
  (begin
    (try! (require-bootstrapped))
    (match (map-get? proposals { id: proposal-id })
      none (err ERR-PROPOSAL-NOT-FOUND)
      p
        (if (> block-height (get end-height p))
            (err ERR-VOTING-CLOSED)
            (match (map-get? votes { proposal-id: proposal-id, voter: tx-sender })
              some-v (err ERR-ALREADY-VOTED)
              none
                (let ((weight (balance-of tx-sender)))
                  (begin
                    (map-insert votes { proposal-id: proposal-id, voter: tx-sender } { supported: support })
                    (if support
                        (map-set proposals { id: proposal-id }
                          { proposer: (get proposer p), kind: (get kind p), new-value: (get new-value p),
                            start-height: (get start-height p), end-height: (get end-height p), executed: (get executed p),
                            for: (+ (get for p) weight), against: (get against p) })
                        (map-set proposals { id: proposal-id }
                          { proposer: (get proposer p), kind: (get kind p), new-value: (get new-value p),
                            start-height: (get start-height p), end-height: (get end-height p), executed: (get executed p),
                            for: (get for p), against: (+ (get against p) weight) }))
                    (ok true)))))))

(define-public (execute (proposal-id uint))
  (begin
    (try! (require-bootstrapped))
    (match (map-get? proposals { id: proposal-id })
      none (err ERR-PROPOSAL-NOT-FOUND)
      p
        (if (or (<= block-height (get end-height p)) (get executed p)) (err ERR-EXECUTION-NOT-ALLOWED)
          (let ((for-v (get for p)) (against-v (get against p)) (ts (var-get total-supply))
                (quorum (var-get quorum-bps)))
            (if (and (> for-v against-v) (>= for-v (/ (* ts quorum) BPS-10000)))
                (begin
                  (if (is-eq (get kind p) u1)
                      (var-set platform-fee-bps (get new-value p))
                      (ok true))
                  (map-set proposals { id: proposal-id }
                    { proposer: (get proposer p), kind: (get kind p), new-value: (get new-value p),
                      start-height: (get start-height p), end-height: (get end-height p), executed: true,
                      for: for-v, against: against-v })
                  (ok true))
                (err ERR-EXECUTION-NOT-ALLOWED)))))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Read-only helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-params)
  { platform-fee-bps: (var-get platform-fee-bps),
    voting-period: (var-get voting-period),
    quorum-bps: (var-get quorum-bps),
    max-duration: (var-get max-duration) })

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { id: proposal-id }))

(define-read-only (get-next-ids)
  { next-rental-id: (var-get next-rental-id), next-proposal-id: (var-get next-proposal-id) })

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; End of contract
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
