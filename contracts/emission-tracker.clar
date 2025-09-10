;; emission-tracker
;; Carbon emission tracking and monitoring contract

;; Constants for error codes
(define-constant err-owner-only (err u300))
(define-constant err-not-authorized (err u301))
(define-constant err-entity-not-found (err u302))
(define-constant err-emission-not-found (err u303))
(define-constant err-invalid-amount (err u304))
(define-constant err-entity-already-exists (err u305))
(define-constant err-invalid-scope (err u306))
(define-constant err-verification-failed (err u307))
(define-constant err-report-not-found (err u308))
(define-constant err-invalid-timeframe (err u309))

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Emission scope constants
(define-constant scope-direct u1)      ;; Scope 1: Direct emissions
(define-constant scope-indirect u2)    ;; Scope 2: Indirect emissions from energy
(define-constant scope-value-chain u3) ;; Scope 3: Value chain emissions

;; Emission status constants
(define-constant status-pending u0)
(define-constant status-verified u1)
(define-constant status-disputed u2)
(define-constant status-rejected u3)

;; Entity registry
(define-map entities
  { entity: principal }
  {
    name: (string-ascii 64),
    entity-type: (string-ascii 32),
    registration-block: uint,
    is-active: bool,
    total-emissions: uint,
    verified-emissions: uint,
    last-report: uint
  }
)

;; Emission sources registry
(define-map emission-sources
  { source-id: uint }
  {
    entity: principal,
    source-name: (string-ascii 64),
    source-type: (string-ascii 32),
    location: (string-ascii 128),
    scope: uint,
    is-active: bool,
    creation-block: uint
  }
)

;; Emission records
(define-map emissions
  { emission-id: uint }
  {
    entity: principal,
    source-id: uint,
    amount-co2e: uint,  ;; CO2 equivalent in kg
    measurement-period-start: uint,
    measurement-period-end: uint,
    emission-factor: uint,
    activity-data: uint,
    scope: uint,
    status: uint,
    verifier: (optional principal),
    verification-notes: (string-ascii 256),
    creation-block: uint
  }
)

;; Emission reports (aggregated data)
(define-map emission-reports
  { report-id: uint }
  {
    entity: principal,
    reporting-period-start: uint,
    reporting-period-end: uint,
    total-scope1: uint,
    total-scope2: uint,
    total-scope3: uint,
    total-emissions: uint,
    verified-emissions: uint,
    report-status: uint,
    creation-block: uint
  }
)

;; Verifier registry
(define-map verifiers
  { verifier: principal }
  {
    name: (string-ascii 64),
    certification: (string-ascii 64),
    is-active: bool,
    verifications-count: uint,
    registration-block: uint
  }
)

;; Counters
(define-data-var emission-counter uint u0)
(define-data-var source-counter uint u0)
(define-data-var report-counter uint u0)

;; Global statistics
(define-data-var total-entities uint u0)
(define-data-var total-emissions uint u0)
(define-data-var total-verified-emissions uint u0)
(define-data-var total-verifiers uint u0)

;; Public function to register an entity
(define-public (register-entity (name (string-ascii 64)) (entity-type (string-ascii 32)))
  (let
    (
      (caller tx-sender)
      (existing-entity (map-get? entities { entity: caller }))
    )
    (asserts! (is-none existing-entity) err-entity-already-exists)
    (asserts! (> (len name) u0) (err u310))
    (asserts! (> (len entity-type) u0) (err u311))
    
    (map-set entities
      { entity: caller }
      {
        name: name,
        entity-type: entity-type,
        registration-block: block-height,
        is-active: true,
        total-emissions: u0,
        verified-emissions: u0,
        last-report: u0
      }
    )
    
    (var-set total-entities (+ (var-get total-entities) u1))
    (ok true)
  )
)

;; Public function to register emission source
(define-public (register-emission-source (source-name (string-ascii 64)) (source-type (string-ascii 32)) (location (string-ascii 128)) (scope uint))
  (let
    (
      (caller tx-sender)
      (source-id (+ (var-get source-counter) u1))
      (entity-info (unwrap! (map-get? entities { entity: caller }) err-entity-not-found))
    )
    (asserts! (get is-active entity-info) err-not-authorized)
    (asserts! (and (>= scope u1) (<= scope u3)) err-invalid-scope)
    (asserts! (> (len source-name) u0) (err u312))
    
    (map-set emission-sources
      { source-id: source-id }
      {
        entity: caller,
        source-name: source-name,
        source-type: source-type,
        location: location,
        scope: scope,
        is-active: true,
        creation-block: block-height
      }
    )
    
    (var-set source-counter source-id)
    (ok source-id)
  )
)

;; Public function to record emission
(define-public (record-emission (source-id uint) (amount-co2e uint) (period-start uint) (period-end uint) (emission-factor uint) (activity-data uint))
  (let
    (
      (caller tx-sender)
      (emission-id (+ (var-get emission-counter) u1))
      (source-info (unwrap! (map-get? emission-sources { source-id: source-id }) (err u313)))
      (entity-info (unwrap! (map-get? entities { entity: caller }) err-entity-not-found))
    )
    (asserts! (is-eq caller (get entity source-info)) err-not-authorized)
    (asserts! (get is-active entity-info) err-not-authorized)
    (asserts! (get is-active source-info) err-not-authorized)
    (asserts! (> amount-co2e u0) err-invalid-amount)
    (asserts! (< period-start period-end) err-invalid-timeframe)
    
    (map-set emissions
      { emission-id: emission-id }
      {
        entity: caller,
        source-id: source-id,
        amount-co2e: amount-co2e,
        measurement-period-start: period-start,
        measurement-period-end: period-end,
        emission-factor: emission-factor,
        activity-data: activity-data,
        scope: (get scope source-info),
        status: status-pending,
        verifier: none,
        verification-notes: "",
        creation-block: block-height
      }
    )
    
    ;; Update entity totals
    (map-set entities
      { entity: caller }
      (merge entity-info {
        total-emissions: (+ (get total-emissions entity-info) amount-co2e)
      })
    )
    
    (var-set emission-counter emission-id)
    (var-set total-emissions (+ (var-get total-emissions) amount-co2e))
    
    (ok emission-id)
  )
)

