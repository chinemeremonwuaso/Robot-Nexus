;; Decentralized Robotics Service Marketplace Smart Contract
;; A peer-to-peer platform connecting robotics service providers with customers through 
;; blockchain-powered escrow, reputation systems, and automated settlement mechanisms.
;; Features transparent pricing, bidirectional ratings, and complete transaction lifecycle management.

;; Error constants for transaction validation and access control
(define-constant ERR-INVALID-PARAMETERS (err u4000))
(define-constant ERR-UNAUTHORIZED-ACCESS (err u4001))
(define-constant ERR-PROVIDER-ALREADY-EXISTS (err u4002))
(define-constant ERR-INSUFFICIENT-FUNDS (err u4003))
(define-constant ERR-RESOURCE-NOT-FOUND (err u4004))
(define-constant ERR-SERVICE-UNAVAILABLE (err u4005))
(define-constant ERR-BOOKING-NOT-ACTIVE (err u4006))
(define-constant ERR-INVALID-STATE-TRANSITION (err u4007))
(define-constant ERR-OPERATION-ALREADY-COMPLETED (err u4008))
(define-constant ERR-RATING-OUT-OF-BOUNDS (err u4009))

;; Platform administrator and fee configuration
(define-constant contract-owner tx-sender)
(define-constant platform-fee-percentage u250) ;; 2.5% represented as basis points (250/10000)

;; Service category type identifiers
(define-constant category-household-services u100)
(define-constant category-delivery-logistics u200)
(define-constant category-security-patrol u300)
(define-constant category-facility-maintenance u400)
(define-constant category-entertainment-events u500)

;; Booking lifecycle status codes
(define-constant status-awaiting-confirmation u10)
(define-constant status-confirmed-by-provider u20)
(define-constant status-service-in-progress u30)
(define-constant status-service-completed u40)
(define-constant status-booking-cancelled u50)
(define-constant status-under-dispute u60)

;; Global counters for generating unique identifiers
(define-data-var next-service-id uint u1000)
(define-data-var next-booking-id uint u2000)
(define-data-var total-platform-earnings uint u0)

;; Registry of service providers with business profiles and performance metrics
(define-map service-provider-profiles
  principal
  {
    business-name: (string-ascii 50),
    business-bio: (string-ascii 200),
    is-active: bool,
    total-earnings: uint,
    services-offered-count: uint,
    reputation-score-sum: uint,
    reviews-received-count: uint,
    registration-timestamp: uint
  }
)

;; Catalog of available services with pricing and performance data
(define-map available-services
  uint
  {
    provider-address: principal,
    title: (string-ascii 100),
    description: (string-ascii 300),
    category: uint,
    hourly-rate: uint,
    is-available: bool,
    created-at-block: uint,
    completed-jobs-count: uint,
    rating-points-total: uint,
    rating-count: uint
  }
)

;; Transaction records tracking booking details and payment information
(define-map booking-transactions
  uint
  {
    service-id: uint,
    customer-address: principal,
    provider-address: principal,
    start-block-height: uint,
    duration-hours: uint,
    payment-total: uint,
    platform-fee: uint,
    status: uint,
    created-at-block: uint,
    completed-at-block: (optional uint),
    customer-rating: (optional uint),
    provider-rating: (optional uint)
  }
)

;; Escrow holdings for securing customer payments until service completion
(define-map payment-escrow
  uint
  uint
)

;; Counter tracking number of services published per provider
(define-map provider-service-counts
  principal
  uint
)

;; Validates if transaction sender is the contract administrator
(define-private (is-contract-admin)
  (is-eq tx-sender contract-owner)
)

;; Calculates platform commission based on total transaction amount
(define-private (calculate-platform-fee (total-amount uint))
  (/ (* total-amount platform-fee-percentage) u10000)
)

;; Increments and returns the next available service identifier
(define-private (get-next-service-id)
  (let ((current-id (var-get next-service-id)))
    (var-set next-service-id (+ current-id u1))
    current-id
  )
)

;; Increments and returns the next available booking identifier
(define-private (get-next-booking-id)
  (let ((current-id (var-get next-booking-id)))
    (var-set next-booking-id (+ current-id u1))
    current-id
  )
)

;; Verifies if provided category matches one of the supported service types
(define-private (is-valid-category (category uint))
  (or (is-eq category category-household-services)
      (is-eq category category-delivery-logistics)
      (is-eq category category-security-patrol)
      (is-eq category category-facility-maintenance)
      (is-eq category category-entertainment-events))
)

;; Ensures rating value falls within the acceptable 1-5 star range
(define-private (is-valid-rating (rating uint))
  (and (>= rating u1) (<= rating u5))
)

;; Checks if text input has actual content
(define-private (has-content (text (string-ascii 300)))
  (> (len text) u0)
)

