;; VillageVault - Smart Village Treasury Contract
;; A decentralized treasury system for local communities to fund infrastructure projects

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INSUFFICIENT-FUNDS (err u101))
(define-constant ERR-INVALID-AMOUNT (err u102))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u103))
(define-constant ERR-ALREADY-VOTED (err u104))
(define-constant ERR-VOTING-CLOSED (err u105))
(define-constant ERR-PROJECT-NOT-APPROVED (err u106))
(define-constant ERR-INVALID-PROPOSAL (err u107))
(define-constant ERR-PROJECT-ALREADY-FUNDED (err u108))

;; Proposal Status Constants
(define-constant STATUS-PENDING u0)
(define-constant STATUS-APPROVED u1)
(define-constant STATUS-REJECTED u2)
(define-constant STATUS-FUNDED u3)
(define-constant STATUS-COMPLETED u4)

;; Data Variables
(define-data-var treasury-balance uint u0)
(define-data-var total-contributions uint u0)
(define-data-var proposal-counter uint u0)
(define-data-var min-voting-period uint u144) ;; ~24 hours in blocks
(define-data-var min-approval-threshold uint u51) ;; 51% approval required

;; Data Maps
;; Member contributions to treasury
(define-map member-contributions principal uint)

;; Member voting power (based on contributions)
(define-map member-voting-power principal uint)

;; Proposal data structure
(define-map proposals
    uint
    {
        proposer: principal,
        title: (string-ascii 100),
        description: (string-ascii 500),
        funding-amount: uint,
        created-at: uint,
        voting-deadline: uint,
        status: uint,
        yes-votes: uint,
        no-votes: uint,
        total-voters: uint,
        funds-released: bool
    }
)

;; Track individual votes on proposals
(define-map proposal-votes
    { proposal-id: uint, voter: principal }
    { vote: bool, voting-power: uint }
)

;; Track funded projects
(define-map funded-projects
    uint
    {
        proposal-id: uint,
        recipient: principal,
        amount: uint,
        funded-at: uint,
        completed: bool
    }
)

;; Public Functions

;; Deposit funds to the village treasury
(define-public (deposit-funds (amount uint))
    (begin
        ;; Validate amount
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        
        ;; Transfer STX from sender to contract
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        
        ;; Update member contribution
        (let (
            (current-contribution (default-to u0 (map-get? member-contributions tx-sender)))
            (new-contribution (+ current-contribution amount))
        )
            (map-set member-contributions tx-sender new-contribution)
            
            ;; Update voting power (1:1 ratio with contribution)
            (map-set member-voting-power tx-sender new-contribution)
            
            ;; Update treasury balance
            (var-set treasury-balance (+ (var-get treasury-balance) amount))
            
            ;; Update total contributions
            (var-set total-contributions (+ (var-get total-contributions) amount))
            
            (ok amount)
        )
    )
)

;; Create a new project proposal
(define-public (create-proposal
    (title (string-ascii 100))
    (description (string-ascii 500))
    (funding-amount uint)
))
    (begin
        ;; Validate inputs
        (asserts! (> (len title) u0) ERR-INVALID-PROPOSAL)
        (asserts! (> (len description) u0) ERR-INVALID-PROPOSAL)
        (asserts! (> funding-amount u0) ERR-INVALID-AMOUNT)
        (asserts! (<= funding-amount (var-get treasury-balance)) ERR-INSUFFICIENT-FUNDS)
        
        ;; Ensure proposer has contributed to treasury
        (asserts! (> (default-to u0 (map-get? member-contributions tx-sender)) u0) ERR-NOT-AUTHORIZED)
        
        ;; Increment proposal counter
        (let (
            (proposal-id (+ (var-get proposal-counter) u1))
            (current-block block-height)
            (voting-deadline (+ current-block (var-get min-voting-period)))
        )
            (var-set proposal-counter proposal-id)
            
            ;; Create proposal
            (map-set proposals proposal-id {
                proposer: tx-sender,
                title: title,
                description: description,
                funding-amount: funding-amount,
                created-at: current-block,
                voting-deadline: voting-deadline,
                status: STATUS-PENDING,
                yes-votes: u0,
                no-votes: u0,
                total-voters: u0,
                funds-released: false
            })
            
            (ok proposal-id)
        )
    )
)

;; Vote on a proposal
(define-public (vote-on-proposal (proposal-id uint) (vote bool))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
        (voter-power (default-to u0 (map-get? member-voting-power tx-sender)))
    )
        ;; Validate voter has voting power
        (asserts! (> voter-power u0) ERR-NOT-AUTHORIZED)
        
        ;; Check if voting is still open
        (asserts! (<= block-height (get voting-deadline proposal)) ERR-VOTING-CLOSED)
        
        ;; Check if already voted
        (asserts! (is-none (map-get? proposal-votes { proposal-id: proposal-id, voter: tx-sender })) ERR-ALREADY-VOTED)
        
        ;; Record vote
        (map-set proposal-votes
            { proposal-id: proposal-id, voter: tx-sender }
            { vote: vote, voting-power: voter-power }
        )
        
        ;; Update proposal vote counts
        (let (
            (updated-yes-votes (if vote (+ (get yes-votes proposal) voter-power) (get yes-votes proposal)))
            (updated-no-votes (if vote (get no-votes proposal) (+ (get no-votes proposal) voter-power)))
            (updated-total-voters (+ (get total-voters proposal) u1))
        )
            (map-set proposals proposal-id
                (merge proposal {
                    yes-votes: updated-yes-votes,
                    no-votes: updated-no-votes,
                    total-voters: updated-total-voters
                })
            )
        )
        
        (ok true)
    )
)

