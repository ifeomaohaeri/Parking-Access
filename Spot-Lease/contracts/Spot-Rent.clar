;; Blockchain Parking Space Marketplace Smart Contract
;; A decentralized platform enabling peer-to-peer parking space sharing with automated
;; payments, real-time availability tracking, reservation management, and comprehensive
;; analytics for both space owners and users.

;; Administrative principal for system-level operations
(define-constant admin-principal tx-sender)

;; Transaction validation error codes
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-SPOT-NOT-FOUND (err u101))
(define-constant ERR-SPOT-OCCUPIED (err u102))
(define-constant ERR-SPOT-AVAILABLE (err u103))
(define-constant ERR-INVALID-AMOUNT (err u104))
(define-constant ERR-RESERVATION-EXISTS (err u105))
(define-constant ERR-RESERVATION-NOT-FOUND (err u106))
(define-constant ERR-RESERVATION-EXPIRED (err u107))
(define-constant ERR-INSUFFICIENT-BALANCE (err u108))
(define-constant ERR-INVALID-TIMESTAMP (err u109))
(define-constant ERR-SPOT-DISABLED (err u110))
(define-constant ERR-ALREADY-CHECKED-OUT (err u111))
(define-constant ERR-INVALID-CATEGORY (err u112))
(define-constant ERR-INVALID-PARAMETERS (err u113))

;; Parking space type classifications
(define-constant type-standard u1)
(define-constant type-accessible u2)
(define-constant type-ev-charging u3)
(define-constant type-premium u4)

;; Platform state management variables
(define-data-var spot-id-counter uint u1)
(define-data-var reservation-id-counter uint u1)
(define-data-var session-id-counter uint u1)
(define-data-var platform-revenue-total uint u0)
(define-data-var base-rate-per-hour uint u1000000)
(define-data-var penalty-rate-per-hour uint u500000)
(define-data-var max-reservation-hours uint u86400)

;; Registry of all parking spaces with ownership and status information
(define-map spaces
  { space-id: uint }
  {
    owner: principal,
    location: (string-ascii 100),
    space-type: uint,
    rate-per-hour: uint,
    is-occupied: bool,
    is-active: bool,
    occupant: (optional principal),
    check-in-time: (optional uint),
    reservation-id: (optional uint)
  }
)

;; Registry of all reservations with timing and payment details
(define-map reservations
  { booking-id: uint }
  {
    customer: principal,
    space-id: uint,
    start-time: uint,
    end-time: uint,
    amount-paid: uint,
    is-active: bool,
    is-used: bool
  }
)

;; User wallet balances for platform transactions
(define-map wallets
  { account: principal }
  { balance: uint }
)

;; Historical record of completed parking sessions
(define-map sessions
  { session-id: uint }
  {
    user: principal,
    space-id: uint,
    start-time: uint,
    end-time: (optional uint),
    total-cost: uint,
    is-complete: bool
  }
)

;; User behavior and reputation tracking
(define-map user-stats
  { user: principal }
  {
    total-sessions: uint,
    total-spent: uint,
    total-penalties: uint,
    reputation: uint
  }
)

;; Performance metrics for each parking space
(define-map space-stats
  { space-id: uint }
  {
    sessions-count: uint,
    revenue-earned: uint,
    avg-duration: uint,
    last-maintenance: uint
  }
)

;; Retrieve detailed information about a specific parking space
(define-read-only (get-space-info (space-id uint))
  (map-get? spaces { space-id: space-id })
)

;; Retrieve reservation details by booking identifier
(define-read-only (get-reservation-info (booking-id uint))
  (map-get? reservations { booking-id: booking-id })
)

;; Get current wallet balance for a user with zero fallback
(define-read-only (get-wallet-balance (account principal))
  (default-to u0 (get balance (map-get? wallets { account: account })))
)

;; Get blockchain height as timestamp approximation
(define-read-only (get-block-time)
  block-height
)

;; Calculate total parking cost based on duration and space rate
(define-read-only (compute-cost (space-id uint) (duration uint))
  (match (map-get? spaces { space-id: space-id })
    space-data (let
      (
        (hourly-rate (get rate-per-hour space-data))
        (hours (/ (+ duration u3599) u3600))
      )
      (ok (* hours hourly-rate))
    )
    ERR-SPOT-NOT-FOUND
  )
)

;; Check if a parking space is available for the requested timeframe
(define-read-only (is-space-available (space-id uint) (start-time uint) (end-time uint))
  (match (map-get? spaces { space-id: space-id })
    space-data (and
      (get is-active space-data)
      (not (get is-occupied space-data))
      (is-none (get reservation-id space-data))
    )
    false
  )
)

;; Retrieve comprehensive user activity statistics
(define-read-only (get-user-statistics (account principal))
  (map-get? user-stats { user: account })
)

