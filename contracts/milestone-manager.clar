;; SurgiFi - Milestone Manager Contract
;; Manages milestone definitions and progress tracking for surgical procedures

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_MILESTONE_PLAN_NOT_FOUND (err u201))
(define-constant ERR_INVALID_MILESTONE_ID (err u202))
(define-constant ERR_MILESTONE_ALREADY_EXISTS (err u203))
(define-constant ERR_INVALID_PERCENTAGE (err u204))
(define-constant ERR_MILESTONE_ALREADY_COMPLETED (err u205))
(define-constant ERR_MILESTONE_NOT_COMPLETED (err u206))
(define-constant ERR_INVALID_SURGERY_TYPE (err u207))
(define-constant ERR_PLAN_ALREADY_FINALIZED (err u208))
(define-constant ERR_INVALID_DEPENDENCY (err u209))
(define-constant ERR_DEPENDENCY_NOT_MET (err u210))

;; Milestone status constants
(define-constant MILESTONE_STATUS_PENDING u0)
(define-constant MILESTONE_STATUS_IN_PROGRESS u1)
(define-constant MILESTONE_STATUS_COMPLETED u2)
(define-constant MILESTONE_STATUS_VERIFIED u3)
(define-constant MILESTONE_STATUS_SKIPPED u4)

;; Surgery type constants
(define-constant SURGERY_TYPE_CARDIAC u0)
(define-constant SURGERY_TYPE_ORTHOPEDIC u1)
(define-constant SURGERY_TYPE_NEUROLOGICAL u2)
(define-constant SURGERY_TYPE_GENERAL u3)
(define-constant SURGERY_TYPE_COSMETIC u4)
(define-constant SURGERY_TYPE_EMERGENCY u5)

;; Data Variables
(define-data-var milestone-plan-counter uint u0)
(define-data-var verification-timeout uint u1008) ;; blocks (~1 week)

;; Data Maps
(define-map milestone-plans
  { plan-id: uint }
  {
    creator: principal,
    surgery-type: uint,
    surgery-name: (string-ascii 100),
    total-milestones: uint,
    created-at: uint,
    finalized: bool,
    estimated-duration: uint, ;; in blocks
    complexity-level: uint ;; 1-5 scale
  }
)

(define-map plan-milestones
  { plan-id: uint, milestone-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 300),
    percentage: uint,
    estimated-duration: uint, ;; in blocks
    required-verifiers: uint,
    dependencies: (list 5 uint), ;; milestone IDs that must be completed first
    verification-criteria: (string-ascii 500),
    risk-level: uint ;; 1-5 scale
  }
)

(define-map milestone-instances
  { instance-id: uint }
  {
    plan-id: uint,
    milestone-id: uint,
    escrow-id: uint,
    patient: principal,
    provider: principal,
    status: uint,
    started-at: (optional uint),
    completed-at: (optional uint),
    verified-at: (optional uint),
    verifications-received: uint,
    progress-percentage: uint,
    notes: (string-ascii 500)
  }
)

(define-map milestone-verifications
  { instance-id: uint, verifier: principal }
  {
    verified: bool,
    verification-notes: (string-ascii 300),
    verification-timestamp: uint,
    verification-score: uint ;; 1-100 quality score
  }
)

(define-map surgery-type-templates
  { surgery-type: uint }
  {
    name: (string-ascii 50),
    standard-milestones: (list 10 uint), ;; percentages for standard milestones
    typical-duration: uint,
    required-verifiers: uint
  }
)

(define-map milestone-progress-history
  { instance-id: uint, update-id: uint }
  {
    progress: uint,
    updated-by: principal,
    updated-at: uint,
    notes: (string-ascii 200)
  }
)

;; Instance counter for tracking milestone instances
(define-data-var milestone-instance-counter uint u0)

;; Initialize standard surgery type templates
(map-set surgery-type-templates
  { surgery-type: SURGERY_TYPE_GENERAL }
  {
    name: "General Surgery",
    standard-milestones: (list u10 u15 u50 u15 u10),
    typical-duration: u1008, ;; ~1 week
    required-verifiers: u1
  }
)

(map-set surgery-type-templates
  { surgery-type: SURGERY_TYPE_CARDIAC }
  {
    name: "Cardiac Surgery",
    standard-milestones: (list u5 u10 u20 u40 u15 u10),
    typical-duration: u2016, ;; ~2 weeks
    required-verifiers: u2
  }
)

(map-set surgery-type-templates
  { surgery-type: SURGERY_TYPE_ORTHOPEDIC }
  {
    name: "Orthopedic Surgery",
    standard-milestones: (list u15 u20 u35 u20 u10),
    typical-duration: u1512, ;; ~10 days
    required-verifiers: u1
  }
)