;; Finalize proposal voting and determine approval
(define-public (finalize-proposal (proposal-id uint))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    )
        ;; Check if voting period has ended
        (asserts! (> block-height (get voting-deadline proposal)) ERR-VOTING-CLOSED)
        
        ;; Calculate approval percentage
        (let (
            (total-votes (+ (get yes-votes proposal) (get no-votes proposal)))
            (approval-percentage (if (> total-votes u0)
                (/ (* (get yes-votes proposal) u100) total-votes)
                u0
            ))
            (new-status (if (>= approval-percentage (var-get min-approval-threshold))
                STATUS-APPROVED
                STATUS-REJECTED
            ))
        )
            ;; Update proposal status
            (map-set proposals proposal-id
                (merge proposal { status: new-status })
            )
            
            (ok new-status)
        )
    )
)

;; Release funds to approved project
(define-public (release-project-funds (proposal-id uint))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    )
        ;; Validate proposal is approved and not already funded
        (asserts! (is-eq (get status proposal) STATUS-APPROVED) ERR-PROJECT-NOT-APPROVED)
        (asserts! (not (get funds-released proposal)) ERR-PROJECT-ALREADY-FUNDED)
        
        ;; Check sufficient treasury funds
        (asserts! (>= (var-get treasury-balance) (get funding-amount proposal)) ERR-INSUFFICIENT-FUNDS)
        
        ;; Transfer funds to proposer
        (try! (as-contract (stx-transfer? (get funding-amount proposal) tx-sender (get proposer proposal))))
        
        ;; Update treasury balance
        (var-set treasury-balance (- (var-get treasury-balance) (get funding-amount proposal)))
        
        ;; Mark proposal as funded
        (map-set proposals proposal-id
            (merge proposal {
                status: STATUS-FUNDED,
                funds-released: true
            })
        )
        
        ;; Record funded project
        (map-set funded-projects proposal-id {
            proposal-id: proposal-id,
            recipient: (get proposer proposal),
            amount: (get funding-amount proposal),
            funded-at: block-height,
            completed: false
        })
        
        (ok (get funding-amount proposal))
    )
)

;; Mark project as completed
(define-public (mark-project-completed (proposal-id uint))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
        (project (unwrap! (map-get? funded-projects proposal-id) ERR-PROPOSAL-NOT-FOUND))
    )
        ;; Only proposer or contract owner can mark as completed
        (asserts! (or 
            (is-eq tx-sender (get proposer proposal))
            (is-eq tx-sender CONTRACT-OWNER)
        ) ERR-NOT-AUTHORIZED)
        
        ;; Update project status
        (map-set funded-projects proposal-id
            (merge project { completed: true })
        )
        
        ;; Update proposal status
        (map-set proposals proposal-id
            (merge proposal { status: STATUS-COMPLETED })
        )
        
        (ok true)
    )
)

;; Read-Only Functions

;; Get treasury balance
(define-read-only (get-treasury-balance)
    (var-get treasury-balance)
)

;; Get member contribution
(define-read-only (get-member-contribution (member principal))
    (default-to u0 (map-get? member-contributions member))
)

;; Get member voting power
(define-read-only (get-voting-power (member principal))
    (default-to u0 (map-get? member-voting-power member))
)

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
    (map-get? proposals proposal-id)
)

;; Get proposal vote details
(define-read-only (get-proposal-votes (proposal-id uint) (voter principal))
    (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

;; Get funded project details
(define-read-only (get-funded-project (proposal-id uint))
    (map-get? funded-projects proposal-id)
)

;; Get current proposal counter
(define-read-only (get-proposal-counter)
    (var-get proposal-counter)
)

;; Get total contributions to treasury
(define-read-only (get-total-contributions)
    (var-get total-contributions)
)

;; Calculate proposal approval percentage
(define-read-only (get-proposal-approval-rate (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal
        (let (
            (total-votes (+ (get yes-votes proposal) (get no-votes proposal)))
        )
            (if (> total-votes u0)
                (ok (/ (* (get yes-votes proposal) u100) total-votes))
                (ok u0)
            )
        )
        ERR-PROPOSAL-NOT-FOUND
    )
)

;; Check if member can vote on proposal
(define-read-only (can-vote-on-proposal (proposal-id uint) (member principal))
    (match (map-get? proposals proposal-id)
        proposal
        (and
            (<= block-height (get voting-deadline proposal))
            (> (default-to u0 (map-get? member-voting-power member)) u0)
            (is-none (map-get? proposal-votes { proposal-id: proposal-id, voter: member }))
        )
        false
    )
)

