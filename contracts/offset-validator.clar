;; offset-validator
;; Carbon offset credits validation and management contract

;; Constants for error codes
(define-constant err-owner-only (err u400))
(define-constant err-not-authorized (err u401))
(define-constant err-project-not-found (err u402))
(define-constant err-credit-not-found (err u403))
(define-constant err-insufficient-credits (err u404))
(define-constant err-project-already-exists (err u405))
(define-constant err-invalid-amount (err u406))
(define-constant err-credit-already-retired (err u407))
(define-constant err-project-not-verified (err u408))
(define-constant err-invalid-methodology (err u409))

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Project status constants
(define-constant status-pending u0)
(define-constant status-verified u1)
(define-constant status-active u2)
(define-constant status-suspended u3)
(define-constant status-retired u4)

;; Credit status constants
(define-constant credit-issued u0)
(define-constant credit-transferred u1)
(define-constant credit-retired u2)
(define-constant credit-cancelled u3)

;; Offset project registry
(define-map offset-projects
  { project-id: uint }
  {
    developer: principal,
    name: (string-ascii 128),
    description: (string-ascii 512),
    methodology: (string-ascii 64),
    location: (string-ascii 128),
    project-type: (string-ascii 32),
    estimated-credits: uint,
    issued-credits: uint,
    retired-credits: uint,
    verification-standard: (string-ascii 32),
    status: uint,
    start-date: uint,
    end-date: uint,
    registration-block: uint,
    verifier: (optional principal)
  }
)

;; Carbon offset credits registry
(define-map offset-credits
  { credit-id: uint }
  {
    project-id: uint,
    owner: principal,
    amount: uint,
    vintage-year: uint,
    issuance-date: uint,
    status: uint,
    retirement-date: (optional uint),
    retirement-reason: (optional (string-ascii 256)),
    serial-number: (string-ascii 64),
    creation-block: uint
  }
)

;; Methodologies registry
(define-map methodologies
  { methodology-id: (string-ascii 64) }
  {
    name: (string-ascii 128),
    version: (string-ascii 16),
    description: (string-ascii 256),
    sector: (string-ascii 32),
    is-approved: bool,
    approval-date: uint,
    approving-body: (string-ascii 64)
  }
)

;; Credit transfers history
(define-map credit-transfers
  { transfer-id: uint }
  {
    credit-id: uint,
    from: principal,
    to: principal,
    amount: uint,
    transfer-date: uint,
    purpose: (string-ascii 128),
    transaction-block: uint
  }
)

;; Project verifiers registry
(define-map project-verifiers
  { verifier: principal }
  {
    name: (string-ascii 64),
    accreditation: (string-ascii 128),
    specializations: (list 5 (string-ascii 32)),
    is-active: bool,
    verification-count: uint,
    registration-block: uint
  }
)

;; Counters
(define-data-var project-counter uint u0)
(define-data-var credit-counter uint u0)
(define-data-var transfer-counter uint u0)

;; Global statistics
(define-data-var total-projects uint u0)
(define-data-var total-credits-issued uint u0)
(define-data-var total-credits-retired uint u0)
(define-data-var total-verifiers uint u0)

;; Credit balances by owner
(define-map credit-balances
  { owner: principal }
  { balance: uint, retired-balance: uint }
)

;; Public function to register methodology
(define-public (register-methodology (methodology-id (string-ascii 64)) (name (string-ascii 128)) (version (string-ascii 16)) (description (string-ascii 256)) (sector (string-ascii 32)) (approving-body (string-ascii 64)))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-eq caller (var-get contract-owner)) err-owner-only)
    (asserts! (> (len methodology-id) u0) (err u410))
    (asserts! (> (len name) u0) (err u411))
    
    (map-set methodologies
      { methodology-id: methodology-id }
      {
        name: name,
        version: version,
        description: description,
        sector: sector,
        is-approved: true,
        approval-date: block-height,
        approving-body: approving-body
      }
    )
    
    (ok true)
  )
)

;; Public function to register project verifier
(define-public (register-verifier (name (string-ascii 64)) (accreditation (string-ascii 128)) (specializations (list 5 (string-ascii 32))))
  (let
    (
      (caller tx-sender)
      (existing-verifier (map-get? project-verifiers { verifier: caller }))
    )
    (asserts! (is-none existing-verifier) (err u412))
    (asserts! (> (len name) u0) (err u413))
    
    (map-set project-verifiers
      { verifier: caller }
      {
        name: name,
        accreditation: accreditation,
        specializations: specializations,
        is-active: true,
        verification-count: u0,
        registration-block: block-height
      }
    )
    
    (var-set total-verifiers (+ (var-get total-verifiers) u1))
    (ok true)
  )
)

