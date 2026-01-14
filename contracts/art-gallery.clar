;; ArtSpace - Blockchain Art Gallery Smart Contract
;; A decentralized platform for curating and trading NFTs representing physical artworks

;; ===================================
;; CONSTANTS AND ERROR CODES
;; ===================================

(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u401))
(define-constant ERR-ALREADY-EXISTS (err u402))
(define-constant ERR-NOT-FOUND (err u404))
(define-constant ERR-INVALID-PRICE (err u400))
(define-constant ERR-INSUFFICIENT-FUNDS (err u403))
(define-constant ERR-NOT-OWNER (err u405))
(define-constant ERR-ARTWORK-NOT-VERIFIED (err u406))
(define-constant ERR-ALREADY-VERIFIED (err u407))
(define-constant ERR-INVALID-ROYALTY (err u408))
(define-constant ERR-EXHIBITION-FULL (err u409))
(define-constant ERR-NOT-FOR-SALE (err u410))

;; Platform constants
(define-constant MAX-ROYALTY-RATE u1000) ;; 10% maximum royalty
(define-constant MAX-EXHIBITION-SIZE u50) ;; Maximum artworks per exhibition
(define-constant PLATFORM-FEE-RATE u250) ;; 2.5% platform fee

;; ===================================
;; DATA VARIABLES
;; ===================================

(define-data-var next-artwork-id uint u1)
(define-data-var next-exhibition-id uint u1)
(define-data-var platform-treasury principal CONTRACT-OWNER)
(define-data-var total-artworks-count uint u0)
(define-data-var total-sales-volume uint u0)

;; ===================================
;; DATA MAPS
;; ===================================

;; Artwork storage with comprehensive metadata
(define-map artworks uint {
  artist: principal,
  title: (string-ascii 100),
  description: (string-ascii 500),
  medium: (string-ascii 50),
  dimensions: (string-ascii 50),
  year-created: uint,
  price: uint,
  royalty-rate: uint,
  is-verified: bool,
  is-for-sale: bool,
  current-owner: principal,
  creation-block: uint,
  image-hash: (string-ascii 64),
  physical-location: (string-ascii 100)
})

;; User profiles with role management
(define-map user-profiles principal {
  display-name: (string-ascii 50),
  bio: (string-ascii 200),
  is-artist: bool,
  is-curator: bool,
  is-collector: bool,
  artworks-created: uint,
  artworks-owned: uint,
  total-sales: uint,
  joined-block: uint
})

;; Gallery exhibitions for curated collections
(define-map exhibitions uint {
  title: (string-ascii 100),
  description: (string-ascii 300),
  curator: principal,
  start-block: uint,
  end-block: uint,
  artwork-count: uint,
  is-active: bool,
  featured: bool
})

;; Exhibition artwork relationships
(define-map exhibition-artworks {exhibition-id: uint, artwork-id: uint} bool)

;; Artwork ownership history for provenance
(define-map ownership-history {artwork-id: uint, sequence: uint} {
  previous-owner: principal,
  new-owner: principal,
  sale-price: uint,
  transaction-block: uint,
  transaction-hash: (string-ascii 64)
})

;; Artist verification and curator authorization
(define-map authorized-curators principal bool)
(define-map verified-artists principal bool)

;; Sales tracking and marketplace functionality
(define-map active-listings uint {
  seller: principal,
  price: uint,
  listed-block: uint,
  expires-block: uint
})

;; Royalty payments tracking
(define-map royalty-payments {artwork-id: uint, payment-id: uint} {
  artist: principal,
  amount: uint,
  payment-block: uint,
  from-sale-price: uint
})

;; ===================================
;; PRIVATE FUNCTIONS
;; ===================================

(define-private (is-contract-owner (user principal))
  (is-eq user CONTRACT-OWNER)
)

(define-private (is-authorized-curator (user principal))
  (default-to false (map-get? authorized-curators user))
)

(define-private (is-verified-artist (user principal))
  (default-to false (map-get? verified-artists user))
)

(define-private (calculate-platform-fee (sale-price uint))
  (/ (* sale-price PLATFORM-FEE-RATE) u10000)
)