;; Get performance analytics for a parking space
(define-read-only (get-space-analytics (space-id uint))
  (map-get? space-stats { space-id: space-id })
)

;; Get total revenue collected by the platform
(define-read-only (get-platform-revenue)
  (var-get platform-revenue-total)
)

;; Get current base hourly rate across the platform
(define-read-only (get-base-rate)
  (var-get base-rate-per-hour)
)

;; Get current penalty rate for overstays
(define-read-only (get-penalty-rate)
  (var-get penalty-rate-per-hour)
)

;; Get maximum allowed reservation duration
(define-read-only (get-max-reservation-time)
  (var-get max-reservation-hours)
)

;; Validate that space identifier is within acceptable bounds
(define-private (is-valid-space-id (space-id uint))
  (and (> space-id u0) (<= space-id u1000000))
)

;; Validate that reservation identifier is within acceptable bounds
(define-private (is-valid-reservation-id (booking-id uint))
  (and (> booking-id u0) (<= booking-id u1000000))
)

;; Validate that location string meets length requirements
(define-private (is-valid-location (location (string-ascii 100)))
  (and (> (len location) u0) (<= (len location) u100))
)

;; Validate that space type matches defined categories
(define-private (is-valid-space-type (space-type uint))
  (or (is-eq space-type type-standard)
      (is-eq space-type type-accessible)
      (is-eq space-type type-ev-charging)
      (is-eq space-type type-premium))
)

;; Update user statistics after completing a parking session
(define-private (update-user-metrics (account principal) (cost uint) (penalty uint))
  (let
    (
      (current-stats (default-to 
        { total-sessions: u0, total-spent: u0, total-penalties: u0, reputation: u100 }
        (map-get? user-stats { user: account })
      ))
      (new-session-count (+ (get total-sessions current-stats) u1))
      (new-total-spent (+ (get total-spent current-stats) cost))
      (new-penalties (+ (get total-penalties current-stats) penalty))
      (reputation-factor (if (> penalty u0) u95 u105))
      (new-reputation (/ (* (get reputation current-stats) reputation-factor) u100))
      (capped-reputation (if (> new-reputation u200) u200 new-reputation))
    )
    (map-set user-stats { user: account }
      {
        total-sessions: new-session-count,
        total-spent: new-total-spent,
        total-penalties: new-penalties,
        reputation: capped-reputation
      }
    )
  )
)

;; Update space performance metrics after session completion
(define-private (update-space-metrics (space-id uint) (revenue uint) (duration uint))
  (let
    (
      (current-stats (default-to 
        { sessions-count: u0, revenue-earned: u0, avg-duration: u0, last-maintenance: u0 }
        (map-get? space-stats { space-id: space-id })
      ))
      (new-sessions (+ (get sessions-count current-stats) u1))
      (new-revenue (+ (get revenue-earned current-stats) revenue))
      (new-avg (/ (+ (* (get avg-duration current-stats) (get sessions-count current-stats)) duration) new-sessions))
    )
    (map-set space-stats { space-id: space-id }
      {
        sessions-count: new-sessions,
        revenue-earned: new-revenue,
        avg-duration: new-avg,
        last-maintenance: (get last-maintenance current-stats)
      }
    )
  )
)

;; Register a new parking space in the marketplace
(define-public (register-space (location (string-ascii 100)) (space-type uint) (hourly-rate uint))
  (let
    (
      (new-space-id (var-get spot-id-counter))
    )
    (asserts! (is-valid-location location) ERR-INVALID-PARAMETERS)
    (asserts! (is-valid-space-type space-type) ERR-INVALID-CATEGORY)
    (asserts! (> hourly-rate u0) ERR-INVALID-AMOUNT)
    
    (map-set spaces { space-id: new-space-id }
      {
        owner: tx-sender,
        location: location,
        space-type: space-type,
        rate-per-hour: hourly-rate,
        is-occupied: false,
        is-active: true,
        occupant: none,
        check-in-time: none,
        reservation-id: none
      }
    )
    
    (var-set spot-id-counter (+ new-space-id u1))
    (ok new-space-id)
  )
)

;; Update pricing and availability settings for owned parking space
(define-public (update-space-settings (space-id uint) (new-rate uint) (is-enabled bool))
  (begin
    (asserts! (is-valid-space-id space-id) ERR-INVALID-PARAMETERS)
    (asserts! (> new-rate u0) ERR-INVALID-AMOUNT)
    
    (match (map-get? spaces { space-id: space-id })
      space-data (begin
        (asserts! (is-eq tx-sender (get owner space-data)) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set spaces { space-id: space-id }
          (merge space-data { 
            rate-per-hour: new-rate,
            is-active: is-enabled
          })
        )
        (ok true)
      )
      ERR-SPOT-NOT-FOUND
    )
  )
)

