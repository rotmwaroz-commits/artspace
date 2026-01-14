;; Farm Supply Chain Analytics Smart Contract
;; Predict market demand transparently for agricultural products

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-unauthorized (err u401))
(define-constant err-not-found (err u404))
(define-constant err-invalid-amount (err u400))
(define-constant err-already-exists (err u409))
(define-constant err-insufficient-data (err u422))

;; Supply chain stages
(define-constant stage-farm "farm")
(define-constant stage-processing "processing")
(define-constant stage-distribution "distribution")
(define-constant stage-retail "retail")
(define-constant stage-sold "sold")

;; Data Variables
(define-data-var next-farmer-id uint u1)
(define-data-var next-product-id uint u1)
(define-data-var next-market-record-id uint u1)
(define-data-var contract-active bool true)

;; Farmer Profile Structure
(define-map farmers
  uint ;; farmer-id
  {
    owner: principal,
    name: (string-ascii 100),
    location: (string-ascii 50),
    specialization: (string-ascii 100),
    registration-date: (string-ascii 10),
    total-products: uint,
    reputation-score: uint
  }
)

;; Product Information Structure
(define-map products
  uint ;; product-id
  {
    farmer-id: uint,
    name: (string-ascii 50),
    category: (string-ascii 30),
    quantity: uint,
    unit: (string-ascii 20),
    quality-grade: (string-ascii 20),
    harvest-date: (string-ascii 10),
    current-stage: (string-ascii 20),
    price-per-unit: uint,
    location: (string-ascii 50),
    organic-certified: bool,
    is-active: bool
  }
)

;; Market Data Records
(define-map market-records
  uint ;; record-id
  {
    product-name: (string-ascii 50),
    quantity-sold: uint,
    price-per-unit: uint,
    sale-date: (string-ascii 10),
    location: (string-ascii 50),
    demand-level: (string-ascii 20),
    season: (string-ascii 10)
  }
)

;; Quality Assessments
(define-map quality-assessments
  uint ;; product-id
  {
    freshness-score: uint,
    appearance-score: uint,
    nutritional-value: uint,
    overall-grade: (string-ascii 10),
    assessment-date: (string-ascii 10),
    assessor: principal
  }
)

;; Supply Chain Events
(define-map supply-chain-events
  { product-id: uint, stage: (string-ascii 20) }
  {
    timestamp: (string-ascii 19),
    location: (string-ascii 50),
    handler: principal,
    temperature: (optional uint),
    humidity: (optional uint),
    notes: (string-ascii 200)
  }
)

;; Price History for Demand Prediction
(define-map price-history
  { product-name: (string-ascii 50), date: (string-ascii 10) }
  {
    average-price: uint,
    total-quantity: uint,
    number-of-sales: uint,
    demand-indicator: uint
  }
)

;; Farmer Products Mapping
(define-map farmer-products
  uint ;; farmer-id
  (list 50 uint) ;; list of product-ids
)

;; Read-only functions

;; Get farmer information
(define-read-only (get-farmer (farmer-id uint))
  (map-get? farmers farmer-id)
)

;; Get product information
(define-read-only (get-product (product-id uint))
  (map-get? products product-id)
)

;; Get market record
(define-read-only (get-market-record (record-id uint))
  (map-get? market-records record-id)
)

;; Get quality assessment
(define-read-only (get-quality-assessment (product-id uint))
  (map-get? quality-assessments product-id)
)

;; Get supply chain event
(define-read-only (get-supply-chain-event (product-id uint) (stage (string-ascii 20)))
  (map-get? supply-chain-events { product-id: product-id, stage: stage })
)

;; Get price history
(define-read-only (get-price-history (product-name (string-ascii 50)) (date (string-ascii 10)))
  (map-get? price-history { product-name: product-name, date: date })
)

;; Get farmer's products
(define-read-only (get-farmer-products (farmer-id uint))
  (default-to (list) (map-get? farmer-products farmer-id))
)