;; Registers a new service provider with business information
;; Creates provider profile with initial metrics set to zero
;; Prevents duplicate registrations from the same wallet address
(define-public (register-provider 
  (name (string-ascii 50)) 
  (bio (string-ascii 200)))
  (let ((sender-address tx-sender))
    (asserts! (is-none (map-get? service-provider-profiles sender-address)) 
              ERR-PROVIDER-ALREADY-EXISTS)
    (asserts! (has-content name) ERR-INVALID-PARAMETERS)
    (asserts! (has-content bio) ERR-INVALID-PARAMETERS)
    
    (ok (map-set service-provider-profiles sender-address {
      business-name: name,
      business-bio: bio,
      is-active: true,
      total-earnings: u0,
      services-offered-count: u0,
      reputation-score-sum: u0,
      reviews-received-count: u0,
      registration-timestamp: block-height
    }))
  )
)

;; Updates provider's business information and availability status
;; Only the provider themselves can modify their own profile
(define-public (update-provider-info 
  (name (string-ascii 50)) 
  (bio (string-ascii 200)) 
  (active bool))
  (let ((current-profile (unwrap! (map-get? service-provider-profiles tx-sender) 
                                ERR-RESOURCE-NOT-FOUND)))
    (asserts! (has-content name) ERR-INVALID-PARAMETERS)
    (asserts! (has-content bio) ERR-INVALID-PARAMETERS)
    
    (ok (map-set service-provider-profiles tx-sender 
                 (merge current-profile {
                   business-name: name,
                   business-bio: bio,
                   is-active: active
                 })))
  )
)

;; Creates a new service listing in the marketplace
;; Validates provider is registered and active before allowing publication
;; Updates provider's total service count automatically
(define-public (create-service 
  (service-name (string-ascii 100)) 
  (service-info (string-ascii 300)) 
  (service-category uint) 
  (price-per-hour uint))
  (let (
    (new-id (get-next-service-id))
    (sender-address tx-sender)
    (provider-info (unwrap! (map-get? service-provider-profiles sender-address) 
                            ERR-RESOURCE-NOT-FOUND))
    (current-count (default-to u0 (map-get? provider-service-counts sender-address)))
  )
    (asserts! (get is-active provider-info) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (has-content service-name) ERR-INVALID-PARAMETERS)
    (asserts! (has-content service-info) ERR-INVALID-PARAMETERS)
    (asserts! (> price-per-hour u0) ERR-INVALID-PARAMETERS)
    (asserts! (is-valid-category service-category) ERR-INVALID-PARAMETERS)
    
    (map-set available-services new-id {
      provider-address: sender-address,
      title: service-name,
      description: service-info,
      category: service-category,
      hourly-rate: price-per-hour,
      is-available: true,
      created-at-block: block-height,
      completed-jobs-count: u0,
      rating-points-total: u0,
      rating-count: u0
    })
    
    (map-set provider-service-counts sender-address (+ current-count u1))
    
    (map-set service-provider-profiles sender-address 
             (merge provider-info {
               services-offered-count: (+ (get services-offered-count provider-info) u1)
             }))
    
    (ok new-id)
  )
)

;; Updates an existing service listing's details
;; Only the service owner can modify their listings
(define-public (update-service 
  (service-id uint) 
  (service-name (string-ascii 100)) 
  (service-info (string-ascii 300)) 
  (price-per-hour uint) 
  (available bool))
  (let ((current-service (unwrap! (map-get? available-services service-id) 
                               ERR-RESOURCE-NOT-FOUND)))
    (asserts! (is-eq (get provider-address current-service) tx-sender) 
              ERR-UNAUTHORIZED-ACCESS)
    (asserts! (has-content service-name) ERR-INVALID-PARAMETERS)
    (asserts! (has-content service-info) ERR-INVALID-PARAMETERS)
    (asserts! (> price-per-hour u0) ERR-INVALID-PARAMETERS)
    
    (ok (map-set available-services service-id 
                 (merge current-service {
                   title: service-name,
                   description: service-info,
                   hourly-rate: price-per-hour,
                   is-available: available
                 })))
  )
)