(define-private (calculate-royalty (sale-price uint) (royalty-rate uint))
  (/ (* sale-price royalty-rate) u10000)
)

(define-private (update-user-stats (user principal) (artwork-count-delta uint) (sales-delta uint))
  (let ((current-profile (default-to 
    {display-name: "", bio: "", is-artist: false, is-curator: false, 
     is-collector: true, artworks-created: u0, artworks-owned: u0, 
     total-sales: u0, joined-block: u0}
    (map-get? user-profiles user)
  )))
    (map-set user-profiles user (merge current-profile {
      artworks-owned: (+ (get artworks-owned current-profile) artwork-count-delta),
      total-sales: (+ (get total-sales current-profile) sales-delta)
    }))
  )
)

;; ===================================
;; PUBLIC FUNCTIONS - USER MANAGEMENT
;; ===================================

(define-public (register-user (display-name (string-ascii 50)) (bio (string-ascii 200)) (is-artist bool))
  (let ((existing-profile (map-get? user-profiles tx-sender)))
    (asserts! (is-none existing-profile) ERR-ALREADY-EXISTS)
    (map-set user-profiles tx-sender {
      display-name: display-name,
      bio: bio,
      is-artist: is-artist,
      is-curator: false,
      is-collector: true,
      artworks-created: u0,
      artworks-owned: u0,
      total-sales: u0,
      joined-block: burn-block-height
    })
    (ok true)
  )
)

(define-public (update-profile (display-name (string-ascii 50)) (bio (string-ascii 200)))
  (let ((current-profile (unwrap! (map-get? user-profiles tx-sender) ERR-NOT-FOUND)))
    (map-set user-profiles tx-sender (merge current-profile {
      display-name: display-name,
      bio: bio
    }))
    (ok true)
  )
)

;; ===================================
;; PUBLIC FUNCTIONS - ARTWORK MANAGEMENT
;; ===================================

(define-public (submit-artwork 
  (title (string-ascii 100)) 
  (description (string-ascii 500))
  (medium (string-ascii 50))
  (dimensions (string-ascii 50))
  (year-created uint)
  (price uint)
  (royalty-rate uint)
  (image-hash (string-ascii 64))
  (physical-location (string-ascii 100))
)
  (let ((artwork-id (var-get next-artwork-id)))
    (asserts! (> price u0) ERR-INVALID-PRICE)
    (asserts! (<= royalty-rate MAX-ROYALTY-RATE) ERR-INVALID-ROYALTY)
    (asserts! (is-some (map-get? user-profiles tx-sender)) ERR-NOT-FOUND)
    
    (map-set artworks artwork-id {
      artist: tx-sender,
      title: title,
      description: description,
      medium: medium,
      dimensions: dimensions,
      year-created: year-created,
      price: price,
      royalty-rate: royalty-rate,
      is-verified: false,
      is-for-sale: false,
      current-owner: tx-sender,
      creation-block: burn-block-height,
      image-hash: image-hash,
      physical-location: physical-location
    })
    
    ;; Update artist statistics
    (let ((current-profile (unwrap! (map-get? user-profiles tx-sender) ERR-NOT-FOUND)))
      (map-set user-profiles tx-sender (merge current-profile {
        artworks-created: (+ (get artworks-created current-profile) u1),
        artworks-owned: (+ (get artworks-owned current-profile) u1)
      }))
    )
    
    (var-set next-artwork-id (+ artwork-id u1))
    (var-set total-artworks-count (+ (var-get total-artworks-count) u1))
    (ok artwork-id)
  )
)

(define-public (verify-artwork (artwork-id uint))
  (let ((artwork (unwrap! (map-get? artworks artwork-id) ERR-NOT-FOUND)))
    (asserts! (or (is-contract-owner tx-sender) (is-authorized-curator tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-verified artwork)) ERR-ALREADY-VERIFIED)
    
    (map-set artworks artwork-id (merge artwork {is-verified: true}))
    (ok true)
  )
)

