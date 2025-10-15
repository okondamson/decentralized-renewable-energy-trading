;; Grid Stability Coordinator Smart Contract
;; Coordinates grid stability with renewable energy integration and manages storage systems
;; Balances supply fluctuations and prevents blackouts through predictive load management

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u600))
(define-constant ERR_STORAGE_NOT_FOUND (err u601))
(define-constant ERR_GRID_OVERLOAD (err u602))
(define-constant ERR_INSUFFICIENT_CAPACITY (err u603))
(define-constant ERR_INVALID_DATA (err u604))
(define-constant ERR_EMERGENCY_ACTIVE (err u605))

;; Data Variables
(define-data-var next-storage-id uint u1)
(define-data-var next-grid-event-id uint u1)
(define-data-var emergency-mode-active bool false)
(define-data-var total-grid-capacity uint u0)
(define-data-var total-storage-capacity uint u0)

;; Data Maps

;; Energy storage systems
(define-map storage-systems 
  { storage-id: uint }
  {
    owner-address: principal,
    storage-type: (string-ascii 20), ;; "battery", "pumped-hydro", "compressed-air"
    capacity: uint, ;; kWh
    current-charge: uint, ;; kWh
    max-discharge-rate: uint, ;; kW
    max-charge-rate: uint, ;; kW
    efficiency: uint, ;; Percentage * 100
    location-code: (string-ascii 10),
    status: (string-ascii 15), ;; "active", "maintenance", "offline"
    grid-service-provider: bool,
    last-updated: uint
  }
)

;; Grid stability events
(define-map grid-events 
  { event-id: uint }
  {
    event-type: (string-ascii 20), ;; "frequency_drop", "voltage_sag", "overload"
    location-code: (string-ascii 10),
    severity: uint, ;; 1-10 scale
    timestamp: uint,
    response-time: uint, ;; Blocks to resolution
    mitigation-actions: (string-ascii 200),
    resolved: bool,
    affected-capacity: uint ;; kW
  }
)

;; Storage dispatch orders
(define-map dispatch-orders 
  { order-id: uint }
  {
    storage-id: uint,
    action: (string-ascii 10), ;; "charge", "discharge"
    target-amount: uint, ;; kWh
    priority-level: uint, ;; 1-5 scale
    created-block: uint,
    executed-block: (optional uint),
    status: (string-ascii 15) ;; "pending", "executing", "completed", "failed"
  }
)

;; Grid load forecasting
(define-map load-forecasts 
  { location-code: (string-ascii 10), forecast-hour: uint }
  {
    predicted-demand: uint, ;; kW
    predicted-supply: uint, ;; kW
    confidence-level: uint, ;; Percentage * 100
    renewable-forecast: uint, ;; kW from renewables
    storage-requirement: uint, ;; kWh needed
    last-updated: uint
  }
)

;; Emergency response protocols
(define-map emergency-protocols 
  { protocol-id: uint }
  {
    trigger-conditions: (string-ascii 200),
    response-actions: (string-ascii 300),
    priority-loads: (list 10 (string-ascii 20)),
    storage-dispatch-plan: (string-ascii 200),
    communication-plan: (string-ascii 150),
    recovery-procedures: (string-ascii 250),
    activated-count: uint,
    last-activation: uint
  }
)

;; Grid service providers
(define-map grid-service-providers 
  { provider-address: principal }
  {
    provider-name: (string-ascii 100),
    service-types: (list 5 (string-ascii 30)),
    capacity-provided: uint, ;; kW
    reliability-score: uint, ;; 0-100 scale
    response-time-avg: uint, ;; Average response in blocks
    total-services-provided: uint,
    compensation-earned: uint,
    verified: bool,
    registration-block: uint
  }
)

;; Private Functions

;; Calculate grid stability score
(define-private (calculate-stability-score (supply uint) (demand uint) (storage-available uint))
  (let ((supply-demand-ratio (if (> demand u0) (/ (* supply u100) demand) u100))
        (storage-ratio (if (> demand u0) (/ (* storage-available u100) demand) u100)))
    (let ((base-score (if (and (>= supply-demand-ratio u90) (<= supply-demand-ratio u110)) u100 u50))
          (storage-bonus (if (>= storage-ratio u20) u20 u0)))
      (if (<= (+ base-score storage-bonus) u100)
        (+ base-score storage-bonus)
        u100)
    )
  )
)

