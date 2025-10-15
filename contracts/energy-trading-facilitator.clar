;; Energy Trading Facilitator Smart Contract
;; Facilitates peer-to-peer renewable energy trading with smart grid integration
;; Coordinates dynamic supply and demand matching with automated price discovery

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u500))
(define-constant ERR_OFFER_NOT_FOUND (err u501))
(define-constant ERR_DEMAND_NOT_FOUND (err u502))
(define-constant ERR_INVALID_DATA (err u503))
(define-constant ERR_INSUFFICIENT_ENERGY (err u504))
(define-constant ERR_OFFER_EXPIRED (err u505))
(define-constant ERR_ALREADY_MATCHED (err u506))
(define-constant ERR_PRICE_MISMATCH (err u507))

;; Data Variables
(define-data-var next-offer-id uint u1)
(define-data-var next-demand-id uint u1)
(define-data-var next-trade-id uint u1)
(define-data-var total-energy-traded uint u0) ;; kWh
(define-data-var total-trade-volume uint u0) ;; STX
(define-data-var platform-fee-rate uint u250) ;; 2.5% in basis points

;; Data Maps

;; Energy offers from producers
(define-map energy-offers 
  { offer-id: uint }
  {
    producer-address: principal,
    energy-type: (string-ascii 20), ;; "solar", "wind", "hydro", "biomass"
    energy-amount: uint, ;; kWh
    price-per-kwh: uint, ;; microSTX per kWh
    location-code: (string-ascii 10), ;; Grid location identifier
    availability-start: uint, ;; Block height
    availability-end: uint, ;; Block height
    carbon-credits: uint, ;; Carbon offset credits
    certification: (string-ascii 30), ;; "renewable", "green", "certified-organic"
    status: (string-ascii 15), ;; "available", "matched", "fulfilled", "expired"
    created-block: uint,
    matched-demand-id: (optional uint)
  }
)

;; Energy demand from consumers
(define-map energy-demands 
  { demand-id: uint }
  {
    consumer-address: principal,
    energy-amount: uint, ;; kWh
    max-price-per-kwh: uint, ;; microSTX per kWh
    location-code: (string-ascii 10), ;; Grid location identifier
    required-start: uint, ;; Block height
    required-end: uint, ;; Block height
    preferred-energy-types: (list 4 (string-ascii 20)),
    min-carbon-credits: uint,
    status: (string-ascii 15), ;; "open", "matched", "fulfilled", "expired"
    created-block: uint,
    matched-offer-id: (optional uint)
  }
)

;; Completed energy trades
(define-map energy-trades 
  { trade-id: uint }
  {
    offer-id: uint,
    demand-id: uint,
    producer-address: principal,
    consumer-address: principal,
    energy-amount: uint, ;; kWh
    agreed-price-per-kwh: uint, ;; microSTX per kWh
    total-amount: uint, ;; Total STX
    platform-fee: uint, ;; STX fee
    carbon-credits-transferred: uint,
    trade-timestamp: uint,
    delivery-start: uint,
    delivery-end: uint,
    settlement-status: (string-ascii 15) ;; "pending", "completed", "disputed"
  }
)

;; Grid location information
(define-map grid-locations 
  { location-code: (string-ascii 10) }
  {
    region-name: (string-ascii 50),
    grid-capacity: uint, ;; kW
    current-load: uint, ;; kW
    transmission-loss-rate: uint, ;; Percentage * 100
    congestion-level: uint, ;; 0-100 scale
    base-transmission-fee: uint, ;; microSTX per kWh
    last-updated: uint
  }
)

;; Energy producer profiles
(define-map energy-producers 
  { producer-address: principal }
  {
    producer-name: (string-ascii 100),
    location-codes: (list 5 (string-ascii 10)),
    energy-types: (list 4 (string-ascii 20)),
    total-capacity: uint, ;; kW
    reliability-score: uint, ;; 0-100 scale
    carbon-certification: (string-ascii 30),
    total-energy-sold: uint, ;; kWh
    average-rating: uint, ;; 0-100 scale
    verified: bool,
    registration-block: uint
  }
)

;; Energy consumer profiles
(define-map energy-consumers 
  { consumer-address: principal }
  {
    consumer-name: (string-ascii 100),
    location-codes: (list 3 (string-ascii 10)),
    consumption-pattern: (string-ascii 30), ;; "residential", "commercial", "industrial"
    sustainability-preference: uint, ;; 0-100 scale
    total-energy-purchased: uint, ;; kWh
    payment-history-score: uint, ;; 0-100 scale
    verified: bool,
    registration-block: uint
  }
)

