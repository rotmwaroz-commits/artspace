;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; AgroAI - Verified Yield Forecasting Core Contract
;;
;; A simple, self-contained Clarity contract for crop yield forecast verification.
;; No traits and no cross-contract calls. Focused on core data and verification.
;;
;; Key capabilities:
;; - Farm registry (owner, region, crop, area)
;; - Verifier self-registration
;; - Seasonal forecast submissions with confidence and model hash
;; - Farmer-submitted actual yield
;; - Aggregation helpers (weighted mean by confidence)
;; - Idempotent stats materialization per (farm, season, idx)
;;
;; Design notes:
;; - Iteration limits use a fixed upper bound per season to keep recursion safe.
;; - All accounting is internal points (no tokens).
;; - Where global scanning would be required, we expose range-based updaters.
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants and errors
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-constant ERR-NOT-AUTHORIZED u100)
(define-constant ERR-ALREADY-EXISTS u101)
(define-constant ERR-NOT-FOUND u102)
(define-constant ERR-NOT-VERIFIER u103)
(define-constant ERR-ACTUAL-ALREADY u104)
(define-constant ERR-BAD-PARAMS u106)
(define-constant ERR-LIMIT-REACHED u107)

(define-constant MAX-FORECASTS-PER-SEASON u50)   ;; recursion-safe upper bound
(define-constant MAX-STRING-32 u32)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data variables
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-data-var next-farm-id uint u1)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Farm registry: id -> metadata
(define-map farms
  { id: uint }
  {
    owner: principal,
    region: (string-ascii 32),
    crop: (string-ascii 32),
    area: uint,                ;; hectares (or any unit)
    created-at: uint           ;; block height
  }
)

;; Verifier registry: principal -> bool
(define-map verifiers
  { who: principal }
  { enabled: bool }
)

;; Forecasts per (farm, season, idx)
(define-map forecasts
  { farm-id: uint, season: uint, idx: uint }
  {
    submitter: principal,
    forecast: uint,        ;; yield (e.g., tons)
    confidence: uint,      ;; 1..100 (percentage)
    model-hash: (buff 32), ;; opaque model or params hash
    submitted-at: uint
  }
)

;; Per (farm, season) counter of submitted forecasts
(define-map forecast-count
  { farm-id: uint, season: uint }
  { count: uint }
)

;; Actual yield per (farm, season)
(define-map actuals
  { farm-id: uint, season: uint }
  {
    actual: uint,
    submitted-by: principal,
    submitted-at: uint
  }
)

;; Idempotence marker for stats processing: true if (farm, season, idx) already materialized
(define-map processed
  { farm-id: uint, season: uint, idx: uint }
  { done: bool }
)

;; Verifier accuracy stats (materialized cumulatively)
(define-map verifier-stats
  { who: principal }
  {
    forecasts: uint,        ;; number of processed forecasts with known actual
    abs-error-sum: uint,    ;; sum of |forecast - actual|
    last-updated: uint
  }
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-private (abs-diff (a uint) (b uint))
  (if (>= a b) (- a b) (- b a))
)


(define-private (get-forecast-count (farm-id uint) (season uint))
  (get count (default-to {count: u0} (map-get? forecast-count {farm-id: farm-id, season: season}))))

(define-private (set-forecast-count (farm-id uint) (season uint) (new uint))
  (map-set forecast-count {farm-id: farm-id, season: season} {count: new}))

(define-private (is-verifier-enabled (p principal))
  (default-to false (get enabled (map-get? verifiers {who: p}))))


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public: Verifier registry
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (register-verifier)
  (begin
    (map-set verifiers {who: tx-sender} {enabled: true})
    (ok true)))

