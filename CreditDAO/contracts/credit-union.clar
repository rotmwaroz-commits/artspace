;; Rural Credit Union - Cooperative Savings System
;; A decentralized credit union for rural communities

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-MEMBER (err u101))
(define-constant ERR-ALREADY-MEMBER (err u102))
(define-constant ERR-INSUFFICIENT-BALANCE (err u103))
(define-constant ERR-LOAN-NOT-FOUND (err u104))
(define-constant ERR-LOAN-ALREADY-APPROVED (err u105))
(define-constant ERR-LOAN-NOT-APPROVED (err u106))
(define-constant ERR-LOAN-ALREADY-DISBURSED (err u107))
(define-constant ERR-INVALID-AMOUNT (err u108))
(define-constant ERR-ALREADY-VOTED (err u109))
(define-constant ERR-VOTING-PERIOD-ENDED (err u110))
(define-constant ERR-LOAN-NOT-ACTIVE (err u111))
(define-constant ERR-INSUFFICIENT-FUNDS (err u112))
(define-constant ERR-INVALID-LOAN-ID (err u113))

;; Configuration constants
(define-constant MEMBERSHIP-FEE u1000000) ;; 1 STX in microSTX
(define-constant ANNUAL-INTEREST-RATE u5) ;; 5% annual interest
(define-constant LOAN-INTEREST-RATE u8) ;; 8% annual interest on loans
(define-constant VOTING-PERIOD u144) ;; 24 hours in blocks (assuming 10 min blocks)
(define-constant MIN-VOTES-REQUIRED u3) ;; Minimum votes needed for loan approval
(define-constant MAX-LOAN-TO-SAVINGS-RATIO u200) ;; 200% of savings (2x leverage)

;; Data Variables
(define-data-var total-members uint u0)
(define-data-var total-savings uint u0)
(define-data-var total-loans-disbursed uint u0)
(define-data-var loan-counter uint u0)
(define-data-var community-fund uint u0)

;; Member structure
(define-map members
  principal
  {
    member-since: uint,
    savings-balance: uint,
    total-deposits: uint,
    total-withdrawals: uint,
    active-loans: (list 10 uint),
    loan-history: (list 20 uint),
    last-interest-claim: uint,
    reputation-score: uint,
    votes-cast: uint,
    is-active: bool
  }
)

;; Loan structure
(define-map loans
  uint
  {
    borrower: principal,
    amount: uint,
    purpose: (string-ascii 200),
    interest-rate: uint,
    term-blocks: uint,
    application-block: uint,
    approval-block: (optional uint),
    disbursement-block: (optional uint),
    repaid-amount: uint,
    status: (string-ascii 20), ;; "pending", "approved", "disbursed", "repaid", "defaulted"
    votes-for: uint,
    votes-against: uint,
    voters: (list 50 principal)
  }
)

;; Savings interest tracking
(define-map interest-earned
  principal
  {
    total-earned: uint,
    last-calculated: uint,
    unclaimed-interest: uint
  }
)

;; Member registration function
(define-public (register-member)
  (let (
    (member-exists (is-some (map-get? members tx-sender)))
  )
    (if member-exists
      ERR-ALREADY-MEMBER
      (begin
        ;; Transfer membership fee
        (try! (stx-transfer? MEMBERSHIP-FEE tx-sender (as-contract tx-sender)))
        ;; Add to community fund
        (var-set community-fund (+ (var-get community-fund) MEMBERSHIP-FEE))
        ;; Create member record
        (map-set members tx-sender {
          member-since: block-height,
          savings-balance: u0,
          total-deposits: u0,
          total-withdrawals: u0,
          active-loans: (list),
          loan-history: (list),
          last-interest-claim: block-height,
          reputation-score: u100, ;; Starting reputation
          votes-cast: u0,
          is-active: true
        })
        ;; Initialize interest tracking
        (map-set interest-earned tx-sender {
          total-earned: u0,
          last-calculated: block-height,
          unclaimed-interest: u0
        })
        ;; Increment total members
        (var-set total-members (+ (var-get total-members) u1))
        (ok "Member registered successfully")
      )
    )
  )
)