;; Add funds to user wallet for parking payments
(define-public (deposit-funds (amount uint))
  (let
    (
      (current-balance (get-wallet-balance tx-sender))
    )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set wallets { account: tx-sender }
      { balance: (+ current-balance amount) }
    )
    
    (var-set platform-revenue-total (+ (var-get platform-revenue-total) amount))
    
    (ok true)
  )
)

;; Withdraw available funds from user wallet
(define-public (withdraw-funds (amount uint))
  (let
    (
      (current-balance (get-wallet-balance tx-sender))
    )
    (asserts! (<= amount current-balance) ERR-INSUFFICIENT-BALANCE)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    (map-set wallets { account: tx-sender }
      { balance: (- current-balance amount) }
    )
    
    (var-set platform-revenue-total (- (var-get platform-revenue-total) amount))
    
    (as-contract (stx-transfer? amount tx-sender tx-sender))
  )
)

;; Create advance booking for a parking space
(define-public (book-space (space-id uint) (start-time uint) (duration uint))
  (let
    (
      (booking-id (var-get reservation-id-counter))
      (end-time (+ start-time duration))
      (cost-result (compute-cost space-id duration))
    )
    (asserts! (is-valid-space-id space-id) ERR-INVALID-PARAMETERS)
    (asserts! (<= duration (var-get max-reservation-hours)) ERR-INVALID-TIMESTAMP)
    (asserts! (>= start-time (get-block-time)) ERR-INVALID-TIMESTAMP)
    (asserts! (is-space-available space-id start-time end-time) ERR-SPOT-OCCUPIED)
    
    (match cost-result
      cost (begin
        (asserts! (>= (get-wallet-balance tx-sender) cost) ERR-INSUFFICIENT-BALANCE)
        
        (map-set wallets { account: tx-sender }
          { balance: (- (get-wallet-balance tx-sender) cost) }
        )
        
        (map-set reservations { booking-id: booking-id }
          {
            customer: tx-sender,
            space-id: space-id,
            start-time: start-time,
            end-time: end-time,
            amount-paid: cost,
            is-active: true,
            is-used: false
          }
        )
        
        (match (map-get? spaces { space-id: space-id })
          space-data (map-set spaces { space-id: space-id }
            (merge space-data { reservation-id: (some booking-id) })
          )
          false
        )
        
        (var-set reservation-id-counter (+ booking-id u1))
        (ok booking-id)
      )
      error-code (err error-code)
    )
  )
)

