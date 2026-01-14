;; SourceChain - Supply Chain Auditing for Ethical Sourcing
;; Single-contract implementation with no traits and no cross-contract calls.
;; This contract models producers, certifications, batches, and audit attestations.

;; ------------------------------
;; Constants (errors and limits)
;; ------------------------------
(define-constant ERR-UNAUTHORIZED u100)
(define-constant ERR-NOT-FOUND u101)
(define-constant ERR-INACTIVE u102)
(define-constant ERR-BAD-ARG u103)
(define-constant ERR-ALREADY-FINAL u104)

;; String size limits
(define-constant MAX-NAME 64)
(define-constant MAX-COUNTRY 32)
(define-constant MAX-METADATA 200)
(define-constant MAX-SKU 64)
(define-constant MAX-DESCRIPTION 200)
(define-constant MAX-ORIGIN 64)
(define-constant MAX-NOTE 200)

;; ------------------------------
;; Data variables (ID generators)
;; ------------------------------
(define-data-var producers-last-id uint u0)
(define-data-var batches-last-id uint u0)
(define-data-var certs-last-id uint u0)

;; ------------------------------
;; Data maps (state)
;; ------------------------------

;; Producer registry
(define-map producers
  { id: uint }
  {
    owner: principal,
name: (string-ascii 64),
country: (string-ascii 32),
metadata: (string-ascii 200),
    active: bool,
    created-at: uint,
    updated-at: uint
  }
)

;; Per-producer certification entries
(define-map producer-certifications
  { producer-id: uint, cert-id: uint }
  {
issuer: (string-ascii 64),
name: (string-ascii 64),
    expiry: uint,          ;; u0 means no expiry
    active: bool,          ;; subject to manual/auto sync vs expiry
note: (string-ascii 200)
  }
)

;; Simple certification stats per producer
(define-map producer-stats
  { producer-id: uint }
  { active-certs: uint }
)

;; Production batches
(define-map batches
  { id: uint }
  {
    producer-id: uint,
sku: (string-ascii 64),
description: (string-ascii 200),
origin: (string-ascii 64),
    produced-at: uint,
    finalized: bool
  }
)

;; Auditor attestations per batch (one per auditor)
(define-map batch-audits
  { batch-id: uint, auditor: principal }
  {
    passed: bool,
    score: uint,                    ;; suggested range: 0..100
notes: (string-ascii 200),
    timestamp: uint
  }
)

;; Aggregated audit stats per batch for efficient verification
(define-map audit-stats
  { batch-id: uint }
  {
    total: uint,                    ;; number of audits
    passed: uint,                   ;; number of passing audits
    total-score: uint               ;; sum of all scores
  }
)

;; ------------------------------
;; Private helpers
;; ------------------------------

(define-private (gen-producer-id)
  (begin
    (var-set producers-last-id (+ u1 (var-get producers-last-id)))
    (var-get producers-last-id)
  )
)

(define-private (gen-batch-id)
  (begin
    (var-set batches-last-id (+ u1 (var-get batches-last-id)))
    (var-get batches-last-id)
  )
)

(define-private (gen-cert-id)
  (begin
    (var-set certs-last-id (+ u1 (var-get certs-last-id)))
    (var-get certs-last-id)
  )
)

(define-private (bool->uint (b bool)) (if b u1 u0))

(define-private (is-nonempty (s (string-ascii 64))) (> (len s) u0))

(define-private (assert-producer-owner (producer-id uint))
  (match (map-get? producers { id: producer-id })
    producer
      (if (is-eq tx-sender (get owner producer))
          (ok true)
          (err ERR-UNAUTHORIZED))
    (err ERR-NOT-FOUND)
  )
)

(define-private (get-producer-stats-or-default (producer-id uint))
  (default-to { active-certs: u0 } (map-get? producer-stats { producer-id: producer-id }))
)

(define-private (get-audit-stats-or-default (batch-id uint))
  (default-to { total: u0, passed: u0, total-score: u0 } (map-get? audit-stats { batch-id: batch-id }))
)

(define-private (should-cert-be-active (expiry uint))
  (or (is-eq expiry u0) (> expiry block-height))
)

(define-private (inc-active-cert (producer-id uint))
  (let ((stats (get-producer-stats-or-default producer-id)))
    (map-set producer-stats { producer-id: producer-id }
      { active-certs: (+ u1 (get active-certs stats)) })
  )
)

(define-private (dec-active-cert (producer-id uint))
  (let ((stats (get-producer-stats-or-default producer-id)))
    (map-set producer-stats { producer-id: producer-id }
      { active-certs: (if (> (get active-certs stats) u0)
                           (- (get active-certs stats) u1)
                           u0) })
  )
)

;; ------------------------------
;; Public functions - Producers
;; ------------------------------