;; Creates a new booking and locks payment in escrow
;; Transfers full payment amount from customer to contract
;; Validates service is available and prevents providers from booking themselves
(define-public (book-service 
  (service-id uint) 
  (start-block uint) 
  (hours uint))
  (let (
    (service-data (unwrap! (map-get? available-services service-id) 
                           ERR-RESOURCE-NOT-FOUND))
    (new-booking-id (get-next-booking-id))
    (customer tx-sender)
    (provider (get provider-address service-data))
    (total-cost (* (get hourly-rate service-data) hours))
    (fee-amount (calculate-platform-fee total-cost))
  )
    (asserts! (get is-available service-data) ERR-SERVICE-UNAVAILABLE)
    (asserts! (not (is-eq customer provider)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (> hours u0) ERR-INVALID-PARAMETERS)
    (asserts! (> start-block block-height) ERR-INVALID-PARAMETERS)
    
    (try! (stx-transfer? total-cost customer (as-contract tx-sender)))
    
    (map-set booking-transactions new-booking-id {
      service-id: service-id,
      customer-address: customer,
      provider-address: provider,
      start-block-height: start-block,
      duration-hours: hours,
      payment-total: total-cost,
      platform-fee: fee-amount,
      status: status-awaiting-confirmation,
      created-at-block: block-height,
      completed-at-block: none,
      customer-rating: none,
      provider-rating: none
    })
    
    (map-set payment-escrow new-booking-id total-cost)
    
    (map-set available-services service-id 
             (merge service-data {
               completed-jobs-count: (+ (get completed-jobs-count service-data) u1)
             }))
    
    (ok new-booking-id)
  )
)

;; Provider accepts a pending booking request
;; Changes booking status from awaiting confirmation to confirmed
(define-public (accept-booking (booking-id uint))
  (let ((booking-info (unwrap! (map-get? booking-transactions booking-id) 
                               ERR-RESOURCE-NOT-FOUND)))
    (asserts! (is-eq (get provider-address booking-info) tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get status booking-info) status-awaiting-confirmation) 
              ERR-INVALID-STATE-TRANSITION)
    
    (ok (map-set booking-transactions booking-id 
                 (merge booking-info {
                   status: status-confirmed-by-provider
                 })))
  )
)

;; Provider marks the start of service delivery
;; Requires current block to meet or exceed scheduled start time
(define-public (start-service (booking-id uint))
  (let ((booking-info (unwrap! (map-get? booking-transactions booking-id) 
                               ERR-RESOURCE-NOT-FOUND)))
    (asserts! (is-eq (get provider-address booking-info) tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get status booking-info) status-confirmed-by-provider) 
              ERR-INVALID-STATE-TRANSITION)
    (asserts! (>= block-height (get start-block-height booking-info)) ERR-UNAUTHORIZED-ACCESS)
    
    (ok (map-set booking-transactions booking-id 
                 (merge booking-info {
                   status: status-service-in-progress
                 })))
  )
)

;; Provider finalizes service and triggers payment release
;; Transfers payment to provider minus platform commission
;; Updates provider earnings and clears escrow
(define-public (complete-service (booking-id uint))
  (let (
    (booking-info (unwrap! (map-get? booking-transactions booking-id) 
                           ERR-RESOURCE-NOT-FOUND))
    (escrow-amount (unwrap! (map-get? payment-escrow booking-id) 
                            ERR-RESOURCE-NOT-FOUND))
    (provider (get provider-address booking-info))
    (fee (get platform-fee booking-info))
    (provider-payment (- escrow-amount fee))
    (provider-profile (unwrap! (map-get? service-provider-profiles provider) 
                               ERR-RESOURCE-NOT-FOUND))
  )
    (asserts! (is-eq provider tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get status booking-info) status-service-in-progress) 
              ERR-INVALID-STATE-TRANSITION)
    
    (try! (as-contract (stx-transfer? provider-payment tx-sender provider)))
    
    (var-set total-platform-earnings 
             (+ (var-get total-platform-earnings) fee))
    
    (map-set booking-transactions booking-id 
             (merge booking-info {
               status: status-service-completed,
               completed-at-block: (some block-height)
             }))
    
    (map-delete payment-escrow booking-id)
    
    (map-set service-provider-profiles provider 
             (merge provider-profile {
               total-earnings: (+ (get total-earnings provider-profile) provider-payment)
             }))
    
    (ok true)
  )
)

;; Cancels a booking and refunds customer
;; Only available before service starts
;; Either customer or provider can initiate cancellation
(define-public (cancel-booking (booking-id uint))
  (let (
    (booking-info (unwrap! (map-get? booking-transactions booking-id) 
                           ERR-RESOURCE-NOT-FOUND))
    (caller tx-sender)
    (customer (get customer-address booking-info))
    (provider (get provider-address booking-info))
    (current-status (get status booking-info))
    (refund-amount (unwrap! (map-get? payment-escrow booking-id) 
                            ERR-RESOURCE-NOT-FOUND))
  )
    (asserts! (> booking-id u0) ERR-INVALID-PARAMETERS)
    
    (asserts! (or (is-eq caller customer) 
                  (is-eq caller provider)) ERR-UNAUTHORIZED-ACCESS)
    
    (asserts! (or (is-eq current-status status-awaiting-confirmation) 
                  (is-eq current-status status-confirmed-by-provider)) ERR-INVALID-STATE-TRANSITION)
    
    (try! (as-contract (stx-transfer? refund-amount tx-sender customer)))
    
    (map-set booking-transactions booking-id 
             (merge booking-info {
               status: status-booking-cancelled
             }))
    
    (map-delete payment-escrow booking-id)
    
    (ok true)
  )
)

