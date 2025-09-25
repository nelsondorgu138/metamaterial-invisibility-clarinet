;; title: metamaterial-fabrication-unit
;; version: 1.0.0
;; summary: 3D printing system for acoustic metamaterials with negative refractive indices
;; description: Manages molecular-level fabrication of programmable acoustic metamaterials

;; traits
;;

;; token definitions
;;

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-material (err u101))
(define-constant err-insufficient-resources (err u102))
(define-constant err-fabrication-failed (err u103))
(define-constant err-invalid-parameters (err u104))
(define-constant err-queue-full (err u105))
(define-constant err-not-found (err u106))

(define-constant max-queue-size u100)
(define-constant min-density u100)
(define-constant max-density u2000)
(define-constant min-refractive-index -3000)
(define-constant max-refractive-index 3000)

;; data vars
(define-data-var fabrication-counter uint u0)
(define-data-var total-materials-created uint u0)
(define-data-var system-active bool true)
(define-data-var maintenance-mode bool false)
(define-data-var resource-level uint u1000)

;; data maps
(define-map material-specifications
  { material-id: uint }
  {
    name: (string-ascii 64),
    density: uint,
    refractive-index: int,
    porosity: uint,
    resonance-frequency: uint,
    created-at: uint,
    creator: principal
  }
)

(define-map fabrication-queue
  { queue-position: uint }
  {
    material-id: uint,
    priority: uint,
    estimated-time: uint,
    status: (string-ascii 32),
    requester: principal
  }
)

(define-map material-properties
  { property-name: (string-ascii 32) }
  {
    base-value: int,
    multiplier: uint,
    unit: (string-ascii 16)
  }
)

(define-map user-permissions
  { user: principal }
  {
    can-fabricate: bool,
    max-queue-items: uint,
    permission-level: uint
  }
)

;; public functions

(define-public (initialize-system)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set system-active true)
    (var-set maintenance-mode false)
    (var-set resource-level u1000)
    ;; Initialize base material properties
    (map-set material-properties 
      { property-name: "base-density" }
      { base-value: 850, multiplier: u1, unit: "kg/m3" })
    (map-set material-properties
      { property-name: "base-refractive" }
      { base-value: -1500, multiplier: u100, unit: "unitless" })
    (ok true)
  )
)

(define-public (create-material-specification
  (name (string-ascii 64))
  (density uint)
  (refractive-index int)
  (porosity uint)
  (resonance-frequency uint)
  )
  (let
    (
      (material-id (+ (var-get fabrication-counter) u1))
      (current-block stacks-block-height)
    )
    (asserts! (var-get system-active) err-fabrication-failed)
    (asserts! (not (var-get maintenance-mode)) err-fabrication-failed)
    (asserts! (and (>= density min-density) (<= density max-density)) err-invalid-parameters)
    (asserts! (and (>= refractive-index min-refractive-index) 
                   (<= refractive-index max-refractive-index)) err-invalid-parameters)
    (asserts! (<= porosity u100) err-invalid-parameters)
    (asserts! (> resonance-frequency u0) err-invalid-parameters)
    
    (map-set material-specifications
      { material-id: material-id }
      {
        name: name,
        density: density,
        refractive-index: refractive-index,
        porosity: porosity,
        resonance-frequency: resonance-frequency,
        created-at: current-block,
        creator: tx-sender
      }
    )
    
    (var-set fabrication-counter material-id)
    (ok material-id)
  )
)

(define-public (fabricate-component
  (material-id uint)
  (priority uint)
  )
  (let
    (
      (queue-position (+ (get-queue-length) u1))
      (material-spec (unwrap! (map-get? material-specifications { material-id: material-id }) err-not-found))
      (estimated-time (calculate-fabrication-time material-id))
    )
    (asserts! (var-get system-active) err-fabrication-failed)
    (asserts! (<= queue-position max-queue-size) err-queue-full)
    (asserts! (>= (var-get resource-level) u50) err-insufficient-resources)
    (asserts! (<= priority u10) err-invalid-parameters)
    
    (map-set fabrication-queue
      { queue-position: queue-position }
      {
        material-id: material-id,
        priority: priority,
        estimated-time: estimated-time,
        status: "queued",
        requester: tx-sender
      }
    )
    
    ;; Consume resources
    (var-set resource-level (- (var-get resource-level) u50))
    (ok queue-position)
  )
)