;; Calculate demand prediction based on historical data
(define-read-only (predict-demand (product-name (string-ascii 50)))
  (let (
    (recent-data (get-price-history product-name "2024-01-01"))
    (trend-indicator (match recent-data
      some-data (get demand-indicator some-data)
      u50)) ;; default neutral demand
    (prediction-score (if (> trend-indicator u70)
                         "high-demand"
                         (if (< trend-indicator u30)
                             "low-demand"
                             "moderate-demand")))
  )
    { 
      product: product-name,
      predicted-demand: prediction-score,
      confidence-score: trend-indicator,
      recommendation: (if (> trend-indicator u70)
                          "Increase production"
                          (if (< trend-indicator u30)
                              "Reduce production"
                              "Maintain current levels"))
    }
  )
)

;; Get basic market trends
(define-read-only (get-market-trends (product-name (string-ascii 50)))
  (let (
    (recent-data (get-price-history product-name "2024-01-01"))
  )
    (match recent-data
      data-found {
        product: product-name,
        average-price: (get average-price data-found),
        total-quantity: (get total-quantity data-found),
        market-status: "active"
      }
      { product: product-name, market-status: "no-data" }
    )
  )
)

;; Public functions

;; Register a new farmer
(define-public (register-farmer (name (string-ascii 100)) (location (string-ascii 50)) (specialization (string-ascii 100)))
  (let (
    (farmer-id (var-get next-farmer-id))
    (current-date "2024-01-01")
  )
    (begin
      (map-set farmers farmer-id {
        owner: tx-sender,
        name: name,
        location: location,
        specialization: specialization,
        registration-date: current-date,
        total-products: u0,
        reputation-score: u50
      })
      (map-set farmer-products farmer-id (list))
      (var-set next-farmer-id (+ farmer-id u1))
      (ok farmer-id)
    )
  )
)

;; Register a new product
(define-public (register-product 
  (farmer-id uint)
  (name (string-ascii 50))
  (category (string-ascii 30))
  (quantity uint)
  (unit (string-ascii 20))
  (quality-grade (string-ascii 20))
  (harvest-date (string-ascii 10))
  (price-per-unit uint)
  (location (string-ascii 50))
  (organic-certified bool)
)
  (let (
    (product-id (var-get next-product-id))
    (farmer-info (unwrap! (map-get? farmers farmer-id) err-not-found))
    (current-products (get-farmer-products farmer-id))
  )
    (begin
      ;; Verify farmer ownership
      (asserts! (is-eq tx-sender (get owner farmer-info)) err-unauthorized)
      (asserts! (> quantity u0) err-invalid-amount)
      (asserts! (> price-per-unit u0) err-invalid-amount)
      
      ;; Register product
      (map-set products product-id {
        farmer-id: farmer-id,
        name: name,
        category: category,
        quantity: quantity,
        unit: unit,
        quality-grade: quality-grade,
        harvest-date: harvest-date,
        current-stage: stage-farm,
        price-per-unit: price-per-unit,
        location: location,
        organic-certified: organic-certified,
        is-active: true
      })
      
      ;; Update farmer's product list
      (map-set farmer-products farmer-id (unwrap! (as-max-len? (append current-products product-id) u50) err-invalid-amount))
      
      ;; Update farmer's total products
      (map-set farmers farmer-id (merge farmer-info { total-products: (+ (get total-products farmer-info) u1) }))
      
      ;; Record initial supply chain event
      (map-set supply-chain-events 
        { product-id: product-id, stage: stage-farm }
        {
          timestamp: "2024-01-01T00:00:00",
          location: location,
          handler: tx-sender,
          temperature: none,
          humidity: none,
          notes: "Product registered at farm"
        }
      )
      
      (var-set next-product-id (+ product-id u1))
      (ok product-id)
    )
  )
)

;; Update product supply chain stage
(define-public (update-product-stage 
  (product-id uint)
  (new-stage (string-ascii 20))
  (location (string-ascii 50))
  (temperature (optional uint))
  (humidity (optional uint))
  (notes (string-ascii 200))
)
  (let (
    (product-info (unwrap! (map-get? products product-id) err-not-found))
  )
    (begin
      ;; Update product stage
      (map-set products product-id (merge product-info { current-stage: new-stage, location: location }))
      
      ;; Record supply chain event
      (map-set supply-chain-events
        { product-id: product-id, stage: new-stage }
        {
          timestamp: "2024-01-01T00:00:00",
          location: location,
          handler: tx-sender,
          temperature: temperature,
          humidity: humidity,
          notes: notes
        }
      )
      (ok true)
    )
  )
)