;; Deposit savings function
(define-public (deposit-savings (amount uint))
  (let (
    (member-data (unwrap! (map-get? members tx-sender) ERR-NOT-MEMBER))
  )
    (if (> amount u0)
      (begin
        ;; Transfer STX to contract
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        ;; Calculate and add pending interest first
        (try! (calculate-interest tx-sender))
        ;; Update member savings
        (map-set members tx-sender 
          (merge member-data {
            savings-balance: (+ (get savings-balance member-data) amount),
            total-deposits: (+ (get total-deposits member-data) amount)
          })
        )
        ;; Update total savings
        (var-set total-savings (+ (var-get total-savings) amount))
        (ok "Deposit successful")
      )
      ERR-INVALID-AMOUNT
    )
  )
)

;; Withdraw savings function
(define-public (withdraw-savings (amount uint))
  (let (
    (member-data (unwrap! (map-get? members tx-sender) ERR-NOT-MEMBER))
    (current-balance (get savings-balance member-data))
  )
    (if (and (> amount u0) (<= amount current-balance))
      (begin
        ;; Calculate and add pending interest first
        (try! (calculate-interest tx-sender))
        ;; Get updated balance after interest calculation
        (let (
          (updated-member-data (unwrap! (map-get? members tx-sender) ERR-NOT-MEMBER))
          (updated-balance (get savings-balance updated-member-data))
        )
          (if (<= amount updated-balance)
            (begin
              ;; Transfer STX from contract to member
              (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
              ;; Update member savings
              (map-set members tx-sender 
                (merge updated-member-data {
                  savings-balance: (- updated-balance amount),
                  total-withdrawals: (+ (get total-withdrawals updated-member-data) amount)
                })
              )
              ;; Update total savings
              (var-set total-savings (- (var-get total-savings) amount))
              (ok "Withdrawal successful")
            )
            ERR-INSUFFICIENT-BALANCE
          )
        )
      )
      ERR-INVALID-AMOUNT
    )
  )
)

;; Apply for loan function
(define-public (apply-for-loan (amount uint) (purpose (string-ascii 200)) (term-blocks uint))
  (let (
    (member-data (unwrap! (map-get? members tx-sender) ERR-NOT-MEMBER))
    (savings-balance (get savings-balance member-data))
    (max-loan-amount (* savings-balance (/ MAX-LOAN-TO-SAVINGS-RATIO u100)))
    (loan-id (+ (var-get loan-counter) u1))
  )
    (if (and (> amount u0) (<= amount max-loan-amount) (> term-blocks u0))
      (begin
        ;; Create loan record
        (map-set loans loan-id {
          borrower: tx-sender,
          amount: amount,
          purpose: purpose,
          interest-rate: LOAN-INTEREST-RATE,
          term-blocks: term-blocks,
          application-block: block-height,
          approval-block: none,
          disbursement-block: none,
          repaid-amount: u0,
          status: "pending",
          votes-for: u0,
          votes-against: u0,
          voters: (list)
        })
        ;; Increment loan counter
        (var-set loan-counter loan-id)
        (ok loan-id)
      )
      ERR-INVALID-AMOUNT
    )
  )
)

;; Vote on loan application
(define-public (vote-on-loan (loan-id uint) (approve bool))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
    (member-data (unwrap! (map-get? members tx-sender) ERR-NOT-MEMBER))
    (current-voters (get voters loan-data))
    (voting-deadline (+ (get application-block loan-data) VOTING-PERIOD))
  )
    ;; Check if member already voted
    (if (is-none (index-of current-voters tx-sender))
      ;; Check if voting period is still active
      (if (< block-height voting-deadline)
        ;; Check if loan is still pending
        (if (is-eq (get status loan-data) "pending")
          (begin
            ;; Update loan with vote
            (if approve
              (map-set loans loan-id 
                (merge loan-data {
                  votes-for: (+ (get votes-for loan-data) u1),
                  voters: (unwrap! (as-max-len? (append current-voters tx-sender) u50) ERR-INVALID-LOAN-ID)
                })
              )
              (map-set loans loan-id 
                (merge loan-data {
                  votes-against: (+ (get votes-against loan-data) u1),
                  voters: (unwrap! (as-max-len? (append current-voters tx-sender) u50) ERR-INVALID-LOAN-ID)
                })
              )
            )
            ;; Update member's vote count and reputation
            (map-set members tx-sender
              (merge member-data {
                votes-cast: (+ (get votes-cast member-data) u1),
                reputation-score: (+ (get reputation-score member-data) u5)
              })
            )
            ;; Check if loan should be approved
            (let (
              (updated-loan (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
            )
              (if (>= (get votes-for updated-loan) MIN-VOTES-REQUIRED)
                (begin
                  (map-set loans loan-id
                    (merge updated-loan {
                      status: "approved",
                      approval-block: (some block-height)
                    })
                  )
                  (ok "Loan approved")
                )
                (ok "Vote recorded")
              )
            )
          )
          ERR-LOAN-ALREADY-APPROVED
        )
        ERR-VOTING-PERIOD-ENDED
      )
      ERR-ALREADY-VOTED
    )
  )
)

;; Disburse approved loan
(define-public (disburse-loan (loan-id uint))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
    (borrower (get borrower loan-data))
    (amount (get amount loan-data))
  )
    ;; Only borrower can request disbursement
    (if (is-eq tx-sender borrower)
      ;; Check if loan is approved and not yet disbursed
      (if (and (is-eq (get status loan-data) "approved") (is-none (get disbursement-block loan-data)))
        ;; Check if contract has sufficient funds
        (if (>= (stx-get-balance (as-contract tx-sender)) amount)
          (begin
            ;; Transfer loan amount to borrower
            (try! (as-contract (stx-transfer? amount tx-sender borrower)))
            ;; Update loan status
            (map-set loans loan-id
              (merge loan-data {
                status: "disbursed",
                disbursement-block: (some block-height)
              })
            )
            ;; Update borrower's active loans
            (let (
              (member-data (unwrap! (map-get? members borrower) ERR-NOT-MEMBER))
              (current-loans (get active-loans member-data))
            )
              (map-set members borrower
                (merge member-data {
                  active-loans: (unwrap! (as-max-len? (append current-loans loan-id) u10) ERR-INVALID-LOAN-ID)
                })
              )
            )
            ;; Update total loans disbursed
            (var-set total-loans-disbursed (+ (var-get total-loans-disbursed) amount))
            (ok "Loan disbursed successfully")
          )
          ERR-INSUFFICIENT-FUNDS
        )
        ERR-LOAN-NOT-APPROVED
      )
      ERR-OWNER-ONLY
    )
  )
)