(define-public (unregister-verifier)
  (begin
    (map-set verifiers {who: tx-sender} {enabled: false})
    (ok true)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public: Farm management
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (register-farm (region (string-ascii 32)) (crop (string-ascii 32)) (area uint))
  (begin
    (if (or (is-eq area u0) (> (len region) MAX-STRING-32)) (err ERR-BAD-PARAMS)
      (let
        (
          (id (var-get next-farm-id))
          (height block-height)
        )
        (map-set farms {id: id}
          {
            owner: tx-sender,
            region: region,
            crop: crop,
            area: area,
            created-at: height
          })
        (var-set next-farm-id (+ id u1))
        (ok id)
      )
    )
  )
)

(define-public (update-farm (id uint) (region (string-ascii 32)) (crop (string-ascii 32)) (area uint))
  (let
    (
      (existing (map-get? farms {id: id}))
    )
(match existing
      (some farm)
        (if (is-eq (get owner farm) tx-sender)
            (begin
              (if (is-eq area u0) (err ERR-BAD-PARAMS)
                (begin
                  (map-set farms {id: id}
                    {
                      owner: (get owner farm),
                      region: region,
                      crop: crop,
                      area: area,
                      created-at: (get created-at farm)
                    })
                  (ok true)
                )
              )
            )
            (err ERR-NOT-AUTHORIZED)
        )
      (err ERR-NOT-FOUND)
    )
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public: Forecast submissions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (submit-forecast (farm-id uint) (season uint) (forecast uint) (confidence uint) (model-hash (buff 32)))
  (let
    (
      (is-ver (is-verifier-enabled tx-sender))
      (farm (map-get? farms {id: farm-id}))
      (cnt (get-forecast-count farm-id season))
    )
    (if (not is-ver) (err ERR-NOT-VERIFIER)
(match farm
        (some f)
          (if (or (is-eq forecast u0) (is-eq season u0) (or (is-eq confidence u0) (> confidence u100)))
              (err ERR-BAD-PARAMS)
              (if (>= cnt MAX-FORECASTS-PER-SEASON)
                  (err ERR-LIMIT-REACHED)
                  (let
                    (
                      (idx (+ cnt u1))
                      (height block-height)
                    )
                    (map-set forecasts {farm-id: farm-id, season: season, idx: idx}
                      {
                        submitter: tx-sender,
                        forecast: forecast,
                        confidence: confidence,
                        model-hash: model-hash,
                        submitted-at: height
                      })
                    (set-forecast-count farm-id season idx)
                    (ok true)
                  )
              )
          )
        (err ERR-NOT-FOUND)
      )
    )
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public: Actual yield submission (by farm owner)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (set-actual (farm-id uint) (season uint) (actual uint))
  (let
    (
      (farm (map-get? farms {id: farm-id}))
      (existing (map-get? actuals {farm-id: farm-id, season: season}))
    )
    (match farm
      (some f)
        (if (not (is-eq (get owner f) tx-sender))
            (err ERR-NOT-AUTHORIZED)
            (if (or (is-eq actual u0) (is-eq season u0)) (err ERR-BAD-PARAMS)
              (match existing
                (some prev) (err ERR-ACTUAL-ALREADY)
                none
                  (begin
                    (map-set actuals {farm-id: farm-id, season: season}
                      {
                        actual: actual,
                        submitted-by: tx-sender,
                        submitted-at: block-height
                      })
                    (ok true)
                  )
              )
            )
        )
      (err ERR-NOT-FOUND)
    )
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public: Materialize verifier stats for a single index (idempotent)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (update-stats-one (farm-id uint) (season uint) (idx uint))
  (begin
    (if (or (is-eq farm-id u0) (is-eq season u0) (is-eq idx u0)) (err ERR-BAD-PARAMS)
      (let
        (
          (act (map-get? actuals {farm-id: farm-id, season: season}))
          (row (map-get? forecasts {farm-id: farm-id, season: season, idx: idx}))
          (mark (map-get? processed {farm-id: farm-id, season: season, idx: idx}))
        )
          (match act
            (some actual)
              (match mark
              (some m)
                (if (get done m)
                    (ok false)
                    (match row
                      (some r)
                        (begin
                          (map-set processed {farm-id: farm-id, season: season, idx: idx} {done: true})
                          (let
                            (
                              (sub (get submitter r))
                              (diff (abs-diff (get forecast r) (get actual actual)))
                              (prev (map-get? verifier-stats {who: (get submitter r)}))
                            )
                            (match prev
                              p
                                (map-set verifier-stats {who: sub}
                                  {
                                    forecasts: (+ (get forecasts p) u1),
                                    abs-error-sum: (+ (get abs-error-sum p) diff),
                                    last-updated: block-height
                                  })
                              none
                                (map-set verifier-stats {who: sub}
                                  {
                                    forecasts: u1,
                                    abs-error-sum: diff,
                                    last-updated: block-height
                                  })
                            )
                          )
                          (ok true)
                        )
                      (err ERR-NOT-FOUND)
                    )
                )
              (match row
                (some r)
                  (begin
                    (map-set processed {farm-id: farm-id, season: season, idx: idx} {done: true})
                    (let
                      (
                        (sub (get submitter r))
                        (diff (abs-diff (get forecast r) (get actual actual)))
                        (prev (map-get? verifier-stats {who: (get submitter r)}))
                      )
                      (match prev
                        p
                          (map-set verifier-stats {who: sub}
                            {
                              forecasts: (+ (get forecasts p) u1),
                              abs-error-sum: (+ (get abs-error-sum p) diff),
                              last-updated: block-height
                            })
                        none
                          (map-set verifier-stats {who: sub}
                            {
                              forecasts: u1,
                              abs-error-sum: diff,
                              last-updated: block-height
                            })
                      )
                    )
                    (ok true)
                  )
                (err ERR-NOT-FOUND)
              )
            )
          (err ERR-NOT-FOUND)
        )
      )
    )
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Read-only: views and aggregations
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-read-only (is-verifier (who principal))
  (is-verifier-enabled who)
)

(define-read-only (get-farm (id uint))
  (map-get? farms {id: id})
)

(define-read-only (get-forecast (farm-id uint) (season uint) (idx uint))
  (map-get? forecasts {farm-id: farm-id, season: season, idx: idx})
)

(define-read-only (count-forecasts (farm-id uint) (season uint))
  (get-forecast-count farm-id season)
)

(define-read-only (get-actual (farm-id uint) (season uint))
  (map-get? actuals {farm-id: farm-id, season: season})
)

;; Weighted mean by confidence, rounded down
;; Absolute deviation between a forecast index and actual (if any)
(define-read-only (deviation (farm-id uint) (season uint) (idx uint))
  (let
    (
      (f (map-get? forecasts {farm-id: farm-id, season: season, idx: idx}))
      (a (map-get? actuals {farm-id: farm-id, season: season}))
    )
    (match f
      (some fv)
        (match a
          (some av) (some (abs-diff (get forecast fv) (get actual av)))
          none
        )
      none
    )
  )
)

(define-read-only (verifier-stats-of (who principal))
  (map-get? verifier-stats {who: who})
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Private/internal helpers (no recursion)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