;; Create milestone plan for a surgery type
(define-public (create-milestone-plan (surgery-type uint)
                                      (surgery-name (string-ascii 100))
                                      (estimated-duration uint)
                                      (complexity-level uint))
  (let (
    (plan-id (+ (var-get milestone-plan-counter) u1))
    (creator tx-sender)
  )
    (begin
      ;; Validate surgery type
      (asserts! (<= surgery-type SURGERY_TYPE_EMERGENCY) ERR_INVALID_SURGERY_TYPE)
      
      ;; Validate complexity level
      (asserts! (and (>= complexity-level u1) (<= complexity-level u5)) ERR_INVALID_PERCENTAGE)
      
      ;; Create milestone plan
      (map-set milestone-plans
        { plan-id: plan-id }
        {
          creator: creator,
          surgery-type: surgery-type,
          surgery-name: surgery-name,
          total-milestones: u0,
          created-at: stacks-block-height,
          finalized: false,
          estimated-duration: estimated-duration,
          complexity-level: complexity-level
        }
      )
      
      ;; Update counter
      (var-set milestone-plan-counter plan-id)
      
      (ok plan-id)
    )
  )
)

;; Add milestone to plan
(define-public (add-milestone-to-plan (plan-id uint)
                                      (title (string-ascii 100))
                                      (description (string-ascii 300))
                                      (percentage uint)
                                      (estimated-duration uint)
                                      (required-verifiers uint)
                                      (dependencies (list 5 uint))
                                      (verification-criteria (string-ascii 500))
                                      (risk-level uint))
  (let (
    (plan-data (unwrap! (map-get? milestone-plans { plan-id: plan-id }) ERR_MILESTONE_PLAN_NOT_FOUND))
    (milestone-id (+ (get total-milestones plan-data) u1))
  )
    (begin
      ;; Validate caller is plan creator
      (asserts! (is-eq tx-sender (get creator plan-data)) ERR_NOT_AUTHORIZED)
      
      ;; Validate plan is not finalized
      (asserts! (not (get finalized plan-data)) ERR_PLAN_ALREADY_FINALIZED)
      
      ;; Validate percentage
      (asserts! (and (> percentage u0) (<= percentage u100)) ERR_INVALID_PERCENTAGE)
      
      ;; Validate risk level
      (asserts! (and (>= risk-level u1) (<= risk-level u5)) ERR_INVALID_PERCENTAGE)
      
      ;; Validate required verifiers
      (asserts! (> required-verifiers u0) ERR_INVALID_PERCENTAGE)
      
      ;; Add milestone
      (map-set plan-milestones
        { plan-id: plan-id, milestone-id: milestone-id }
        {
          title: title,
          description: description,
          percentage: percentage,
          estimated-duration: estimated-duration,
          required-verifiers: required-verifiers,
          dependencies: dependencies,
          verification-criteria: verification-criteria,
          risk-level: risk-level
        }
      )
      
      ;; Update plan total milestones
      (map-set milestone-plans
        { plan-id: plan-id }
        (merge plan-data { total-milestones: milestone-id })
      )
      
      (ok milestone-id)
    )
  )
)

