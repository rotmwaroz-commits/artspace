;; Plastix - Smart Plastic Credits Marketplace
;; Clarity v3 single-contract implementation
;; No traits or cross-contract calls. Uses only built-ins (e.g., stx-transfer?).

;; =============================
;; Metadata and constants
;; =============================
(define-constant CONTRACT-NAME "Plastix Credits")
(define-constant CONTRACT-SYMBOL "PLX")
(define-constant CONTRACT-DECIMALS u6)

;; Error codes
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-ALREADY-INITIALIZED (err u101))
(define-constant ERR-NOT-FOUND (err u102))
(define-constant ERR-ALREADY-APPROVED (err u103))
(define-constant ERR-INVALID-ARG (err u104))
(define-constant ERR-INSUFFICIENT-BAL (err u105))
(define-constant ERR-INSUFFICIENT-ESCROW (err u106))
(define-constant ERR-ORDER-CLOSED (err u107))
(define-constant ERR-PAUSED (err u108))
(define-constant ERR-MATH (err u109))

;; =============================
;; Data variables
;; =============================
;; Owner is set once via initialize(). Optional to allow first-time setup.
(define-data-var owner (optional principal) none)

;; Optional verifier principal. If none, owner acts as verifier.
(define-data-var verifier (optional principal) none)

;; Pause switch for sensitive state-changing functions.
(define-data-var paused bool false)

;; Mint rate: credits per gram (uSTX-like precision optional). Default: 1000 PLX per gram.
(define-data-var mint-rate-per-gram uint u1000)

;; Total supply of PLX credits.
(define-data-var total-supply uint u0)

;; Monotonic IDs for proofs and orders.
(define-data-var next-proof-id uint u1)
(define-data-var next-order-id uint u1)

;; =============================
(define-map balances
  { account: principal }
  { amount: uint })

(define-map escrow
  { account: principal }
  { amount: uint })

(define-map proofs
  { id: uint }
  {
    owner: principal,
    meta-hash: (buff 64),
    weight-grams: uint,
    approved: bool,
    approved-at: uint
  })

(define-map orders
  { id: uint }
  {
    seller: principal,
    amount: uint,               ;; remaining quantity for sale (escrowed)
    price-ustx: uint,           ;; price per credit in micro-STX
    open: bool
  })

;; =============================
;; Helper read-onlys
;; =============================
(define-read-only (get-name) (ok CONTRACT-NAME))
(define-read-only (get-symbol) (ok CONTRACT-SYMBOL))
(define-read-only (get-decimals) (ok CONTRACT-DECIMALS))
(define-read-only (get-paused) (ok (var-get paused)))
(define-read-only (get-owner) (ok (var-get owner)))
(define-read-only (get-verifier) (ok (var-get verifier)))
(define-read-only (get-mint-rate) (ok (var-get mint-rate-per-gram)))
(define-read-only (get-total-supply) (ok (var-get total-supply)))

(define-read-only (get-balance-of (who principal))
  (ok (default-to u0 (get amount (map-get? balances { account: who })))))

(define-read-only (get-escrow-of (who principal))
  (ok (default-to u0 (get amount (map-get? escrow { account: who })))))

(define-read-only (get-proof (proof-id uint))
  (match (map-get? proofs { id: proof-id })
    proof (ok proof)
    (err u1)))

(define-read-only (get-order (order-id uint))
  (match (map-get? orders { id: order-id })
    order (ok order)
    (err u1)))

(define-read-only (is-owner (who principal))
  (match (var-get owner)
    o (ok (is-eq who o))
    none (ok false)))