(define-public (set-artwork-for-sale (artwork-id uint) (new-price uint))
  (let ((artwork (unwrap! (map-get? artworks artwork-id) ERR-NOT-FOUND)))
    (asserts! (is-eq (get current-owner artwork) tx-sender) ERR-NOT-OWNER)
    (asserts! (get is-verified artwork) ERR-ARTWORK-NOT-VERIFIED)
    (asserts! (> new-price u0) ERR-INVALID-PRICE)
    
    (map-set artworks artwork-id (merge artwork {
      price: new-price,
      is-for-sale: true
    }))
    
    (map-set active-listings artwork-id {
      seller: tx-sender,
      price: new-price,
      listed-block: burn-block-height,
      expires-block: (+ burn-block-height u1440) ;; Expires in ~10 days
    })
    
    (ok true)
  )
)

(define-public (remove-artwork-from-sale (artwork-id uint))
  (let ((artwork (unwrap! (map-get? artworks artwork-id) ERR-NOT-FOUND)))
    (asserts! (is-eq (get current-owner artwork) tx-sender) ERR-NOT-OWNER)
    
    (map-set artworks artwork-id (merge artwork {is-for-sale: false}))
    (map-delete active-listings artwork-id)
    (ok true)
  )
)

;; ===================================
;; PUBLIC FUNCTIONS - TRADING SYSTEM
;; ===================================