;; Determine emergency response level
(define-private (get-emergency-level (stability-score uint))
  (if (< stability-score u30) u5      ;; Critical
    (if (< stability-score u50) u4    ;; High
      (if (< stability-score u70) u3  ;; Medium
        (if (< stability-score u85) u2 ;; Low
          u1))))                      ;; Normal
)

;; Calculate storage dispatch priority
(define-private (calculate-dispatch-priority (event-severity uint) (location-proximity uint) (storage-capacity uint))
  (let ((severity-weight (* event-severity u3))
        (proximity-weight (- u10 location-proximity))
        (capacity-weight (/ storage-capacity u1000)))
    (+ severity-weight proximity-weight capacity-weight)
  )
)

;; Public Functions

;; Register storage system
(define-public (register-storage-system (storage-type (string-ascii 20))
                                       (capacity uint)
                                       (max-discharge-rate uint)
                                       (max-charge-rate uint)
                                       (efficiency uint)
                                       (location-code (string-ascii 10))
                                       (provide-grid-services bool))
  (let ((storage-id (var-get next-storage-id)))
    (asserts! (> capacity u0) ERR_INVALID_DATA)
    (asserts! (> max-discharge-rate u0) ERR_INVALID_DATA)
    (asserts! (<= efficiency u10000) ERR_INVALID_DATA) ;; Max 100%
    
    (map-set storage-systems 
      { storage-id: storage-id }
      {
        owner-address: tx-sender,
        storage-type: storage-type,
        capacity: capacity,
        current-charge: u0,
        max-discharge-rate: max-discharge-rate,
        max-charge-rate: max-charge-rate,
        efficiency: efficiency,
        location-code: location-code,
        status: "active",
        grid-service-provider: provide-grid-services,
        last-updated: block-height
      }
    )
    
    (var-set next-storage-id (+ storage-id u1))
    (var-set total-storage-capacity (+ (var-get total-storage-capacity) capacity))
    
    (ok storage-id)
  )
)

;; Report grid stability event
(define-public (report-grid-event (event-type (string-ascii 20))
                                 (location-code (string-ascii 10))
                                 (severity uint)
                                 (affected-capacity uint)
                                 (description (string-ascii 200)))
  (let ((event-id (var-get next-grid-event-id)))
    (asserts! (and (>= severity u1) (<= severity u10)) ERR_INVALID_DATA)
    (asserts! (> affected-capacity u0) ERR_INVALID_DATA)
    
    (map-set grid-events 
      { event-id: event-id }
      {
        event-type: event-type,
        location-code: location-code,
        severity: severity,
        timestamp: block-height,
        response-time: u0,
        mitigation-actions: description,
        resolved: false,
        affected-capacity: affected-capacity
      }
    )
    
    (var-set next-grid-event-id (+ event-id u1))
    
    ;; Trigger emergency mode if severity is high
    (if (>= severity u8)
      (var-set emergency-mode-active true)
      false
    )
    
    (ok event-id)
  )
)

;; Dispatch storage system
(define-public (dispatch-storage (storage-id uint)
                               (action (string-ascii 10))
                               (target-amount uint)
                               (priority-level uint))
  (let ((storage-data (unwrap! (map-get? storage-systems { storage-id: storage-id }) ERR_STORAGE_NOT_FOUND))
        (order-id (var-get next-grid-event-id)))
    
    (asserts! (or (is-eq tx-sender (get owner-address storage-data))
                  (is-eq tx-sender CONTRACT_OWNER)
                  (get grid-service-provider storage-data)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status storage-data) "active") ERR_INVALID_DATA)
    (asserts! (and (>= priority-level u1) (<= priority-level u5)) ERR_INVALID_DATA)
    
    ;; Validate action feasibility
    (if (is-eq action "discharge")
      (asserts! (<= target-amount (get current-charge storage-data)) ERR_INSUFFICIENT_CAPACITY)
      (asserts! (<= target-amount (- (get capacity storage-data) (get current-charge storage-data))) ERR_INSUFFICIENT_CAPACITY)
    )
    
    (map-set dispatch-orders 
      { order-id: order-id }
      {
        storage-id: storage-id,
        action: action,
        target-amount: target-amount,
        priority-level: priority-level,
        created-block: block-height,
        executed-block: none,
        status: "pending"
      }
    )
    
    (ok order-id)
  )
)