;; Dynamic pricing data
(define-map pricing-data 
  { location-code: (string-ascii 10), time-period: uint }
  {
    average-price: uint, ;; microSTX per kWh
    supply-level: uint, ;; 0-100 scale
    demand-level: uint, ;; 0-100 scale
    price-volatility: uint, ;; Standard deviation
    renewable-premium: uint, ;; Additional price for renewable
    peak-demand-multiplier: uint, ;; Price multiplier during peak
    updated-block: uint
  }
)

;; Private Functions

;; Calculate transmission cost based on distance and grid congestion
(define-private (calculate-transmission-cost (from-location (string-ascii 10)) 
                                           (to-location (string-ascii 10))
                                           (energy-amount uint))
  (let ((from-grid (default-to { base-transmission-fee: u1000, congestion-level: u50 }
                                (map-get? grid-locations { location-code: from-location })))
        (to-grid (default-to { base-transmission-fee: u1000, congestion-level: u50 }
                              (map-get? grid-locations { location-code: to-location }))))
    (let ((base-fee (get base-transmission-fee from-grid))
          (congestion-multiplier (+ u100 (get congestion-level from-grid)))
          (distance-factor u110)) ;; Simplified distance calculation
      (/ (* (* energy-amount base-fee) congestion-multiplier distance-factor) u10000)
    )
  )
)

;; Calculate dynamic pricing based on supply/demand
(define-private (calculate-dynamic-price (location-code (string-ascii 10)) 
                                        (base-price uint)
                                        (energy-type (string-ascii 20)))
  (let ((pricing-info (default-to { supply-level: u50, demand-level: u50, renewable-premium: u0 }
                                   (map-get? pricing-data { location-code: location-code, time-period: (/ block-height u144) }))))
    (let ((supply-demand-ratio (if (> (get supply-level pricing-info) u0) 
                                 (/ (get demand-level pricing-info) (get supply-level pricing-info)) 
                                 u200))
          (renewable-bonus (if (or (is-eq energy-type "solar") 
                                 (is-eq energy-type "wind")
                                 (is-eq energy-type "hydro"))
                            (get renewable-premium pricing-info)
                            u0)))
      (+ base-price 
         (/ (* base-price supply-demand-ratio) u100)
         renewable-bonus)
    )
  )
)

;; Validate energy offer parameters
(define-private (is-valid-offer (energy-amount uint) (price uint) (start-block uint) (end-block uint))
  (and (> energy-amount u0)
       (> price u0)
       (> end-block start-block)
       (> start-block block-height))
)

;; Check if offer and demand are compatible
(define-private (is-compatible-match (offer-data { energy-type: (string-ascii 20), 
                                                  location-code: (string-ascii 10),
                                                  energy-amount: uint,
                                                  price-per-kwh: uint,
                                                  availability-start: uint,
                                                  availability-end: uint })
                                    (demand-data { preferred-energy-types: (list 4 (string-ascii 20)),
                                                  location-code: (string-ascii 10),
                                                  energy-amount: uint,
                                                  max-price-per-kwh: uint,
                                                  required-start: uint,
                                                  required-end: uint }))
  (and 
    ;; Energy type compatibility
    (is-some (index-of (get preferred-energy-types demand-data) (get energy-type offer-data)))
    ;; Location compatibility (same grid region)
    (is-eq (get location-code offer-data) (get location-code demand-data))
    ;; Sufficient energy amount
    (>= (get energy-amount offer-data) (get energy-amount demand-data))
    ;; Price compatibility
    (<= (get price-per-kwh offer-data) (get max-price-per-kwh demand-data))
    ;; Time compatibility
    (and (<= (get availability-start offer-data) (get required-start demand-data))
         (>= (get availability-end offer-data) (get required-end demand-data))))
)

;; Public Functions

;; Register as energy producer
(define-public (register-producer (producer-name (string-ascii 100))
                                 (location-codes (list 5 (string-ascii 10)))
                                 (energy-types (list 4 (string-ascii 20)))
                                 (total-capacity uint)
                                 (carbon-certification (string-ascii 30)))
  (begin
    (asserts! (> (len producer-name) u0) ERR_INVALID_DATA)
    (asserts! (> total-capacity u0) ERR_INVALID_DATA)
    
    (map-set energy-producers 
      { producer-address: tx-sender }
      {
        producer-name: producer-name,
        location-codes: location-codes,
        energy-types: energy-types,
        total-capacity: total-capacity,
        reliability-score: u50,
        carbon-certification: carbon-certification,
        total-energy-sold: u0,
        average-rating: u50,
        verified: false,
        registration-block: block-height
      }
    )
    
    (ok true)
  )
)