(define-public (process-fabrication-queue)
  (begin
    (asserts! (var-get system-active) err-fabrication-failed)
    (asserts! (not (var-get maintenance-mode)) err-fabrication-failed)
    
    ;; Process the highest priority item in queue
    (let
      (
        (next-item (get-next-queue-item))
      )
      ;; Process first item in queue (simplified implementation)
      (if (is-some next-item)
        (begin
          (try! (execute-fabrication u1))
          (ok true))
        (ok false)
      )
    )
  )
)

(define-public (update-material-property
  (material-id uint)
  (property-name (string-ascii 32))
  (new-value int)
  )
  (let
    (
      (material-spec (unwrap! (map-get? material-specifications { material-id: material-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator material-spec)) err-owner-only)
    (asserts! (var-get system-active) err-fabrication-failed)
    
    ;; Update specific property based on property-name
    (if (is-eq property-name "refractive-index")
      (begin
        (asserts! (and (>= new-value min-refractive-index) 
                       (<= new-value max-refractive-index)) err-invalid-parameters)
        (map-set material-specifications
          { material-id: material-id }
          (merge material-spec { refractive-index: new-value }))
        (ok true)
      )
      (ok false)
    )
  )
)

(define-public (set-maintenance-mode (enabled bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set maintenance-mode enabled)
    (ok enabled)
  )
)

(define-public (replenish-resources (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set resource-level (+ (var-get resource-level) amount))
    (ok (var-get resource-level))
  )
)

;; read only functions

(define-read-only (get-material-specification (material-id uint))
  (map-get? material-specifications { material-id: material-id })
)

(define-read-only (get-fabrication-status (queue-position uint))
  (map-get? fabrication-queue { queue-position: queue-position })
)

(define-read-only (get-system-status)
  {
    active: (var-get system-active),
    maintenance-mode: (var-get maintenance-mode),
    resource-level: (var-get resource-level),
    queue-length: (get-queue-length),
    total-materials: (var-get total-materials-created)
  }
)

(define-read-only (calculate-fabrication-time (material-id uint))
  (let
    (
      (material-spec (unwrap! (map-get? material-specifications { material-id: material-id }) u0))
      (base-time u100)
      (density-factor (/ (get density material-spec) u100))
      (complexity-factor (if (< (get refractive-index material-spec) 0) u2 u1))
    )
    (* base-time (* density-factor complexity-factor))
  )
)

(define-read-only (get-queue-length)
  (let
    (
      (counter u1)
    )
    ;; Simple implementation - in production this would be more sophisticated
    (fold count-queue-items (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10) u0)
  )
)

(define-read-only (get-material-count)
  (var-get fabrication-counter)
)

;; private functions

(define-private (execute-fabrication (queue-position uint))
  (let
    (
      (queue-item (unwrap! (map-get? fabrication-queue { queue-position: queue-position }) err-not-found))
    )
    ;; Update status to completed
    (map-set fabrication-queue
      { queue-position: queue-position }
      (merge queue-item { status: "completed" })
    )
    
    ;; Increment total materials created
    (var-set total-materials-created (+ (var-get total-materials-created) u1))
    (ok true)
  )
)

(define-private (get-next-queue-item)
  ;; Simplified implementation - returns first queued item
  (let
    (
      (position u1)
    )
    (map-get? fabrication-queue { queue-position: position })
  )
)

(define-private (count-queue-items (position uint) (acc uint))
  (if (is-some (map-get? fabrication-queue { queue-position: position }))
    (+ acc u1)
    acc
  )
)

(define-private (validate-material-parameters
  (density uint)
  (refractive-index int)
  (porosity uint)
  )
  (and
    (and (>= density min-density) (<= density max-density))
    (and (>= refractive-index min-refractive-index) (<= refractive-index max-refractive-index))
    (<= porosity u100)
  )
)