(define-public (buy-artwork (artwork-id uint))
  (let (
    (artwork (unwrap! (map-get? artworks artwork-id) ERR-NOT-FOUND))
    (listing (unwrap! (map-get? active-listings artwork-id) ERR-NOT-FOR-SALE))
    (sale-price (get price artwork))
    (platform-fee (calculate-platform-fee sale-price))
    (royalty-amount (calculate-royalty sale-price (get royalty-rate artwork)))
    (seller-amount (- (- sale-price platform-fee) royalty-amount))
  )
    (asserts! (get is-for-sale artwork) ERR-NOT-FOR-SALE)
    (asserts! (not (is-eq (get current-owner artwork) tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (>= (stx-get-balance tx-sender) sale-price) ERR-INSUFFICIENT-FUNDS)
    
    ;; Transfer STX payments
    (try! (stx-transfer? seller-amount tx-sender (get current-owner artwork)))
    (try! (stx-transfer? platform-fee tx-sender (var-get platform-treasury)))
    (try! (stx-transfer? royalty-amount tx-sender (get artist artwork)))
    
    ;; Update artwork ownership
    (map-set artworks artwork-id (merge artwork {
      current-owner: tx-sender,
      is-for-sale: false
    }))
    
    ;; Remove from active listings
    (map-delete active-listings artwork-id)
    
    ;; Update user statistics
    (update-user-stats (get current-owner artwork) u0 sale-price)
    (update-user-stats tx-sender u1 u0)
    
    ;; Record ownership history
    (let ((history-count (default-to u0 (get artwork-count 
      (map-get? exhibitions artwork-id)))))
      (map-set ownership-history {artwork-id: artwork-id, sequence: history-count} {
        previous-owner: (get current-owner artwork),
        new-owner: tx-sender,
        sale-price: sale-price,
        transaction-block: burn-block-height,
        transaction-hash: "pending" ;; Would be updated by oracle in production
      })
    )
    
    ;; Update global statistics
    (var-set total-sales-volume (+ (var-get total-sales-volume) sale-price))
    
    (ok true)
  )
)

;; ===================================
;; PUBLIC FUNCTIONS - EXHIBITION MANAGEMENT
;; ===================================

(define-public (create-exhibition 
  (title (string-ascii 100))
  (description (string-ascii 300))
  (duration-blocks uint)
)
  (let ((exhibition-id (var-get next-exhibition-id)))
    (asserts! (or (is-contract-owner tx-sender) (is-authorized-curator tx-sender)) ERR-NOT-AUTHORIZED)
    
    (map-set exhibitions exhibition-id {
      title: title,
      description: description,
      curator: tx-sender,
      start-block: burn-block-height,
      end-block: (+ burn-block-height duration-blocks),
      artwork-count: u0,
      is-active: true,
      featured: false
    })
    
    (var-set next-exhibition-id (+ exhibition-id u1))
    (ok exhibition-id)
  )
)

(define-public (add-artwork-to-exhibition (exhibition-id uint) (artwork-id uint))
  (let (
    (exhibition (unwrap! (map-get? exhibitions exhibition-id) ERR-NOT-FOUND))
    (artwork (unwrap! (map-get? artworks artwork-id) ERR-NOT-FOUND))
  )
    (asserts! (is-eq (get curator exhibition) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active exhibition) ERR-NOT-FOUND)
    (asserts! (get is-verified artwork) ERR-ARTWORK-NOT-VERIFIED)
    (asserts! (< (get artwork-count exhibition) MAX-EXHIBITION-SIZE) ERR-EXHIBITION-FULL)
    (asserts! (is-none (map-get? exhibition-artworks {exhibition-id: exhibition-id, artwork-id: artwork-id})) ERR-ALREADY-EXISTS)
    
    (map-set exhibition-artworks {exhibition-id: exhibition-id, artwork-id: artwork-id} true)
    (map-set exhibitions exhibition-id (merge exhibition {
      artwork-count: (+ (get artwork-count exhibition) u1)
    }))
    
    (ok true)
  )
)

(define-public (feature-exhibition (exhibition-id uint))
  (let ((exhibition (unwrap! (map-get? exhibitions exhibition-id) ERR-NOT-FOUND)))
    (asserts! (is-contract-owner tx-sender) ERR-NOT-AUTHORIZED)
    (map-set exhibitions exhibition-id (merge exhibition {featured: true}))
    (ok true)
  )
)

;; ===================================
;; PUBLIC FUNCTIONS - ADMINISTRATIVE
;; ===================================

(define-public (authorize-curator (curator principal))
  (begin
    (asserts! (is-contract-owner tx-sender) ERR-NOT-AUTHORIZED)
    (map-set authorized-curators curator true)
    
    ;; Update user profile if exists
    (let ((profile (map-get? user-profiles curator)))
      (if (is-some profile)
        (map-set user-profiles curator (merge (unwrap-panic profile) {is-curator: true}))
        true
      )
    )
    (ok true)
  )
)

(define-public (verify-artist (artist principal))
  (begin
    (asserts! (or (is-contract-owner tx-sender) (is-authorized-curator tx-sender)) ERR-NOT-AUTHORIZED)
    (map-set verified-artists artist true)
    (ok true)
  )
)

(define-public (update-platform-treasury (new-treasury principal))
  (begin
    (asserts! (is-contract-owner tx-sender) ERR-NOT-AUTHORIZED)
    (var-set platform-treasury new-treasury)
    (ok true)
  )
)

;; ===================================
;; READ-ONLY FUNCTIONS
;; ===================================

(define-read-only (get-artwork (artwork-id uint))
  (map-get? artworks artwork-id)
)

(define-read-only (get-user-profile (user principal))
  (map-get? user-profiles user)
)

(define-read-only (get-exhibition (exhibition-id uint))
  (map-get? exhibitions exhibition-id)
)

(define-read-only (is-artwork-in-exhibition (exhibition-id uint) (artwork-id uint))
  (is-some (map-get? exhibition-artworks {exhibition-id: exhibition-id, artwork-id: artwork-id}))
)

(define-read-only (get-artwork-listing (artwork-id uint))
  (map-get? active-listings artwork-id)
)

(define-read-only (get-platform-stats)
  {
    total-artworks: (var-get total-artworks-count),
    total-sales-volume: (var-get total-sales-volume),
    next-artwork-id: (var-get next-artwork-id),
    next-exhibition-id: (var-get next-exhibition-id),
    platform-treasury: (var-get platform-treasury)
  }
)

(define-read-only (get-ownership-history (artwork-id uint) (sequence uint))
  (map-get? ownership-history {artwork-id: artwork-id, sequence: sequence})
)

(define-read-only (is-curator (user principal))
  (default-to false (map-get? authorized-curators user))
)

(define-read-only (is-artist-verified (artist principal))
  (default-to false (map-get? verified-artists artist))
)

;; title: art-gallery
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