(define-read-only (is-verifier (who principal))
  (let ((v (var-get verifier)))
    (match v
      ver (ok (is-eq who ver))
      none (match (var-get owner)
              o (ok (is-eq who o))
              none (ok false))))

;; =============================
;; Internal helpers (private-style)
;; =============================
(define-private (assert-not-paused)
  (if (var-get paused)
      ERR-PAUSED
      (ok true)))

(define-private (assert-owner-only (who principal))
  (match (var-get owner)
    some-owner (if (is-eq who some-owner)
                    (ok true)
                    ERR-UNAUTHORIZED)
    none ERR-UNAUTHORIZED))

(define-private (uadd (a uint) (b uint))
  (ok (+ a b)))

(define-private (usub (a uint) (b uint))
  (if (>= a b) (ok (- a b)) ERR-MATH))

(define-private (umul (a uint) (b uint))
  (ok (* a b)))

(define-private (balance-of! (who principal))
  (default-to u0 (get amount (map-get? balances { account: who }))))

(define-private (escrow-of! (who principal))
  (default-to u0 (get amount (map-get? escrow { account: who }))))

(define-private (set-balance! (who principal) (amt uint))
  (begin
    (map-set balances { account: who } { amount: amt })
    (ok true)))

(define-private (set-escrow! (who principal) (amt uint))
  (begin
    (map-set escrow { account: who } { amount: amt })
    (ok true)))

;; =============================
;; Administration
;; =============================
(define-public (initialize)
  (begin
    (if (is-some (var-get owner))
        ERR-ALREADY-INITIALIZED
        (begin
          (var-set owner (some tx-sender))
          (ok true)))))

(define-public (set-mint-rate (new-rate uint))
  (begin
    (unwrap! (assert-owner-only tx-sender) ERR-UNAUTHORIZED)
    (if (is-eq new-rate u0)
        ERR-INVALID-ARG
        (begin (var-set mint-rate-per-gram new-rate) (ok true)))))

(define-public (set-verifier (new-verifier principal))
  (begin
    (unwrap! (assert-owner-only tx-sender) ERR-UNAUTHORIZED)
    (var-set verifier (some new-verifier))
    (ok true)))

(define-public (clear-verifier)
  (begin
    (unwrap! (assert-owner-only tx-sender) ERR-UNAUTHORIZED)
    (var-set verifier none)
    (ok true)))

(define-public (pause)
  (begin
    (unwrap! (assert-owner-only tx-sender) ERR-UNAUTHORIZED)
    (var-set paused true)
    (ok true)))

(define-public (unpause)
  (begin
    (unwrap! (assert-owner-only tx-sender) ERR-UNAUTHORIZED)
    (var-set paused false)
    (ok true)))

;; =============================
;; Proof submission and approval (minting)
;; =============================
(define-public (submit-proof (meta-hash (buff 64)) (weight-grams uint))
  (begin
    (unwrap! (assert-not-paused) ERR-PAUSED)
    (if (is-eq weight-grams u0)
        ERR-INVALID-ARG
        (let
          (
            (id (var-get next-proof-id))
            (now block-height)
          )
          (begin
            (map-set proofs { id: id }
              {
                owner: tx-sender,
                meta-hash: meta-hash,
                weight-grams: weight-grams,
                approved: false,
                approved-at: now
              })
            (var-set next-proof-id (+ id u1))
            (ok id))))))

(define-private (is-authorized-verifier (who principal))
  (let ((v (var-get verifier)))
    (match v
      some-v (ok (is-eq who some-v))
      none (match (var-get owner)
              some-owner (ok (is-eq who some-owner))
              none (ok false)))))

(define-public (approve-proof (proof-id uint))
  (begin
    (unwrap! (assert-not-paused) ERR-PAUSED)
    (if (is-eq proof-id u0) ERR-INVALID-ARG
      (let (
            (auth (unwrap! (is-authorized-verifier tx-sender) false))
          )
        (if (is-eq auth true)
            (match (map-get? proofs { id: proof-id })
              proof-data
                (if (get approved proof-data)
                    ERR-ALREADY-APPROVED
                    (let (
                          (grams (get weight-grams proof-data))
                          (rate (var-get mint-rate-per-gram))
                          (recipient (get owner proof-data))
                          (minted (unwrap! (umul grams rate) ERR-MATH))
                          (old-bal (balance-of! recipient))
                          (new-bal (unwrap! (uadd old-bal minted) ERR-MATH))
                          (old-supply (var-get total-supply))
                          (new-supply (unwrap! (uadd old-supply minted) ERR-MATH))
                        )
                      (begin
                        (map-set proofs { id: proof-id }
                          {
                            owner: recipient,
                            meta-hash: (get meta-hash proof-data),
                            weight-grams: grams,
                            approved: true,
                            approved-at: block-height
                          })
                        (unwrap! (set-balance! recipient new-bal) ERR-MATH)
                        (var-set total-supply new-supply)
                        (ok minted)))
                ERR-NOT-FOUND))
            ERR-UNAUTHORIZED))))

;; =============================
;; Transfers
;; =============================
(define-public (transfer (to principal) (amount uint))
  (begin
    (unwrap! (assert-not-paused) ERR-PAUSED)
    (if (or (is-eq amount u0) (is-eq to tx-sender))
        (if (is-eq amount u0) ERR-INVALID-ARG (ok true))
        (let (
              (from-bal (balance-of! tx-sender))
            )
          (if (< from-bal amount)
              ERR-INSUFFICIENT-BAL
              (let (
                    (new-from (unwrap! (usub from-bal amount) ERR-MATH))
                    (to-bal (balance-of! to))
                    (new-to (unwrap! (uadd to-bal amount) ERR-MATH))
                  )
                (begin
                  (unwrap! (set-balance! tx-sender new-from) ERR-MATH)
                  (unwrap! (set-balance! to new-to) ERR-MATH)
                  (ok true)))))))

;; =============================
;; Marketplace (fixed-price order book)
;; =============================
(define-public (list-order (amount uint) (price-ustx uint))
  (begin
    (unwrap! (assert-not-paused) ERR-PAUSED)
    (if (or (is-eq amount u0) (is-eq price-ustx u0))
        ERR-INVALID-ARG
        (let (
              (avail (balance-of! tx-sender))
            )
          (if (< avail amount)
              ERR-INSUFFICIENT-BAL
              (let (
                    (esc (escrow-of! tx-sender))
                    (new-bal (unwrap! (usub avail amount) ERR-MATH))
                    (new-esc (unwrap! (uadd esc amount) ERR-MATH))
                    (oid (var-get next-order-id))
                  )
                (begin
                  (unwrap! (set-balance! tx-sender new-bal) ERR-MATH)
                  (unwrap! (set-escrow! tx-sender new-esc) ERR-MATH)
                  (map-set orders { id: oid }
                    { seller: tx-sender, amount: amount, price-ustx: price-ustx, open: true })
                  (var-set next-order-id (+ oid u1))
                  (ok oid)))))))

(define-public (cancel-order (order-id uint))
  (begin
    (unwrap! (assert-not-paused) ERR-PAUSED)
    (match (map-get? orders { id: order-id })
      order
        (if (not (is-eq (get seller order) tx-sender))
            ERR-UNAUTHORIZED
            (if (not (get open order))
                ERR-ORDER-CLOSED
                (let (
                      (remaining (get amount order))
                      (esc (escrow-of! tx-sender))
                      (bal (balance-of! tx-sender))
                      (new-esc (unwrap! (usub esc remaining) ERR-MATH))
                      (new-bal (unwrap! (uadd bal remaining) ERR-MATH))
                    )
                  (begin
                    (unwrap! (set-escrow! tx-sender new-esc) ERR-MATH)
                    (unwrap! (set-balance! tx-sender new-bal) ERR-MATH)
                    (map-set orders { id: order-id }
                      { seller: tx-sender, amount: u0, price-ustx: (get price-ustx order), open: false })
                    (ok true)))))
      ERR-NOT-FOUND))

(define-public (fill-order (order-id uint) (quantity uint))
  (begin
    (unwrap! (assert-not-paused) ERR-PAUSED)
    (if (is-eq quantity u0)
        ERR-INVALID-ARG
        (match (map-get? orders { id: order-id })
          order
            (if (not (get open order))
                ERR-ORDER-CLOSED
                (let (
                      (seller (get seller order))
                      (remaining (get amount order))
                      (price (get price-ustx order))
                    )
                  (if (> quantity remaining)
                      ERR-INVALID-ARG
                      (let (
                            (cost (unwrap! (umul quantity price) ERR-MATH))
                            (seller-esc (escrow-of! seller))
                            (buyer-bal (balance-of! tx-sender))
                            (new-seller-esc (unwrap! (usub seller-esc quantity) ERR-MATH))
                            (new-buyer-bal (unwrap! (uadd buyer-bal quantity) ERR-MATH))
                            (new-remaining (unwrap! (usub remaining quantity) ERR-MATH))
                          )
                        (begin
                          (match (stx-transfer? cost tx-sender seller)
                            result (if (is-ok result)
                                       (begin
                                         (unwrap! (set-escrow! seller new-seller-esc) ERR-MATH)
                                         (unwrap! (set-balance! tx-sender new-buyer-bal) ERR-MATH)
                                         (map-set orders { id: order-id }
                                           { seller: seller,
                                             amount: new-remaining,
                                             price-ustx: price,
                                             open: (not (is-eq new-remaining u0)) })
                                         (ok true))
                                       result))
                          )))))
          ERR-NOT-FOUND))))

;; =============================
;; Utility: faucet-like burn (optional)
;; =============================
(define-public (burn (amount uint))
  (begin
    (unwrap! (assert-not-paused) ERR-PAUSED)
    (if (is-eq amount u0)
        ERR-INVALID-ARG
        (let (
              (bal (balance-of! tx-sender))
            )
          (if (< bal amount)
              ERR-INSUFFICIENT-BAL
              (let ((new-bal (unwrap! (usub bal amount) ERR-MATH))
                    (supply (var-get total-supply)))
                (begin
                  (unwrap! (set-balance! tx-sender new-bal) ERR-MATH)
                  (var-set total-supply (unwrap! (usub supply amount) ERR-MATH))
                  (ok true)))))))