;; Register as energy consumer
(define-public (register-consumer (consumer-name (string-ascii 100))
                                 (location-codes (list 3 (string-ascii 10)))
                                 (consumption-pattern (string-ascii 30))
                                 (sustainability-preference uint))
  (begin
    (asserts! (> (len consumer-name) u0) ERR_INVALID_DATA)
    (asserts! (<= sustainability-preference u100) ERR_INVALID_DATA)
    
    (map-set energy-consumers 
      { consumer-address: tx-sender }
      {
        consumer-name: consumer-name,
        location-codes: location-codes,
        consumption-pattern: consumption-pattern,
        sustainability-preference: sustainability-preference,
        total-energy-purchased: u0,
        payment-history-score: u100,
        verified: false,
        registration-block: block-height
      }
    )
    
    (ok true)
  )
)

;; Create energy offer
(define-public (create-energy-offer (energy-type (string-ascii 20))
                                  (energy-amount uint)
                                  (price-per-kwh uint)
                                  (location-code (string-ascii 10))
                                  (availability-start uint)
                                  (availability-end uint)
                                  (carbon-credits uint)
                                  (certification (string-ascii 30)))
  (let ((offer-id (var-get next-offer-id)))
    (asserts! (is-some (map-get? energy-producers { producer-address: tx-sender })) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-offer energy-amount price-per-kwh availability-start availability-end) ERR_INVALID_DATA)
    
    (let ((dynamic-price (calculate-dynamic-price location-code price-per-kwh energy-type)))
      (map-set energy-offers 
        { offer-id: offer-id }
        {
          producer-address: tx-sender,
          energy-type: energy-type,
          energy-amount: energy-amount,
          price-per-kwh: dynamic-price,
          location-code: location-code,
          availability-start: availability-start,
          availability-end: availability-end,
          carbon-credits: carbon-credits,
          certification: certification,
          status: "available",
          created-block: block-height,
          matched-demand-id: none
        }
      )
      
      (var-set next-offer-id (+ offer-id u1))
      
      (ok offer-id)
    )
  )
)

;; Create energy demand
(define-public (create-energy-demand (energy-amount uint)
                                   (max-price-per-kwh uint)
                                   (location-code (string-ascii 10))
                                   (required-start uint)
                                   (required-end uint)
                                   (preferred-energy-types (list 4 (string-ascii 20)))
                                   (min-carbon-credits uint))
  (let ((demand-id (var-get next-demand-id)))
    (asserts! (is-some (map-get? energy-consumers { consumer-address: tx-sender })) ERR_NOT_AUTHORIZED)
    (asserts! (and (> energy-amount u0) (> max-price-per-kwh u0)) ERR_INVALID_DATA)
    (asserts! (> required-end required-start) ERR_INVALID_DATA)
    
    (map-set energy-demands 
      { demand-id: demand-id }
      {
        consumer-address: tx-sender,
        energy-amount: energy-amount,
        max-price-per-kwh: max-price-per-kwh,
        location-code: location-code,
        required-start: required-start,
        required-end: required-end,
        preferred-energy-types: preferred-energy-types,
        min-carbon-credits: min-carbon-credits,
        status: "open",
        created-block: block-height,
        matched-offer-id: none
      }
    )
    
    (var-set next-demand-id (+ demand-id u1))
    
    (ok demand-id)
  )
)