;; Public function to register offset project
(define-public (register-project (name (string-ascii 128)) (description (string-ascii 512)) (methodology (string-ascii 64)) (location (string-ascii 128)) (project-type (string-ascii 32)) (estimated-credits uint) (verification-standard (string-ascii 32)) (start-date uint) (end-date uint))
  (let
    (
      (caller tx-sender)
      (project-id (+ (var-get project-counter) u1))
      (methodology-info (unwrap! (map-get? methodologies { methodology-id: methodology }) err-invalid-methodology))
    )
    (asserts! (> (len name) u0) (err u414))
    (asserts! (> estimated-credits u0) err-invalid-amount)
    (asserts! (< start-date end-date) (err u415))
    (asserts! (get is-approved methodology-info) err-invalid-methodology)
    
    (map-set offset-projects
      { project-id: project-id }
      {
        developer: caller,
        name: name,
        description: description,
        methodology: methodology,
        location: location,
        project-type: project-type,
        estimated-credits: estimated-credits,
        issued-credits: u0,
        retired-credits: u0,
        verification-standard: verification-standard,
        status: status-pending,
        start-date: start-date,
        end-date: end-date,
        registration-block: block-height,
        verifier: none
      }
    )
    
    (var-set project-counter project-id)
    (var-set total-projects (+ (var-get total-projects) u1))
    
    (ok project-id)
  )
)

;; Public function to verify project (verifier only)
(define-public (verify-project (project-id uint) (approve bool))
  (let
    (
      (caller tx-sender)
      (project-info (unwrap! (map-get? offset-projects { project-id: project-id }) err-project-not-found))
      (verifier-info (unwrap! (map-get? project-verifiers { verifier: caller }) (err u416)))
      (new-status (if approve status-verified status-suspended))
    )
    (asserts! (get is-active verifier-info) err-not-authorized)
    (asserts! (is-eq (get status project-info) status-pending) (err u417))
    
    (map-set offset-projects
      { project-id: project-id }
      (merge project-info {
        status: new-status,
        verifier: (some caller)
      })
    )
    
    ;; Update verifier count
    (map-set project-verifiers
      { verifier: caller }
      (merge verifier-info {
        verification-count: (+ (get verification-count verifier-info) u1)
      })
    )
    
    (ok approve)
  )
)

;; Public function to issue credits (project developer only, after verification)
(define-public (issue-credits (project-id uint) (amount uint) (vintage-year uint) (serial-number (string-ascii 64)))
  (let
    (
      (caller tx-sender)
      (project-info (unwrap! (map-get? offset-projects { project-id: project-id }) err-project-not-found))
      (credit-id (+ (var-get credit-counter) u1))
      (current-balance (default-to { balance: u0, retired-balance: u0 } (map-get? credit-balances { owner: caller })))
    )
    (asserts! (is-eq caller (get developer project-info)) err-not-authorized)
    (asserts! (is-eq (get status project-info) status-verified) err-project-not-verified)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= (+ (get issued-credits project-info) amount) (get estimated-credits project-info)) (err u418))
    
    ;; Create credit record
    (map-set offset-credits
      { credit-id: credit-id }
      {
        project-id: project-id,
        owner: caller,
        amount: amount,
        vintage-year: vintage-year,
        issuance-date: block-height,
        status: credit-issued,
        retirement-date: none,
        retirement-reason: none,
        serial-number: serial-number,
        creation-block: block-height
      }
    )
    
    ;; Update project issued credits
    (map-set offset-projects
      { project-id: project-id }
      (merge project-info {
        issued-credits: (+ (get issued-credits project-info) amount)
      })
    )
    
    ;; Update owner balance
    (map-set credit-balances
      { owner: caller }
      { balance: (+ (get balance current-balance) amount), retired-balance: (get retired-balance current-balance) }
    )
    
    (var-set credit-counter credit-id)
    (var-set total-credits-issued (+ (var-get total-credits-issued) amount))
    
    (ok credit-id)
  )
)