;; Public function to register verifier
(define-public (register-verifier (name (string-ascii 64)) (certification (string-ascii 64)))
  (let
    (
      (caller tx-sender)
      (existing-verifier (map-get? verifiers { verifier: caller }))
    )
    (asserts! (is-none existing-verifier) (err u314))
    (asserts! (> (len name) u0) (err u315))
    
    (map-set verifiers
      { verifier: caller }
      {
        name: name,
        certification: certification,
        is-active: true,
        verifications-count: u0,
        registration-block: block-height
      }
    )
    
    (var-set total-verifiers (+ (var-get total-verifiers) u1))
    (ok true)
  )
)

;; Public function to verify emission (verifier only)
(define-public (verify-emission (emission-id uint) (verification-notes (string-ascii 256)) (approve bool))
  (let
    (
      (caller tx-sender)
      (emission-info (unwrap! (map-get? emissions { emission-id: emission-id }) err-emission-not-found))
      (verifier-info (unwrap! (map-get? verifiers { verifier: caller }) (err u316)))
      (new-status (if approve status-verified status-rejected))
    )
    (asserts! (get is-active verifier-info) err-not-authorized)
    (asserts! (is-eq (get status emission-info) status-pending) err-verification-failed)
    
    (map-set emissions
      { emission-id: emission-id }
      (merge emission-info {
        status: new-status,
        verifier: (some caller),
        verification-notes: verification-notes
      })
    )
    
    ;; Update verifier count
    (map-set verifiers
      { verifier: caller }
      (merge verifier-info {
        verifications-count: (+ (get verifications-count verifier-info) u1)
      })
    )
    
    ;; Update verified emissions total if approved
    (if approve
      (begin
        (var-set total-verified-emissions (+ (var-get total-verified-emissions) (get amount-co2e emission-info)))
        (let
          (
            (entity-info (unwrap! (map-get? entities { entity: (get entity emission-info) }) err-entity-not-found))
          )
          (map-set entities
            { entity: (get entity emission-info) }
            (merge entity-info {
              verified-emissions: (+ (get verified-emissions entity-info) (get amount-co2e emission-info))
            })
          )
          true
        )
      )
      true
    )
    
    (ok approve)
  )
)

;; Public function to generate emission report
(define-public (generate-report (period-start uint) (period-end uint))
  (let
    (
      (caller tx-sender)
      (report-id (+ (var-get report-counter) u1))
      (entity-info (unwrap! (map-get? entities { entity: caller }) err-entity-not-found))
    )
    (asserts! (get is-active entity-info) err-not-authorized)
    (asserts! (< period-start period-end) err-invalid-timeframe)
    
    ;; For simplicity, using entity's total emissions - in production would calculate from emission records within timeframe
    (map-set emission-reports
      { report-id: report-id }
      {
        entity: caller,
        reporting-period-start: period-start,
        reporting-period-end: period-end,
        total-scope1: u0,  ;; Would calculate from actual emission records
        total-scope2: u0,
        total-scope3: u0,
        total-emissions: (get total-emissions entity-info),
        verified-emissions: (get verified-emissions entity-info),
        report-status: status-pending,
        creation-block: block-height
      }
    )
    
    ;; Update entity last report
    (map-set entities
      { entity: caller }
      (merge entity-info { last-report: report-id })
    )
    
    (var-set report-counter report-id)
    (ok report-id)
  )
)

;; Read-only function to get entity info
(define-read-only (get-entity (entity principal))
  (map-get? entities { entity: entity })
)

;; Read-only function to get emission source
(define-read-only (get-emission-source (source-id uint))
  (map-get? emission-sources { source-id: source-id })
)

;; Read-only function to get emission record
(define-read-only (get-emission (emission-id uint))
  (map-get? emissions { emission-id: emission-id })
)

;; Read-only function to get emission report
(define-read-only (get-emission-report (report-id uint))
  (map-get? emission-reports { report-id: report-id })
)

;; Read-only function to get verifier info
(define-read-only (get-verifier (verifier principal))
  (map-get? verifiers { verifier: verifier })
)

;; Read-only function to get contract statistics
(define-read-only (get-contract-stats)
  {
    total-entities: (var-get total-entities),
    total-emissions: (var-get total-emissions),
    total-verified-emissions: (var-get total-verified-emissions),
    total-verifiers: (var-get total-verifiers),
    emission-counter: (var-get emission-counter),
    source-counter: (var-get source-counter),
    report-counter: (var-get report-counter)
  }
)

;; Admin function to deactivate entity
(define-public (deactivate-entity (entity principal))
  (let
    (
      (caller tx-sender)
      (entity-info (unwrap! (map-get? entities { entity: entity }) err-entity-not-found))
    )
    (asserts! (is-eq caller (var-get contract-owner)) err-owner-only)
    
    (map-set entities
      { entity: entity }
      (merge entity-info { is-active: false })
    )
    
    (ok true)
  )
)

;; Admin function to update contract owner
(define-public (set-contract-owner (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) err-owner-only)
    (var-set contract-owner new-owner)
    (ok new-owner)
  )
)


;; title: emission-tracker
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