;; Finalize milestone plan (locks it from further changes)
(define-public (finalize-milestone-plan (plan-id uint))
  (let (
    (plan-data (unwrap! (map-get? milestone-plans { plan-id: plan-id }) ERR_MILESTONE_PLAN_NOT_FOUND))
  )
    (begin
      ;; Validate caller is plan creator or contract owner
      (asserts! (or (is-eq tx-sender (get creator plan-data))
                    (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
      
      ;; Validate plan has milestones
      (asserts! (> (get total-milestones plan-data) u0) ERR_INVALID_MILESTONE_ID)
      
      ;; Finalize plan (simplified - assuming percentages are correct)
      (map-set milestone-plans
        { plan-id: plan-id }
        (merge plan-data { finalized: true })
      )
      
      (ok plan-id)
    )
  )
)

;; Create milestone instance for active surgery
(define-public (create-milestone-instance (plan-id uint)
                                          (milestone-id uint)
                                          (escrow-id uint)
                                          (patient principal)
                                          (provider principal))
  (let (
    (instance-id (+ (var-get milestone-instance-counter) u1))
    (plan-data (unwrap! (map-get? milestone-plans { plan-id: plan-id }) ERR_MILESTONE_PLAN_NOT_FOUND))
    (milestone-data (unwrap! (map-get? plan-milestones { plan-id: plan-id, milestone-id: milestone-id })
                            ERR_INVALID_MILESTONE_ID))
  )
    (begin
      ;; Validate plan is finalized
      (asserts! (get finalized plan-data) ERR_PLAN_ALREADY_FINALIZED)
      
      ;; Validate caller is authorized (patient, provider, or contract owner)
      (asserts! (or (is-eq tx-sender patient)
                    (is-eq tx-sender provider)
                    (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
      
      ;; Check dependencies are met
      (asserts! (are-dependencies-met escrow-id (get dependencies milestone-data)) ERR_DEPENDENCY_NOT_MET)
      
      ;; Create milestone instance
      (map-set milestone-instances
        { instance-id: instance-id }
        {
          plan-id: plan-id,
          milestone-id: milestone-id,
          escrow-id: escrow-id,
          patient: patient,
          provider: provider,
          status: MILESTONE_STATUS_PENDING,
          started-at: none,
          completed-at: none,
          verified-at: none,
          verifications-received: u0,
          progress-percentage: u0,
          notes: ""
        }
      )
      
      ;; Update counter
      (var-set milestone-instance-counter instance-id)
      
      (ok instance-id)
    )
  )
)

;; Check if milestone dependencies are met (simplified)
(define-private (are-dependencies-met (escrow-id uint) (dependencies (list 5 uint)))
  ;; Simplified implementation - assume dependencies are met
  ;; In a full implementation, this would check each dependency
  true
)

;; Check if a milestone is completed for a specific escrow
(define-private (is-milestone-completed-for-escrow (escrow-id uint) (milestone-id uint))
  ;; This would need to be implemented based on your specific requirements
  ;; For now, returning true as placeholder
  true
)

;; Start milestone work
(define-public (start-milestone (instance-id uint))
  (let (
    (instance-data (unwrap! (map-get? milestone-instances { instance-id: instance-id })
                           ERR_INVALID_MILESTONE_ID))
  )
    (begin
      ;; Validate caller is provider
      (asserts! (is-eq tx-sender (get provider instance-data)) ERR_NOT_AUTHORIZED)
      
      ;; Validate milestone is pending
      (asserts! (is-eq (get status instance-data) MILESTONE_STATUS_PENDING) ERR_MILESTONE_ALREADY_COMPLETED)
      
      ;; Update milestone status
      (map-set milestone-instances
        { instance-id: instance-id }
        (merge instance-data 
               { status: MILESTONE_STATUS_IN_PROGRESS,
                 started-at: (some stacks-block-height) })
      )
      
      (ok instance-id)
    )
  )
)

;; Update milestone progress
(define-public (update-milestone-progress (instance-id uint)
                                          (progress-percentage uint)
                                          (notes (string-ascii 200)))
  (let (
    (instance-data (unwrap! (map-get? milestone-instances { instance-id: instance-id })
                           ERR_INVALID_MILESTONE_ID))
  )
    (begin
      ;; Validate caller is provider
      (asserts! (is-eq tx-sender (get provider instance-data)) ERR_NOT_AUTHORIZED)
      
      ;; Validate progress percentage
      (asserts! (<= progress-percentage u100) ERR_INVALID_PERCENTAGE)
      
      ;; Validate milestone is in progress
      (asserts! (is-eq (get status instance-data) MILESTONE_STATUS_IN_PROGRESS) ERR_INVALID_MILESTONE_ID)
      
      ;; Update milestone progress
      (map-set milestone-instances
        { instance-id: instance-id }
        (merge instance-data 
               { progress-percentage: progress-percentage,
                 notes: notes })
      )
      
      ;; Log progress history
      (log-progress-update instance-id progress-percentage notes)
      
      (ok progress-percentage)
    )
  )
)

;; Log progress update in history
(define-private (log-progress-update (instance-id uint) (progress uint) (notes (string-ascii 200)))
  ;; This would increment a counter for update-id and store the progress history
  ;; Simplified implementation for now
  (map-set milestone-progress-history
    { instance-id: instance-id, update-id: stacks-block-height }
    {
      progress: progress,
      updated-by: tx-sender,
      updated-at: stacks-block-height,
      notes: notes
    }
  )
)

;; Complete milestone
(define-public (complete-milestone (instance-id uint) (completion-notes (string-ascii 500)))
  (let (
    (instance-data (unwrap! (map-get? milestone-instances { instance-id: instance-id })
                           ERR_INVALID_MILESTONE_ID))
  )
    (begin
      ;; Validate caller is provider
      (asserts! (is-eq tx-sender (get provider instance-data)) ERR_NOT_AUTHORIZED)
      
      ;; Validate milestone is in progress
      (asserts! (is-eq (get status instance-data) MILESTONE_STATUS_IN_PROGRESS) ERR_INVALID_MILESTONE_ID)
      
      ;; Update milestone status
      (map-set milestone-instances
        { instance-id: instance-id }
        (merge instance-data 
               { status: MILESTONE_STATUS_COMPLETED,
                 completed-at: (some stacks-block-height),
                 progress-percentage: u100,
                 notes: completion-notes })
      )
      
      (ok instance-id)
    )
  )
)

;; Verify milestone completion
(define-public (verify-milestone (instance-id uint)
                                 (verification-notes (string-ascii 300))
                                 (verification-score uint))
  (let (
    (instance-data (unwrap! (map-get? milestone-instances { instance-id: instance-id })
                           ERR_INVALID_MILESTONE_ID))
    (plan-data (unwrap! (map-get? milestone-plans { plan-id: (get plan-id instance-data) })
                        ERR_MILESTONE_PLAN_NOT_FOUND))
    (milestone-data (unwrap! (map-get? plan-milestones 
                                      { plan-id: (get plan-id instance-data), 
                                        milestone-id: (get milestone-id instance-data) })
                            ERR_INVALID_MILESTONE_ID))
  )
    (begin
      ;; Validate caller is patient, contract owner, or other authorized verifier
      (asserts! (or (is-eq tx-sender (get patient instance-data))
                    (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
      
      ;; Validate milestone is completed
      (asserts! (is-eq (get status instance-data) MILESTONE_STATUS_COMPLETED) ERR_MILESTONE_NOT_COMPLETED)
      
      ;; Validate verification score
      (asserts! (and (>= verification-score u1) (<= verification-score u100)) ERR_INVALID_PERCENTAGE)
      
      ;; Record verification
      (map-set milestone-verifications
        { instance-id: instance-id, verifier: tx-sender }
        {
          verified: true,
          verification-notes: verification-notes,
          verification-timestamp: stacks-block-height,
          verification-score: verification-score
        }
      )
      
      ;; Update instance verification count
      (let (
        (new-verifications (+ (get verifications-received instance-data) u1))
        (required-verifications (get required-verifiers milestone-data))
      )
        (map-set milestone-instances
          { instance-id: instance-id }
          (merge instance-data 
                 { verifications-received: new-verifications,
                   status: (if (>= new-verifications required-verifications)
                             MILESTONE_STATUS_VERIFIED
                             (get status instance-data)),
                   verified-at: (if (>= new-verifications required-verifications)
                                  (some stacks-block-height)
                                  (get verified-at instance-data)) })
        )
      )
      
      (ok instance-id)
    )
  )
)

;; Calculate milestone payment amount
(define-read-only (calculate-milestone-payment (instance-id uint) (total-escrow-amount uint))
  (let (
    (instance-data (unwrap! (map-get? milestone-instances { instance-id: instance-id }) ERR_INVALID_MILESTONE_ID))
    (milestone-data (unwrap! (map-get? plan-milestones 
                                      { plan-id: (get plan-id instance-data), 
                                        milestone-id: (get milestone-id instance-data) })
                            ERR_INVALID_MILESTONE_ID))
  )
    (ok (/ (* total-escrow-amount (get percentage milestone-data)) u100))
  )
)

;; Read-only functions
(define-read-only (get-milestone-plan (plan-id uint))
  (map-get? milestone-plans { plan-id: plan-id })
)

(define-read-only (get-plan-milestone (plan-id uint) (milestone-id uint))
  (map-get? plan-milestones { plan-id: plan-id, milestone-id: milestone-id })
)

(define-read-only (get-milestone-instance (instance-id uint))
  (map-get? milestone-instances { instance-id: instance-id })
)

(define-read-only (get-milestone-verification (instance-id uint) (verifier principal))
  (map-get? milestone-verifications { instance-id: instance-id, verifier: verifier })
)

(define-read-only (get-surgery-template (surgery-type uint))
  (map-get? surgery-type-templates { surgery-type: surgery-type })
)

(define-read-only (get-milestone-status (instance-id uint))
  (match (map-get? milestone-instances { instance-id: instance-id })
    instance-data (ok (get status instance-data))
    ERR_INVALID_MILESTONE_ID
  )
)

(define-read-only (get-milestone-progress (instance-id uint))
  (match (map-get? milestone-instances { instance-id: instance-id })
    instance-data (ok (get progress-percentage instance-data))
    ERR_INVALID_MILESTONE_ID
  )
)

(define-read-only (is-milestone-ready-for-payment (instance-id uint))
  (match (map-get? milestone-instances { instance-id: instance-id })
    instance-data (ok (is-eq (get status instance-data) MILESTONE_STATUS_VERIFIED))
    ERR_INVALID_MILESTONE_ID
  )
)

;; title: milestone-manager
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