;; Public function to transfer credits
(define-public (transfer-credits (credit-id uint) (to principal) (amount uint) (purpose (string-ascii 128)))
  (let
    (
      (caller tx-sender)
      (credit-info (unwrap! (map-get? offset-credits { credit-id: credit-id }) err-credit-not-found))
      (transfer-id (+ (var-get transfer-counter) u1))
      (sender-balance (default-to { balance: u0, retired-balance: u0 } (map-get? credit-balances { owner: caller })))
      (recipient-balance (default-to { balance: u0, retired-balance: u0 } (map-get? credit-balances { owner: to })))
    )
    (asserts! (is-eq caller (get owner credit-info)) err-not-authorized)
    (asserts! (is-eq (get status credit-info) credit-issued) (err u419))
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount (get amount credit-info)) err-insufficient-credits)
    (asserts! (>= (get balance sender-balance) amount) err-insufficient-credits)
    
    ;; Update credit owner if full amount
    (if (is-eq amount (get amount credit-info))
      (map-set offset-credits
        { credit-id: credit-id }
        (merge credit-info {
          owner: to,
          status: credit-transferred
        })
      )
      ;; For partial transfers, would need more complex logic in production
      true
    )
    
    ;; Record transfer
    (map-set credit-transfers
      { transfer-id: transfer-id }
      {
        credit-id: credit-id,
        from: caller,
        to: to,
        amount: amount,
        transfer-date: block-height,
        purpose: purpose,
        transaction-block: block-height
      }
    )
    
    ;; Update balances
    (map-set credit-balances
      { owner: caller }
      { balance: (- (get balance sender-balance) amount), retired-balance: (get retired-balance sender-balance) }
    )
    (map-set credit-balances
      { owner: to }
      { balance: (+ (get balance recipient-balance) amount), retired-balance: (get retired-balance recipient-balance) }
    )
    
    (var-set transfer-counter transfer-id)
    (ok transfer-id)
  )
)

;; Public function to retire credits
(define-public (retire-credits (credit-id uint) (amount uint) (retirement-reason (string-ascii 256)))
  (let
    (
      (caller tx-sender)
      (credit-info (unwrap! (map-get? offset-credits { credit-id: credit-id }) err-credit-not-found))
      (project-info (unwrap! (map-get? offset-projects { project-id: (get project-id credit-info) }) err-project-not-found))
      (owner-balance (default-to { balance: u0, retired-balance: u0 } (map-get? credit-balances { owner: caller })))
    )
    (asserts! (is-eq caller (get owner credit-info)) err-not-authorized)
    (asserts! (not (is-eq (get status credit-info) credit-retired)) err-credit-already-retired)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount (get amount credit-info)) err-insufficient-credits)
    (asserts! (>= (get balance owner-balance) amount) err-insufficient-credits)
    
    ;; Update credit status
    (map-set offset-credits
      { credit-id: credit-id }
      (merge credit-info {
        status: credit-retired,
        retirement-date: (some block-height),
        retirement-reason: (some retirement-reason)
      })
    )
    
    ;; Update project retired credits
    (map-set offset-projects
      { project-id: (get project-id credit-info) }
      (merge project-info {
        retired-credits: (+ (get retired-credits project-info) amount)
      })
    )
    
    ;; Update owner balance
    (map-set credit-balances
      { owner: caller }
      {
        balance: (- (get balance owner-balance) amount),
        retired-balance: (+ (get retired-balance owner-balance) amount)
      }
    )
    
    (var-set total-credits-retired (+ (var-get total-credits-retired) amount))
    
    (ok true)
  )
)

;; Read-only function to get project info
(define-read-only (get-project (project-id uint))
  (map-get? offset-projects { project-id: project-id })
)

;; Read-only function to get credit info
(define-read-only (get-credit (credit-id uint))
  (map-get? offset-credits { credit-id: credit-id })
)

;; Read-only function to get methodology info
(define-read-only (get-methodology (methodology-id (string-ascii 64)))
  (map-get? methodologies { methodology-id: methodology-id })
)

;; Read-only function to get credit balance
(define-read-only (get-credit-balance (owner principal))
  (default-to { balance: u0, retired-balance: u0 } (map-get? credit-balances { owner: owner }))
)

;; Read-only function to get transfer info
(define-read-only (get-transfer (transfer-id uint))
  (map-get? credit-transfers { transfer-id: transfer-id })
)

;; Read-only function to get verifier info
(define-read-only (get-verifier (verifier principal))
  (map-get? project-verifiers { verifier: verifier })
)

;; Read-only function to get contract statistics
(define-read-only (get-contract-stats)
  {
    total-projects: (var-get total-projects),
    total-credits-issued: (var-get total-credits-issued),
    total-credits-retired: (var-get total-credits-retired),
    total-verifiers: (var-get total-verifiers),
    project-counter: (var-get project-counter),
    credit-counter: (var-get credit-counter),
    transfer-counter: (var-get transfer-counter)
  }
)

;; Admin function to suspend project
(define-public (suspend-project (project-id uint))
  (let
    (
      (caller tx-sender)
      (project-info (unwrap! (map-get? offset-projects { project-id: project-id }) err-project-not-found))
    )
    (asserts! (is-eq caller (var-get contract-owner)) err-owner-only)
    
    (map-set offset-projects
      { project-id: project-id }
      (merge project-info { status: status-suspended })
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
