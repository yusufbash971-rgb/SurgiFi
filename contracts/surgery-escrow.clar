;; SurgiFi - Surgery Escrow Contract
;; Manages milestone-based payments for surgical procedures

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_ESCROW_NOT_FOUND (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_ALREADY_FUNDED (err u103))
(define-constant ERR_NOT_FUNDED (err u104))
(define-constant ERR_INVALID_STATUS (err u105))
(define-constant ERR_PROVIDER_NOT_REGISTERED (err u106))
(define-constant ERR_MILESTONE_NOT_COMPLETED (err u107))
(define-constant ERR_INSUFFICIENT_FUNDS (err u108))
(define-constant ERR_DISPUTE_ACTIVE (err u109))
(define-constant ERR_ALREADY_COMPLETED (err u110))

;; Escrow status constants
(define-constant STATUS_CREATED u0)
(define-constant STATUS_FUNDED u1)
(define-constant STATUS_IN_PROGRESS u2)
(define-constant STATUS_COMPLETED u3)
(define-constant STATUS_DISPUTED u4)
(define-constant STATUS_REFUNDED u5)
(define-constant STATUS_CANCELLED u6)

;; Data Variables
(define-data-var escrow-counter uint u0)
(define-data-var dispute-resolution-period uint u144) ;; blocks (~24 hours)

;; Data Maps
(define-map escrows
  { escrow-id: uint }
  {
    patient: principal,
    provider: principal,
    total-amount: uint,
    deposited-amount: uint,
    released-amount: uint,
    milestone-count: uint,
    current-milestone: uint,
    status: uint,
    created-at: uint,
    surgery-type: (string-ascii 100),
    dispute-raised-at: (optional uint)
  }
)

(define-map providers
  { provider: principal }
  {
    name: (string-ascii 100),
    license-number: (string-ascii 50),
    specialty: (string-ascii 100),
    verified: bool,
    registration-date: uint,
    total-surgeries: uint,
    success-rate: uint
  }
)

(define-map escrow-milestones
  { escrow-id: uint, milestone-id: uint }
  {
    description: (string-ascii 200),
    percentage: uint,
    amount: uint,
    completed: bool,
    verified: bool,
    completed-at: (optional uint),
    verifier: (optional principal)
  }
)

(define-map patient-escrows
  { patient: principal, index: uint }
  { escrow-id: uint }
)

(define-map provider-escrows
  { provider: principal, index: uint }
  { escrow-id: uint }
)

;; Provider registration function
(define-public (register-provider (name (string-ascii 100)) 
                                 (license-number (string-ascii 50))
                                 (specialty (string-ascii 100)))
  (let ((provider tx-sender))
    (map-set providers
      { provider: provider }
      {
        name: name,
        license-number: license-number,
        specialty: specialty,
        verified: false,
        registration-date: stacks-block-height,
        total-surgeries: u0,
        success-rate: u100
      }
    )
    (ok provider)
  )
)