;; Simple repay loan function
(define-public (repay-loan (loan-id uint) (amount uint))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
    (borrower (get borrower loan-data))
  )
    (if (is-eq tx-sender borrower)
      (if (is-eq (get status loan-data) "disbursed")
        (if (> amount u0)
          (begin
            ;; Transfer repayment to contract
            (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
            ;; Update loan repayment amount
            (let (
              (new-repaid (+ (get repaid-amount loan-data) amount))
              (principal-amount (get amount loan-data))
            )
              (map-set loans loan-id
                (merge loan-data {
                  repaid-amount: new-repaid,
                  status: (if (>= new-repaid principal-amount) "repaid" "disbursed")
                })
              )
              ;; If fully repaid, update member records
              (if (>= new-repaid principal-amount)
                (let (
                  (member-data (unwrap! (map-get? members borrower) ERR-NOT-MEMBER))
                  (current-active (get active-loans member-data))
                  (current-history (get loan-history member-data))
                  (updated-active (filter (lambda (id) (not (is-eq id loan-id))) current-active))
                )
                  (map-set members borrower
                    (merge member-data {
                      active-loans: updated-active,
                      loan-history: (unwrap! (as-max-len? (append current-history loan-id) u20) ERR-INVALID-LOAN-ID),
                      reputation-score: (+ (get reputation-score member-data) u20)
                    })
                  )
                  (ok "Loan fully repaid")
                )
                (ok "Partial repayment recorded")
              )
            )
          )
          ERR-INVALID-AMOUNT
        )
        ERR-LOAN-NOT-ACTIVE
      )
      ERR-OWNER-ONLY
    )
  )
)