;; Cancel reservation with partial refund if eligible
(define-public (cancel-booking (booking-id uint))
  (begin
    (asserts! (is-valid-reservation-id booking-id) ERR-INVALID-PARAMETERS)
    
    (match (map-get? reservations { booking-id: booking-id })
      booking-data (begin
        (asserts! (is-eq tx-sender (get customer booking-data)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (get is-active booking-data) ERR-RESERVATION-NOT-FOUND)
        (asserts! (not (get is-used booking-data)) ERR-RESERVATION-NOT-FOUND)
        
        (let
          (
            (current-time (get-block-time))
            (start-time (get start-time booking-data))
            (paid-amount (get amount-paid booking-data))
            (refund (if (> start-time current-time)
                      (/ (* paid-amount u80) u100)
                      u0))
          )
          
          (if (> refund u0)
            (map-set wallets { account: tx-sender }
              { balance: (+ (get-wallet-balance tx-sender) refund) }
            )
            true
          )
          
          (map-set reservations { booking-id: booking-id }
            (merge booking-data { is-active: false })
          )
          
          (match (map-get? spaces { space-id: (get space-id booking-data) })
            space-data (map-set spaces { space-id: (get space-id booking-data) }
              (merge space-data { reservation-id: none })
            )
            false
          )
          
          (ok refund)
        )
      )
      ERR-RESERVATION-NOT-FOUND
    )
  )
)

;; Start parking session by checking into reserved or available space
(define-public (check-in (space-id uint))
  (begin
    (asserts! (is-valid-space-id space-id) ERR-INVALID-PARAMETERS)
    
    (match (map-get? spaces { space-id: space-id })
      space-data (begin
        (asserts! (get is-active space-data) ERR-SPOT-DISABLED)
        (asserts! (not (get is-occupied space-data)) ERR-SPOT-OCCUPIED)
        
        (let
          (
            (current-time (get-block-time))
            (session-id (var-get session-id-counter))
            (has-reservation (is-some (get reservation-id space-data)))
          )
          
          (if has-reservation
            (match (get reservation-id space-data)
              booking-id (match (map-get? reservations { booking-id: booking-id })
                booking-data (begin
                  (asserts! (is-eq tx-sender (get customer booking-data)) ERR-UNAUTHORIZED-ACCESS)
                  (asserts! (get is-active booking-data) ERR-RESERVATION-EXPIRED)
                  (asserts! (<= (get start-time booking-data) current-time) ERR-INVALID-TIMESTAMP)
                  (asserts! (>= (get end-time booking-data) current-time) ERR-RESERVATION-EXPIRED)
                  
                  (map-set reservations { booking-id: booking-id }
                    (merge booking-data { is-used: true })
                  )
                  true
                )
                false
              )
              true
            )
            true
          )
          
          (map-set sessions { session-id: session-id }
            {
              user: tx-sender,
              space-id: space-id,
              start-time: current-time,
              end-time: none,
              total-cost: u0,
              is-complete: false
            }
          )
          
          (map-set spaces { space-id: space-id }
            (merge space-data {
              is-occupied: true,
              occupant: (some tx-sender),
              check-in-time: (some current-time)
            })
          )
          
          (var-set session-id-counter (+ session-id u1))
          (ok session-id)
        )
      )
      ERR-SPOT-NOT-FOUND
    )
  )
)

;; End parking session and process payment
(define-public (check-out (space-id uint))
  (begin
    (asserts! (is-valid-space-id space-id) ERR-INVALID-PARAMETERS)
    
    (match (map-get? spaces { space-id: space-id })
      space-data (begin
        (asserts! (get is-occupied space-data) ERR-SPOT-AVAILABLE)
        (asserts! (is-eq (some tx-sender) (get occupant space-data)) ERR-UNAUTHORIZED-ACCESS)
        
        (let
          (
            (current-time (get-block-time))
            (start-time (unwrap! (get check-in-time space-data) ERR-INVALID-TIMESTAMP))
            (duration (- current-time start-time))
            (cost-result (compute-cost space-id duration))
            (space-owner (get owner space-data))
          )
          
          (match cost-result
            parking-cost (begin
              (let
                (
                  (user-balance (get-wallet-balance tx-sender))
                  (penalty (if (> parking-cost user-balance) 
                            (* (var-get penalty-rate-per-hour) (/ (- parking-cost user-balance) (get rate-per-hour space-data)))
                            u0))
                  (total-charge (+ parking-cost penalty))
                  (owner-share (/ (* parking-cost u90) u100))
                  (platform-fee (- parking-cost owner-share))
                )
                
                (if (>= user-balance total-charge)
                  (begin
                    (map-set wallets { account: tx-sender }
                      { balance: (- user-balance total-charge) }
                    )
                    
                    (map-set wallets { account: space-owner }
                      { balance: (+ (get-wallet-balance space-owner) owner-share) }
                    )
                  )
                  (begin
                    (map-set wallets { account: tx-sender }
                      { balance: u0 }
                    )
                    
                    (let ((partial-payment (/ (* user-balance u90) u100)))
                      (map-set wallets { account: space-owner }
                        { balance: (+ (get-wallet-balance space-owner) partial-payment) }
                      )
                    )
                  )
                )
                
                (map-set spaces { space-id: space-id }
                  (merge space-data {
                    is-occupied: false,
                    occupant: none,
                    check-in-time: none,
                    reservation-id: none
                  })
                )
                
                (update-user-metrics tx-sender total-charge penalty)
                (update-space-metrics space-id parking-cost duration)
                
                (ok { total-cost: total-charge, session-duration: duration, penalty-applied: penalty })
              )
            )
            error-code (err error-code)
          )
        )
      )
      ERR-SPOT-NOT-FOUND
    )
  )
)

;; Emergency release of occupied space (admin only)
(define-public (force-release (space-id uint))
  (begin
    (asserts! (is-eq tx-sender admin-principal) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-space-id space-id) ERR-INVALID-PARAMETERS)
    
    (match (map-get? spaces { space-id: space-id })
      space-data (begin
        (map-set spaces { space-id: space-id }
          (merge space-data {
            is-occupied: false,
            occupant: none,
            check-in-time: none,
            reservation-id: none
          })
        )
        (ok true)
      )
      ERR-SPOT-NOT-FOUND
    )
  )
)

;; Update platform-wide pricing parameters (admin only)
(define-public (set-pricing (new-base-rate uint) (new-penalty-rate uint))
  (begin
    (asserts! (is-eq tx-sender admin-principal) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (> new-base-rate u0) ERR-INVALID-AMOUNT)
    (asserts! (> new-penalty-rate u0) ERR-INVALID-AMOUNT)
    
    (var-set base-rate-per-hour new-base-rate)
    (var-set penalty-rate-per-hour new-penalty-rate)
    (ok true)
  )
)

;; Configure maximum reservation duration (admin only)
(define-public (set-max-reservation (max-hours uint))
  (begin
    (asserts! (is-eq tx-sender admin-principal) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (> max-hours u0) ERR-INVALID-TIMESTAMP)
    
    (var-set max-reservation-hours max-hours)
    (ok true)
  )
)