;; Verify provider (only contract owner)
(define-public (verify-provider (provider principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (match (map-get? providers { provider: provider })
      provider-data
        (begin
          (map-set providers
            { provider: provider }
            (merge provider-data { verified: true })
          )
          (ok true)
        )
      ERR_PROVIDER_NOT_REGISTERED
    )
  )
)

;; Create escrow agreement (simplified version)
(define-public (create-escrow (provider principal)
                              (total-amount uint)
                              (surgery-type (string-ascii 100)))
  (let (
    (escrow-id (+ (var-get escrow-counter) u1))
    (patient tx-sender)
  )
    (begin
      ;; Validate provider is registered and verified
      (asserts! (is-provider-verified provider) ERR_PROVIDER_NOT_REGISTERED)
      
      ;; Validate amount
      (asserts! (> total-amount u0) ERR_INVALID_AMOUNT)
      
      ;; Create escrow
      (map-set escrows
        { escrow-id: escrow-id }
        {
          patient: patient,
          provider: provider,
          total-amount: total-amount,
          deposited-amount: u0,
          released-amount: u0,
          milestone-count: u5, ;; Standard 5 milestones
          current-milestone: u0,
          status: STATUS_CREATED,
          created-at: stacks-block-height,
          surgery-type: surgery-type,
          dispute-raised-at: none
        }
      )
      
      ;; Create standard milestones (10%, 15%, 50%, 15%, 10%)
      (map-set escrow-milestones { escrow-id: escrow-id, milestone-id: u1 }
               { description: "Pre-operative consultation", percentage: u10, amount: (/ total-amount u10), 
                 completed: false, verified: false, completed-at: none, verifier: none })
      (map-set escrow-milestones { escrow-id: escrow-id, milestone-id: u2 }
               { description: "Surgery preparation", percentage: u15, amount: (/ (* total-amount u15) u100), 
                 completed: false, verified: false, completed-at: none, verifier: none })
      (map-set escrow-milestones { escrow-id: escrow-id, milestone-id: u3 }
               { description: "Primary procedure", percentage: u50, amount: (/ total-amount u2), 
                 completed: false, verified: false, completed-at: none, verifier: none })
      (map-set escrow-milestones { escrow-id: escrow-id, milestone-id: u4 }
               { description: "Post-operative care", percentage: u15, amount: (/ (* total-amount u15) u100), 
                 completed: false, verified: false, completed-at: none, verifier: none })
      (map-set escrow-milestones { escrow-id: escrow-id, milestone-id: u5 }
               { description: "Recovery monitoring", percentage: u10, amount: (/ total-amount u10), 
                 completed: false, verified: false, completed-at: none, verifier: none })
      
      ;; Update counter
      (var-set escrow-counter escrow-id)
      
      (ok escrow-id)
    )
  )
)

;; Deposit funds into escrow
(define-public (deposit-funds (escrow-id uint) (amount uint))
  (let (
    (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR_ESCROW_NOT_FOUND))
  )
    (begin
      ;; Validate caller is patient
      (asserts! (is-eq tx-sender (get patient escrow-data)) ERR_NOT_AUTHORIZED)
      
      ;; Validate escrow status
      (asserts! (is-eq (get status escrow-data) STATUS_CREATED) ERR_INVALID_STATUS)
      
      ;; Validate amount
      (asserts! (> amount u0) ERR_INVALID_AMOUNT)
      (asserts! (<= (+ (get deposited-amount escrow-data) amount) 
                    (get total-amount escrow-data)) ERR_INVALID_AMOUNT)
      
      ;; Transfer STX to contract
      (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
      
      ;; Update escrow
      (let ((new-deposited (+ (get deposited-amount escrow-data) amount)))
        (map-set escrows
          { escrow-id: escrow-id }
          (merge escrow-data 
                 { deposited-amount: new-deposited,
                   status: (if (is-eq new-deposited (get total-amount escrow-data))
                             STATUS_FUNDED
                             STATUS_CREATED) })
        )
      )
      
      (ok amount)
    )
  )
)

;; Complete milestone (called by provider)
(define-public (complete-milestone (escrow-id uint) (milestone-id uint))
  (let (
    (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR_ESCROW_NOT_FOUND))
    (milestone-data (unwrap! (map-get? escrow-milestones 
                                      { escrow-id: escrow-id, milestone-id: milestone-id })
                             ERR_MILESTONE_NOT_COMPLETED))
  )
    (begin
      ;; Validate caller is provider
      (asserts! (is-eq tx-sender (get provider escrow-data)) ERR_NOT_AUTHORIZED)
      
      ;; Validate escrow is funded and in progress or can start
      (asserts! (or (is-eq (get status escrow-data) STATUS_FUNDED)
                    (is-eq (get status escrow-data) STATUS_IN_PROGRESS)) ERR_NOT_FUNDED)
      
      ;; Validate milestone not already completed
      (asserts! (not (get completed milestone-data)) ERR_ALREADY_COMPLETED)
      
      ;; Mark milestone as completed
      (map-set escrow-milestones
        { escrow-id: escrow-id, milestone-id: milestone-id }
        (merge milestone-data 
               { completed: true,
                 completed-at: (some stacks-block-height) })
      )
      
      ;; Update escrow status to in-progress if this is first milestone
      (if (is-eq (get status escrow-data) STATUS_FUNDED)
        (map-set escrows
          { escrow-id: escrow-id }
          (merge escrow-data { status: STATUS_IN_PROGRESS }))
        true
      )
      
      (ok milestone-id)
    )
  )
)