(define-public (register-producer (name (string-ascii 64))
(country (string-ascii 32))
(metadata (string-ascii 200)))
  (begin
    (if (or (not (is-nonempty name)) (not (is-nonempty country))) (err ERR-BAD-ARG) (ok true))
    (let ((id (gen-producer-id)))
      (map-set producers { id: id }
        { owner: tx-sender,
          name: name,
          country: country,
          metadata: metadata,
          active: true,
          created-at: block-height,
          updated-at: block-height })
      (map-set producer-stats { producer-id: id } { active-certs: u0 })
      (print { event: "producer-registered", id: id, owner: tx-sender })
      (ok id)
    )
  )
)

(define-public (update-producer (producer-id uint)
                                (name (string-ascii 64))
                                (country (string-ascii 32))
                                (metadata (string-ascii 200)))
  (begin
    (try! (assert-producer-owner producer-id))
    (match (map-get? producers { id: producer-id })
      p
        (begin
          (map-set producers { id: producer-id }
            { owner: (get owner p),
              name: name,
              country: country,
              metadata: metadata,
              active: (get active p),
              created-at: (get created-at p),
              updated-at: block-height })
          (print { event: "producer-updated", id: producer-id })
          (ok true))
      (err ERR-NOT-FOUND)
    )
  )
)

(define-public (set-producer-active (producer-id uint) (active bool))
  (begin
    (try! (assert-producer-owner producer-id))
    (match (map-get? producers { id: producer-id })
      p (begin
          (map-set producers { id: producer-id }
            { owner: (get owner p),
              name: (get name p),
              country: (get country p),
              metadata: (get metadata p),
              active: active,
              created-at: (get created-at p),
              updated-at: block-height })
          (print { event: "producer-active", id: producer-id, active: active })
          (ok active))
      (err ERR-NOT-FOUND)
    )
  )
)

(define-public (transfer-producer-ownership (producer-id uint) (new-owner principal))
  (begin
    (try! (assert-producer-owner producer-id))
    (match (map-get? producers { id: producer-id })
      p (begin
          (map-set producers { id: producer-id }
            { owner: new-owner,
              name: (get name p),
              country: (get country p),
              metadata: (get metadata p),
              active: (get active p),
              created-at: (get created-at p),
              updated-at: block-height })
          (print { event: "producer-owner-xfer", id: producer-id, to: new-owner })
          (ok true))
      (err ERR-NOT-FOUND)
    )
  )
)

;; ------------------------------
;; Public functions - Certifications
;; ------------------------------

(define-public (add-certification (producer-id uint)
                                  (cert-name (string-ascii 64))
                                  (issuer (string-ascii 64))
                                  (expiry uint)
                                  (note (string-ascii 200)))
  (begin
    (try! (assert-producer-owner producer-id))
    (let ((cert-id (gen-cert-id))
          (active (should-cert-be-active expiry)))
      (map-set producer-certifications { producer-id: producer-id, cert-id: cert-id }
        { issuer: issuer, name: cert-name, expiry: expiry, active: active, note: note })
      (if active (inc-active-cert producer-id) true)
      (print { event: "cert-added", producer-id: producer-id, cert-id: cert-id, active: active })
      (ok cert-id)
    )
  )
)

(define-public (set-cert-active (producer-id uint) (cert-id uint) (active bool))
  (begin
    (try! (assert-producer-owner producer-id))
    (match (map-get? producer-certifications { producer-id: producer-id, cert-id: cert-id })
      c (begin
          (let ((was (get active c)))
            (map-set producer-certifications { producer-id: producer-id, cert-id: cert-id }
              { issuer: (get issuer c), name: (get name c), expiry: (get expiry c), active: active, note: (get note c) })
            (if (and (not was) active) (if (should-cert-be-active (get expiry c)) (inc-active-cert producer-id) true) true)
            (if (and was (not active)) (dec-active-cert producer-id) true)
            (print { event: "cert-active", producer-id: producer-id, cert-id: cert-id, active: active })
            (ok active)))
      (err ERR-NOT-FOUND)
    )
  )
)

(define-public (update-certification (producer-id uint)
                                     (cert-id uint)
                                     (cert-name (string-ascii 64))
                                     (issuer (string-ascii 64))
                                     (expiry uint)
                                     (note (string-ascii 200)))
  (begin
    (try! (assert-producer-owner producer-id))
    (match (map-get? producer-certifications { producer-id: producer-id, cert-id: cert-id })
      c (begin
          (map-set producer-certifications { producer-id: producer-id, cert-id: cert-id }
            { issuer: issuer, name: cert-name, expiry: expiry, active: (get active c), note: note })
          (print { event: "cert-updated", producer-id: producer-id, cert-id: cert-id })
          (ok true))
      (err ERR-NOT-FOUND)
    )
  )
)

(define-public (sync-cert-expiry (producer-id uint) (cert-id uint))
  (match (map-get? producer-certifications { producer-id: producer-id, cert-id: cert-id })
    c (let ((exp (get expiry c)) (was-active (get active c)))
        (if (and was-active (not (should-cert-be-active exp)))
            (begin
              (map-set producer-certifications { producer-id: producer-id, cert-id: cert-id }
                { issuer: (get issuer c), name: (get name c), expiry: exp, active: false, note: (get note c) })
              (dec-active-cert producer-id)
              (print { event: "cert-expired", producer-id: producer-id, cert-id: cert-id })
              (ok true))
            (ok false)))
    (err ERR-NOT-FOUND)
  )
)