;; Submits a rating after service completion
;; Supports both customer rating provider and provider rating customer
;; Updates reputation scores for services and providers
(define-public (submit-rating 
  (booking-id uint) 
  (rating uint) 
  (is-customer-rating bool))
  (let (
    (booking-info (unwrap! (map-get? booking-transactions booking-id) 
                           ERR-RESOURCE-NOT-FOUND))
    (service-id (get service-id booking-info))
    (service-info (unwrap! (map-get? available-services service-id) 
                           ERR-RESOURCE-NOT-FOUND))
    (provider (get provider-address booking-info))
    (provider-profile (unwrap! (map-get? service-provider-profiles provider) 
                               ERR-RESOURCE-NOT-FOUND))
  )
    (asserts! (is-eq (get status booking-info) status-service-completed) 
              ERR-INVALID-STATE-TRANSITION)
    (asserts! (is-valid-rating rating) ERR-RATING-OUT-OF-BOUNDS)
    
    (if is-customer-rating
      (begin
        (asserts! (is-eq (get customer-address booking-info) tx-sender) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-none (get customer-rating booking-info)) ERR-OPERATION-ALREADY-COMPLETED)
        
        (map-set booking-transactions booking-id 
                 (merge booking-info {
                   customer-rating: (some rating)
                 }))
        
        (map-set available-services service-id 
                 (merge service-info {
                   rating-points-total: (+ (get rating-points-total service-info) rating),
                   rating-count: (+ (get rating-count service-info) u1)
                 }))
        
        (map-set service-provider-profiles provider 
                 (merge provider-profile {
                   reputation-score-sum: (+ (get reputation-score-sum provider-profile) rating),
                   reviews-received-count: (+ (get reviews-received-count provider-profile) u1)
                 }))
      )
      (begin
        (asserts! (is-eq provider tx-sender) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-none (get provider-rating booking-info)) ERR-OPERATION-ALREADY-COMPLETED)
        
        (map-set booking-transactions booking-id 
                 (merge booking-info {
                   provider-rating: (some rating)
                 }))
      )
    )
    
    (ok true)
  )
)

;; Withdraws accumulated platform fees
;; Only contract owner can withdraw
;; Validates sufficient balance exists
(define-public (withdraw-earnings (amount uint))
  (begin
    (asserts! (is-contract-admin) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (<= amount (var-get total-platform-earnings)) 
              ERR-INSUFFICIENT-FUNDS)
    
    (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
    (var-set total-platform-earnings 
             (- (var-get total-platform-earnings) amount))
    
    (ok true)
  )
)

;; Returns complete provider profile information
(define-read-only (get-provider-profile (provider principal))
  (map-get? service-provider-profiles provider)
)

;; Returns complete service listing details
(define-read-only (get-service-info (service-id uint))
  (map-get? available-services service-id)
)

;; Returns complete booking transaction record
(define-read-only (get-booking-info (booking-id uint))
  (map-get? booking-transactions booking-id)
)

;; Calculates average rating for a provider based on all reviews
(define-read-only (get-provider-average-rating (provider principal))
  (match (map-get? service-provider-profiles provider)
    profile
      (if (> (get reviews-received-count profile) u0)
        (some (/ (get reputation-score-sum profile) 
                 (get reviews-received-count profile)))
        none
      )
    none
  )
)

;; Calculates average rating for a service based on customer reviews
(define-read-only (get-service-average-rating (service-id uint))
  (match (map-get? available-services service-id)
    service
      (if (> (get rating-count service) u0)
        (some (/ (get rating-points-total service) 
                 (get rating-count service)))
        none
      )
    none
  )
)

;; Returns total platform earnings from commissions
(define-read-only (get-platform-balance)
  (var-get total-platform-earnings)
)

;; Returns amount held in escrow for a specific booking
(define-read-only (get-escrow-amount (booking-id uint))
  (map-get? payment-escrow booking-id)
)

;; Returns total number of services created by a provider
(define-read-only (get-provider-service-total (provider principal))
  (default-to u0 (map-get? provider-service-counts provider))
)

;; Checks if an address is registered as a provider
(define-read-only (is-registered-provider (provider principal))
  (is-some (map-get? service-provider-profiles provider))
)

;; Returns platform statistics and configuration details
(define-read-only (get-platform-stats)
  {
    total-earnings: (var-get total-platform-earnings),
    next-service-id: (var-get next-service-id),
    next-booking-id: (var-get next-booking-id),
    fee-percentage: platform-fee-percentage
  }
)