;; Match energy offer with demand
(define-public (match-energy-trade (offer-id uint) (demand-id uint))
  (let ((offer-data (unwrap! (map-get? energy-offers { offer-id: offer-id }) ERR_OFFER_NOT_FOUND))
        (demand-data (unwrap! (map-get? energy-demands { demand-id: demand-id }) ERR_DEMAND_NOT_FOUND))
        (trade-id (var-get next-trade-id)))
    
    (asserts! (is-eq (get status offer-data) "available") ERR_ALREADY_MATCHED)
    (asserts! (is-eq (get status demand-data) "open") ERR_ALREADY_MATCHED)
    (asserts! (is-compatible-match 
                { energy-type: (get energy-type offer-data),
                  location-code: (get location-code offer-data),
                  energy-amount: (get energy-amount offer-data),
                  price-per-kwh: (get price-per-kwh offer-data),
                  availability-start: (get availability-start offer-data),
                  availability-end: (get availability-end offer-data) }
                { preferred-energy-types: (get preferred-energy-types demand-data),
                  location-code: (get location-code demand-data),
                  energy-amount: (get energy-amount demand-data),
                  max-price-per-kwh: (get max-price-per-kwh demand-data),
                  required-start: (get required-start demand-data),
                  required-end: (get required-end demand-data) }) ERR_PRICE_MISMATCH)
    
    (let ((agreed-price (get price-per-kwh offer-data))
          (energy-amount (get energy-amount demand-data))
          (total-amount (* energy-amount agreed-price))
          (platform-fee (/ (* total-amount (var-get platform-fee-rate)) u10000))
          (transmission-cost (calculate-transmission-cost 
                            (get location-code offer-data)
                            (get location-code demand-data)
                            energy-amount)))
      
      ;; Create trade record
      (map-set energy-trades 
        { trade-id: trade-id }
        {
          offer-id: offer-id,
          demand-id: demand-id,
          producer-address: (get producer-address offer-data),
          consumer-address: (get consumer-address demand-data),
          energy-amount: energy-amount,
          agreed-price-per-kwh: agreed-price,
          total-amount: (+ total-amount transmission-cost),
          platform-fee: platform-fee,
          carbon-credits-transferred: (get carbon-credits offer-data),
          trade-timestamp: block-height,
          delivery-start: (get required-start demand-data),
          delivery-end: (get required-end demand-data),
          settlement-status: "pending"
        }
      )
      
      ;; Update offer status
      (map-set energy-offers 
        { offer-id: offer-id }
        (merge offer-data { status: "matched", matched-demand-id: (some demand-id) })
      )
      
      ;; Update demand status
      (map-set energy-demands 
        { demand-id: demand-id }
        (merge demand-data { status: "matched", matched-offer-id: (some offer-id) })
      )
      
      ;; Update statistics
      (var-set next-trade-id (+ trade-id u1))
      (var-set total-energy-traded (+ (var-get total-energy-traded) energy-amount))
      (var-set total-trade-volume (+ (var-get total-trade-volume) total-amount))
      
      (ok trade-id)
    )
  )
)

;; Complete energy delivery and settlement
(define-public (complete-trade-settlement (trade-id uint))
  (let ((trade-data (unwrap! (map-get? energy-trades { trade-id: trade-id }) ERR_OFFER_NOT_FOUND)))
    
    (asserts! (or (is-eq tx-sender (get producer-address trade-data))
                  (is-eq tx-sender (get consumer-address trade-data))
                  (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get settlement-status trade-data) "pending") ERR_ALREADY_MATCHED)
    (asserts! (>= block-height (get delivery-end trade-data)) ERR_INVALID_DATA)
    
    ;; Update trade settlement status
    (map-set energy-trades 
      { trade-id: trade-id }
      (merge trade-data { settlement-status: "completed" })
    )
    
    ;; Update producer statistics
    (match (map-get? energy-producers { producer-address: (get producer-address trade-data) })
      producer-profile
        (map-set energy-producers 
          { producer-address: (get producer-address trade-data) }
          (merge producer-profile { total-energy-sold: (+ (get total-energy-sold producer-profile) (get energy-amount trade-data)) }))
      false
    )
    
    ;; Update consumer statistics
    (match (map-get? energy-consumers { consumer-address: (get consumer-address trade-data) })
      consumer-profile
        (map-set energy-consumers 
          { consumer-address: (get consumer-address trade-data) }
          (merge consumer-profile { total-energy-purchased: (+ (get total-energy-purchased consumer-profile) (get energy-amount trade-data)) }))
      false
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get energy offer details
(define-read-only (get-energy-offer (offer-id uint))
  (map-get? energy-offers { offer-id: offer-id })
)

;; Get energy demand details
(define-read-only (get-energy-demand (demand-id uint))
  (map-get? energy-demands { demand-id: demand-id })
)

;; Get trade details
(define-read-only (get-energy-trade (trade-id uint))
  (map-get? energy-trades { trade-id: trade-id })
)

;; Get producer profile
(define-read-only (get-producer-profile (producer-address principal))
  (map-get? energy-producers { producer-address: producer-address })
)

;; Get consumer profile
(define-read-only (get-consumer-profile (consumer-address principal))
  (map-get? energy-consumers { consumer-address: consumer-address })
)

;; Get grid location info
(define-read-only (get-grid-location (location-code (string-ascii 10)))
  (map-get? grid-locations { location-code: location-code })
)

;; Get pricing data
(define-read-only (get-pricing-data (location-code (string-ascii 10)) (time-period uint))
  (map-get? pricing-data { location-code: location-code, time-period: time-period })
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-energy-traded: (var-get total-energy-traded),
    total-trade-volume: (var-get total-trade-volume),
    total-offers: (var-get next-offer-id),
    total-demands: (var-get next-demand-id),
    total-trades: (var-get next-trade-id),
    platform-fee-rate: (var-get platform-fee-rate)
  }
)