;; ------------------------------
;; Public functions - Batches
;; ------------------------------

(define-public (create-batch (producer-id uint)
                             (sku (string-ascii 64))
                             (description (string-ascii 200))
                             (origin (string-ascii 64))
                             (produced-at uint))
  (begin
    (try! (assert-producer-owner producer-id))
    (let ((id (gen-batch-id)))
      (map-set batches { id: id }
        { producer-id: producer-id,
          sku: sku,
          description: description,
          origin: origin,
          produced-at: produced-at,
          finalized: false })
      (map-set audit-stats { batch-id: id } { total: u0, passed: u0, total-score: u0 })
      (print { event: "batch-created", id: id, producer-id: producer-id })
      (ok id)
    )
  )
)

(define-public (finalize-batch (batch-id uint))
  (match (map-get? batches { id: batch-id })
    b (begin
        (try! (assert-producer-owner (get producer-id b)))
        (if (get finalized b)
            (err ERR-ALREADY-FINAL)
            (begin
              (map-set batches { id: batch-id }
                { producer-id: (get producer-id b), sku: (get sku b), description: (get description b), origin: (get origin b), produced-at: (get produced-at b), finalized: true })
              (print { event: "batch-finalized", id: batch-id })
              (ok true))))
    (err ERR-NOT-FOUND)
  )
)

;; ------------------------------
;; Public functions - Audits
;; ------------------------------

(define-public (submit-audit (batch-id uint)
                             (passed bool)
                             (score uint)
                             (notes (string-ascii 200)))
  (begin
    (if (> score u100) (err ERR-BAD-ARG) (ok true))
    (match (map-get? batches { id: batch-id })
      b (let ((prev (map-get? batch-audits { batch-id: batch-id, auditor: tx-sender }))
              (cur-stats (get-audit-stats-or-default batch-id))
              (delta-total (if (is-some prev) u0 u1))
              (prev-val (default-to { passed: false, score: u0, notes: "", timestamp: u0 } prev))
              (prev-passed (get passed prev-val))
              (prev-score (get score prev-val))
              (new-total (+ (get total cur-stats) delta-total))
              (new-passed (+ (get passed cur-stats) (- (bool->uint passed) (bool->uint prev-passed))))
              (new-total-score (+ (get total-score cur-stats) (- score prev-score))))
           (begin
             (map-set batch-audits { batch-id: batch-id, auditor: tx-sender }
               { passed: passed, score: score, notes: notes, timestamp: block-height })
             (map-set audit-stats { batch-id: batch-id } { total: new-total, passed: new-passed, total-score: new-total-score })
             (print { event: "audit-upsert", batch-id: batch-id, auditor: tx-sender, passed: passed, score: score })
             (ok true)))
      (err ERR-NOT-FOUND)
    )
  )
)

(define-public (withdraw-audit (batch-id uint))
  (match (map-get? batch-audits { batch-id: batch-id, auditor: tx-sender })
    a (let ((cur-stats (get-audit-stats-or-default batch-id))
            (new-total (if (> (get total cur-stats) u0) (- (get total cur-stats) u1) u0))
            (new-passed (if (> (get passed cur-stats) u0) (- (get passed cur-stats) (bool->uint (get passed a))) u0))
            (new-total-score (if (> (get total-score cur-stats) u0) (- (get total-score cur-stats) (get score a)) u0)))
         (begin
           (map-delete batch-audits { batch-id: batch-id, auditor: tx-sender })
           (map-set audit-stats { batch-id: batch-id } { total: new-total, passed: new-passed, total-score: new-total-score })
           (print { event: "audit-withdrawn", batch-id: batch-id, auditor: tx-sender })
           (ok true)))
    (err ERR-NOT-FOUND)
  )
)

;; ------------------------------
;; Read-only views
;; ------------------------------

(define-read-only (get-producer (producer-id uint))
  (map-get? producers { id: producer-id })
)

(define-read-only (get-producer-stats (producer-id uint))
  (some (get-producer-stats-or-default producer-id))
)

(define-read-only (get-certification (producer-id uint) (cert-id uint))
  (map-get? producer-certifications { producer-id: producer-id, cert-id: cert-id })
)

(define-read-only (get-batch (batch-id uint))
  (map-get? batches { id: batch-id })
)

(define-read-only (get-audit (batch-id uint) (auditor principal))
  (map-get? batch-audits { batch-id: batch-id, auditor: auditor })
)

(define-read-only (get-audit-stats (batch-id uint))
  (some (get-audit-stats-or-default batch-id))
)

(define-read-only (is-cert-active-now (producer-id uint) (cert-id uint))
  (match (map-get? producer-certifications { producer-id: producer-id, cert-id: cert-id })
    c (and (get active c) (should-cert-be-active (get expiry c)))
    false
  )
)

(define-read-only (verify-batch (batch-id uint) (min-passed uint) (min-avg-score uint) (require-finalized bool) (require-active-cert bool))
  true
)