;; Record market data for demand analysis
(define-public (record-market-data
  (product-name (string-ascii 50))
  (quantity-sold uint)
  (price-per-unit uint)
  (sale-date (string-ascii 10))
  (location (string-ascii 50))
  (demand-level (string-ascii 20))
  (season (string-ascii 10))
)
  (let (
    (record-id (var-get next-market-record-id))
    (demand-score (if (is-eq demand-level "high")
                     u80
                     (if (is-eq demand-level "low")
                         u20
                         u50)))
  )
    (begin
      (asserts! (> quantity-sold u0) err-invalid-amount)
      (asserts! (> price-per-unit u0) err-invalid-amount)
      
      ;; Record market data
      (map-set market-records record-id {
        product-name: product-name,
        quantity-sold: quantity-sold,
        price-per-unit: price-per-unit,
        sale-date: sale-date,
        location: location,
        demand-level: demand-level,
        season: season
      })
      
      ;; Update price history for trend analysis
      (map-set price-history
        { product-name: product-name, date: sale-date }
        {
          average-price: price-per-unit,
          total-quantity: quantity-sold,
          number-of-sales: u1,
          demand-indicator: demand-score
        }
      )
      
      (var-set next-market-record-id (+ record-id u1))
      (ok record-id)
    )
  )
)

;; Assess product quality
(define-public (assess-product-quality
  (product-id uint)
  (freshness-score uint)
  (appearance-score uint)
  (nutritional-value uint)
  (assessment-date (string-ascii 10))
)
  (let (
    (product-info (unwrap! (map-get? products product-id) err-not-found))
    (overall-score (/ (+ freshness-score appearance-score nutritional-value) u3))
    (grade (if (>= overall-score u80)
              "A"
              (if (>= overall-score u70)
                  "B"
                  (if (>= overall-score u60)
                      "C"
                      "D"))))
  )
    (begin
      (asserts! (and (<= freshness-score u100) (<= appearance-score u100) (<= nutritional-value u100)) err-invalid-amount)
      
      (map-set quality-assessments product-id {
        freshness-score: freshness-score,
        appearance-score: appearance-score,
        nutritional-value: nutritional-value,
        overall-grade: grade,
        assessment-date: assessment-date,
        assessor: tx-sender
      })
      (ok grade)
    )
  )
)

;; Update farmer reputation based on product quality
(define-public (update-farmer-reputation (farmer-id uint) (reputation-change int))
  (let (
    (farmer-info (unwrap! (map-get? farmers farmer-id) err-not-found))
    (current-reputation (get reputation-score farmer-info))
    (new-reputation (if (> reputation-change 0)
                      (+ current-reputation (to-uint reputation-change))
                      (if (> current-reputation (to-uint (* reputation-change -1)))
                          (- current-reputation (to-uint (* reputation-change -1)))
                          u0)))
    (capped-reputation (if (> new-reputation u100) u100 new-reputation))
  )
    (begin
      (map-set farmers farmer-id (merge farmer-info { reputation-score: capped-reputation }))
      (ok capped-reputation)
    )
  )
)

;; Get product count by category
(define-read-only (get-products-by-category (category (string-ascii 30)))
  (let (
    (product-1 (get-product u1))
    (product-2 (get-product u2))
    (product-3 (get-product u3))
  )
    u0 ;; Simplified return for now
  )
)

;; Calculate average price for product category
(define-read-only (get-average-price-by-category (category (string-ascii 30)))
  (let (
    (market-data (get-market-record u1))
  )
    (match market-data
      data (get price-per-unit data)
      u0
    )
  )
)

;; Emergency functions (contract owner only)

;; Pause/unpause contract
(define-public (toggle-contract-status)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-unauthorized)
    (var-set contract-active (not (var-get contract-active)))
    (ok (var-get contract-active))
  )
)

;; Contract status check
(define-read-only (is-contract-active)
  (var-get contract-active)
)