;; Calculate interest for a member
(define-private (calculate-interest (member principal))
  (let (
    (member-data (unwrap! (map-get? members member) ERR-NOT-MEMBER))
    (interest-data (unwrap! (map-get? interest-earned member) ERR-NOT-MEMBER))
    (savings-balance (get savings-balance member-data))
    (last-calculated (get last-calculated interest-data))
    (blocks-elapsed (- block-height last-calculated))
  )
    (if (> blocks-elapsed u0)
      (let (
        ;; Calculate interest (simplified annual compound)
        (interest-amount (/ (* savings-balance ANNUAL-INTEREST-RATE blocks-elapsed) (* u365 u144 u100)))
      )
        (if (> interest-amount u0)
          (begin
            ;; Update member's savings balance
            (map-set members member
              (merge member-data {
                savings-balance: (+ savings-balance interest-amount)
              })
            )
            ;; Update interest tracking
            (map-set interest-earned member
              (merge interest-data {
                total-earned: (+ (get total-earned interest-data) interest-amount),
                last-calculated: block-height,
                unclaimed-interest: (+ (get unclaimed-interest interest-data) interest-amount)
              })
            )
            (ok interest-amount)
          )
          (begin
            ;; Update last calculated even if no interest
            (map-set interest-earned member
              (merge interest-data {
                last-calculated: block-height
              })
            )
            (ok u0)
          )
        )
      )
      (ok u0)
    )
  )
)

;; Claim accumulated interest
(define-public (claim-interest)
  (let (
    (member-data (unwrap! (map-get? members tx-sender) ERR-NOT-MEMBER))
    (interest-data (unwrap! (map-get? interest-earned tx-sender) ERR-NOT-MEMBER))
  )
    ;; First calculate any pending interest
    (try! (calculate-interest tx-sender))
    ;; Get updated interest data
    (let (
      (updated-interest-data (unwrap! (map-get? interest-earned tx-sender) ERR-NOT-MEMBER))
      (claimable-amount (get unclaimed-interest updated-interest-data))
    )
      (if (> claimable-amount u0)
        (begin
          ;; Reset unclaimed interest
          (map-set interest-earned tx-sender
            (merge updated-interest-data {
              unclaimed-interest: u0
            })
          )
          (ok claimable-amount)
        )
        (ok u0)
      )
    )
  )
)

;; Read-only functions

;; Get member information
(define-read-only (get-member-info (member principal))
  (map-get? members member)
)

;; Get loan information
(define-read-only (get-loan-info (loan-id uint))
  (map-get? loans loan-id)
)

;; Get member savings and interest
(define-read-only (get-member-savings (member principal))
  (let (
    (member-data (map-get? members member))
    (interest-data (map-get? interest-earned member))
  )
    (match member-data
      member-info (match interest-data
        interest-info (some {
          savings-balance: (get savings-balance member-info),
          total-earned: (get total-earned interest-info),
          unclaimed-interest: (get unclaimed-interest interest-info),
          last-calculated: (get last-calculated interest-info)
        })
        none
      )
      none
    )
  )
)

;; Get community statistics
(define-read-only (get-community-stats)
  {
    total-members: (var-get total-members),
    total-savings: (var-get total-savings),
    total-loans-disbursed: (var-get total-loans-disbursed),
    community-fund: (var-get community-fund),
    contract-balance: (stx-get-balance (as-contract tx-sender))
  }
)

;; Get loan applications that need votes
(define-read-only (get-pending-loans)
  {
    total-loans: (var-get loan-counter)
  }
)

;; Initialize contract (called once)
(define-public (initialize-contract)
  (if (is-eq tx-sender CONTRACT-OWNER)
    (ok "Contract initialized")
    ERR-OWNER-ONLY
  )
)