;; Execute storage dispatch
(define-public (execute-dispatch (order-id uint))
  (let ((order-data (unwrap! (map-get? dispatch-orders { order-id: order-id }) ERR_STORAGE_NOT_FOUND))
        (storage-data (unwrap! (map-get? storage-systems { storage-id: (get storage-id order-data) }) ERR_STORAGE_NOT_FOUND)))
    
    (asserts! (or (is-eq tx-sender (get owner-address storage-data))
                  (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status order-data) "pending") ERR_INVALID_DATA)
    
    ;; Update storage charge level
    (let ((new-charge (if (is-eq (get action order-data) "discharge")
                        (- (get current-charge storage-data) (get target-amount order-data))
                        (+ (get current-charge storage-data) (get target-amount order-data)))))
      
      (map-set storage-systems 
        { storage-id: (get storage-id order-data) }
        (merge storage-data { current-charge: new-charge, last-updated: block-height })
      )
      
      (map-set dispatch-orders 
        { order-id: order-id }
        (merge order-data { status: "completed", executed-block: (some block-height) })
      )
      
      (ok true)
    )
  )
)

;; Update load forecast
(define-public (update-load-forecast (location-code (string-ascii 10))
                                   (forecast-hour uint)
                                   (predicted-demand uint)
                                   (predicted-supply uint)
                                   (renewable-forecast uint)
                                   (confidence-level uint))
  (begin
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER)
                  (is-some (map-get? grid-service-providers { provider-address: tx-sender }))) ERR_NOT_AUTHORIZED)
    (asserts! (<= confidence-level u10000) ERR_INVALID_DATA)
    
    (let ((storage-requirement (if (> predicted-demand predicted-supply)
                                 (- predicted-demand predicted-supply)
                                 u0)))
      (map-set load-forecasts 
        { location-code: location-code, forecast-hour: forecast-hour }
        {
          predicted-demand: predicted-demand,
          predicted-supply: predicted-supply,
          confidence-level: confidence-level,
          renewable-forecast: renewable-forecast,
          storage-requirement: storage-requirement,
          last-updated: block-height
        }
      )
    )
    
    (ok true)
  )
)

;; Register as grid service provider
(define-public (register-grid-service-provider (provider-name (string-ascii 100))
                                             (service-types (list 5 (string-ascii 30)))
                                             (capacity-provided uint))
  (begin
    (asserts! (> (len provider-name) u0) ERR_INVALID_DATA)
    (asserts! (> capacity-provided u0) ERR_INVALID_DATA)
    
    (map-set grid-service-providers 
      { provider-address: tx-sender }
      {
        provider-name: provider-name,
        service-types: service-types,
        capacity-provided: capacity-provided,
        reliability-score: u50,
        response-time-avg: u0,
        total-services-provided: u0,
        compensation-earned: u0,
        verified: false,
        registration-block: block-height
      }
    )
    
    (ok true)
  )
)

;; Activate emergency protocol
(define-public (activate-emergency-protocol (protocol-id uint))
  (let ((protocol-data (unwrap! (map-get? emergency-protocols { protocol-id: protocol-id }) ERR_STORAGE_NOT_FOUND)))
    
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (var-get emergency-mode-active) ERR_INVALID_DATA)
    
    (map-set emergency-protocols 
      { protocol-id: protocol-id }
      (merge protocol-data { 
        activated-count: (+ (get activated-count protocol-data) u1),
        last-activation: block-height 
      })
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get storage system details
(define-read-only (get-storage-system (storage-id uint))
  (map-get? storage-systems { storage-id: storage-id })
)

;; Get grid event details
(define-read-only (get-grid-event (event-id uint))
  (map-get? grid-events { event-id: event-id })
)

;; Get dispatch order details
(define-read-only (get-dispatch-order (order-id uint))
  (map-get? dispatch-orders { order-id: order-id })
)

;; Get load forecast
(define-read-only (get-load-forecast (location-code (string-ascii 10)) (forecast-hour uint))
  (map-get? load-forecasts { location-code: location-code, forecast-hour: forecast-hour })
)

;; Get grid service provider
(define-read-only (get-grid-service-provider (provider-address principal))
  (map-get? grid-service-providers { provider-address: provider-address })
)

;; Get emergency protocol
(define-read-only (get-emergency-protocol (protocol-id uint))
  (map-get? emergency-protocols { protocol-id: protocol-id })
)

;; Get system status
(define-read-only (get-system-status)
  {
    emergency-mode: (var-get emergency-mode-active),
    total-grid-capacity: (var-get total-grid-capacity),
    total-storage-capacity: (var-get total-storage-capacity),
    total-storage-systems: (var-get next-storage-id),
    total-grid-events: (var-get next-grid-event-id)
  }
)