;; Verify and release milestone payment (can be called by patient or contract owner)
(define-public (verify-and-release-payment (escrow-id uint) (milestone-id uint))
  (let (
    (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR_ESCROW_NOT_FOUND))
    (milestone-data (unwrap! (map-get? escrow-milestones 
                                      { escrow-id: escrow-id, milestone-id: milestone-id })
                             ERR_MILESTONE_NOT_COMPLETED))
  )
    (begin
      ;; Validate caller is patient or contract owner
      (asserts! (or (is-eq tx-sender (get patient escrow-data))
                    (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
      
      ;; Validate milestone is completed but not verified
      (asserts! (get completed milestone-data) ERR_MILESTONE_NOT_COMPLETED)
      (asserts! (not (get verified milestone-data)) ERR_ALREADY_COMPLETED)
      
      ;; Validate no active dispute
      (asserts! (not (is-eq (get status escrow-data) STATUS_DISPUTED)) ERR_DISPUTE_ACTIVE)
      
      ;; Transfer payment to provider
      (let ((payment-amount (get amount milestone-data)))
        (try! (as-contract (stx-transfer? payment-amount tx-sender (get provider escrow-data))))
        
        ;; Mark milestone as verified
        (map-set escrow-milestones
          { escrow-id: escrow-id, milestone-id: milestone-id }
          (merge milestone-data 
                 { verified: true,
                   verifier: (some tx-sender) })
        )
        
        ;; Update escrow released amount
        (let (
          (new-released (+ (get released-amount escrow-data) payment-amount))
          (all-milestones-completed (is-all-milestones-verified escrow-id (get milestone-count escrow-data)))
        )
          (map-set escrows
            { escrow-id: escrow-id }
            (merge escrow-data 
                   { released-amount: new-released,
                     current-milestone: milestone-id,
                     status: (if all-milestones-completed STATUS_COMPLETED (get status escrow-data)) })
          )
        )
        
        (ok payment-amount)
      )
    )
  )
)

;; Check if all milestones are verified (simplified for standard 5 milestones)
(define-private (is-all-milestones-verified (escrow-id uint) (milestone-count uint))
  (let (
    (m1 (default-to false (get verified (map-get? escrow-milestones { escrow-id: escrow-id, milestone-id: u1 }))))
    (m2 (default-to false (get verified (map-get? escrow-milestones { escrow-id: escrow-id, milestone-id: u2 }))))
    (m3 (default-to false (get verified (map-get? escrow-milestones { escrow-id: escrow-id, milestone-id: u3 }))))
    (m4 (default-to false (get verified (map-get? escrow-milestones { escrow-id: escrow-id, milestone-id: u4 }))))
    (m5 (default-to false (get verified (map-get? escrow-milestones { escrow-id: escrow-id, milestone-id: u5 }))))
  )
    (and m1 m2 m3 m4 m5)
  )
)

;; Raise dispute
(define-public (raise-dispute (escrow-id uint) (reason (string-ascii 500)))
  (let (
    (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR_ESCROW_NOT_FOUND))
  )
    (begin
      ;; Validate caller is patient or provider
      (asserts! (or (is-eq tx-sender (get patient escrow-data))
                    (is-eq tx-sender (get provider escrow-data))) ERR_NOT_AUTHORIZED)
      
      ;; Validate escrow is not already disputed or completed
      (asserts! (not (is-eq (get status escrow-data) STATUS_DISPUTED)) ERR_DISPUTE_ACTIVE)
      (asserts! (not (is-eq (get status escrow-data) STATUS_COMPLETED)) ERR_ALREADY_COMPLETED)
      
      ;; Update escrow status
      (map-set escrows
        { escrow-id: escrow-id }
        (merge escrow-data 
               { status: STATUS_DISPUTED,
                 dispute-raised-at: (some stacks-block-height) })
      )
      
      (ok true)
    )
  )
)

;; Resolve dispute (contract owner only)
(define-public (resolve-dispute (escrow-id uint) (refund-percentage uint))
  (let (
    (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR_ESCROW_NOT_FOUND))
  )
    (begin
      ;; Only contract owner can resolve disputes
      (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
      
      ;; Validate escrow is disputed
      (asserts! (is-eq (get status escrow-data) STATUS_DISPUTED) ERR_INVALID_STATUS)
      
      ;; Validate refund percentage
      (asserts! (<= refund-percentage u100) ERR_INVALID_AMOUNT)
      
      ;; Calculate refund and remaining amounts
      (let (
        (remaining-funds (- (get deposited-amount escrow-data) (get released-amount escrow-data)))
        (refund-amount (/ (* remaining-funds refund-percentage) u100))
        (provider-amount (- remaining-funds refund-amount))
      )
        ;; Transfer refund to patient if any
        (if (> refund-amount u0)
          (try! (as-contract (stx-transfer? refund-amount tx-sender (get patient escrow-data))))
          true
        )
        
        ;; Transfer remaining to provider if any
        (if (> provider-amount u0)
          (try! (as-contract (stx-transfer? provider-amount tx-sender (get provider escrow-data))))
          true
        )
        
        ;; Update escrow status
        (map-set escrows
          { escrow-id: escrow-id }
          (merge escrow-data 
                 { status: (if (> refund-amount u0) STATUS_REFUNDED STATUS_COMPLETED),
                   released-amount: (+ (get released-amount escrow-data) provider-amount) })
        )
        
        (ok { refund-amount: refund-amount, provider-amount: provider-amount })
      )
    )
  )
)

;; Read-only functions
(define-read-only (get-escrow-details (escrow-id uint))
  (map-get? escrows { escrow-id: escrow-id })
)

(define-read-only (get-milestone-details (escrow-id uint) (milestone-id uint))
  (map-get? escrow-milestones { escrow-id: escrow-id, milestone-id: milestone-id })
)

(define-read-only (get-provider-details (provider principal))
  (map-get? providers { provider: provider })
)

(define-read-only (get-escrow-count)
  (var-get escrow-counter)
)

(define-read-only (is-provider-verified (provider principal))
  (match (map-get? providers { provider: provider })
    provider-data (get verified provider-data)
    false
  )
)

;; title: surgery-escrow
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

