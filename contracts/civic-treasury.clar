;; TaxChain Civic Treasury Smart Contract
;; Handles treasury management, expenditure tracking, audit trails, and emergency funds

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-UNAUTHORIZED (err u202))
(define-constant ERR-INVALID-AMOUNT (err u203))
(define-constant ERR-INSUFFICIENT-BUDGET (err u204))
(define-constant ERR-ALREADY-APPROVED (err u205))
(define-constant ERR-EXPENDITURE-LIMIT (err u206))
(define-constant ERR-EMERGENCY-ONLY (err u207))

;; Department Categories (matching tax-distribution contract)
(define-constant DEPT-EDUCATION u1)
(define-constant DEPT-HEALTHCARE u2)
(define-constant DEPT-INFRASTRUCTURE u3)
(define-constant DEPT-PUBLIC-SAFETY u4)
(define-constant DEPT-PARKS-RECREATION u5)
(define-constant DEPT-ADMINISTRATION u6)

;; Expenditure Status
(define-constant EXPENDITURE-PENDING u1)
(define-constant EXPENDITURE-APPROVED u2)
(define-constant EXPENDITURE-EXECUTED u3)
(define-constant EXPENDITURE-REJECTED u4)

;; Emergency Levels
(define-constant EMERGENCY-LOW u1)
(define-constant EMERGENCY-MEDIUM u2)
(define-constant EMERGENCY-HIGH u3)
(define-constant EMERGENCY-CRITICAL u4)

;; Data structures
(define-map expenditure-requests
  { expenditure-id: uint }
  {
    department: uint,
    requester: principal,
    recipient: principal,
    amount: uint,
    description: (string-ascii 500),
    category: (string-ascii 100),
    request-date: uint,
    approval-date: (optional uint),
    execution-date: (optional uint),
    status: uint,
    approver: (optional principal),
    fiscal-year: uint,
    is-emergency: bool
  }
)

(define-map department-officials
  { department: uint, official: principal }
  {
    role: (string-ascii 50),
    spending-limit: uint,
    appointment-date: uint,
    is-active: bool
  }
)

(define-map emergency-funds
  { fund-id: uint }
  {
    creator: principal,
    purpose: (string-ascii 500),
    allocated-amount: uint,
    spent-amount: uint,
    emergency-level: uint,
    creation-date: uint,
    expiry-date: uint,
    is-active: bool
  }
)

(define-map audit-records
  { audit-id: uint }
  {
    auditor: principal,
    department: uint,
    fiscal-year: uint,
    findings: (string-ascii 1000),
    compliance-score: uint,
    recommendations: (string-ascii 1000),
    audit-date: uint,
    follow-up-required: bool
  }
)

(define-map vendor-payments
  { payment-id: uint }
  {
    vendor: principal,
    department: uint,
    amount: uint,
    service-description: (string-ascii 500),
    contract-reference: (string-ascii 100),
    payment-date: uint,
    fiscal-year: uint,
    is-verified: bool
  }
)

(define-map treasury-metrics
  { metric-key: (string-ascii 30), fiscal-year: uint }
  {
    total-expenditures: uint,
    total-approvals: uint,
    average-approval-time: uint,
    emergency-fund-usage: uint,
    audit-compliance-rate: uint,
    last-updated: uint
  }
)

;; Variables
(define-data-var next-expenditure-id uint u1)
(define-data-var next-emergency-fund-id uint u1)
(define-data-var next-audit-id uint u1)
(define-data-var next-payment-id uint u1)
(define-data-var treasury-balance uint u0)
(define-data-var emergency-fund-total uint u0)
(define-data-var daily-spending-limit uint u10000000000) ;; 10,000 STX daily limit
(define-data-var require-multi-approval bool true)
(define-data-var audit-frequency-blocks uint u52560) ;; ~1 year

;; Read-only functions
(define-read-only (get-expenditure-request (expenditure-id uint))
  (map-get? expenditure-requests { expenditure-id: expenditure-id })
)

(define-read-only (get-department-official (department uint) (official principal))
  (map-get? department-officials { department: department, official: official })
)

(define-read-only (get-emergency-fund (fund-id uint))
  (map-get? emergency-funds { fund-id: fund-id })
)

(define-read-only (get-audit-record (audit-id uint))
  (map-get? audit-records { audit-id: audit-id })
)

(define-read-only (get-vendor-payment (payment-id uint))
  (map-get? vendor-payments { payment-id: payment-id })
)

(define-read-only (get-treasury-metrics (metric-key (string-ascii 30)) (fiscal-year uint))
  (map-get? treasury-metrics { metric-key: metric-key, fiscal-year: fiscal-year })
)

(define-read-only (get-treasury-balance)
  (var-get treasury-balance)
)

(define-read-only (get-emergency-fund-total)
  (var-get emergency-fund-total)
)

(define-read-only (get-daily-spending-limit)
  (var-get daily-spending-limit)
)

(define-read-only (is-department-official (department uint) (official principal))
  (match (map-get? department-officials { department: department, official: official })
    official-data (get is-active official-data)
    false
  )
)

(define-read-only (calculate-available-budget (department uint) (fiscal-year uint))
  ;; This would normally integrate with tax-distribution contract
  ;; For demonstration, we'll use a placeholder calculation
  (let
    (
      (metrics (default-to
        { total-expenditures: u0, total-approvals: u0, average-approval-time: u0, emergency-fund-usage: u0, audit-compliance-rate: u0, last-updated: u0 }
        (map-get? treasury-metrics { metric-key: "department-budget", fiscal-year: fiscal-year })
      ))
    )
    (- (var-get treasury-balance) (get total-expenditures metrics))
  )
)

;; Public functions
(define-public (create-expenditure-request
  (department uint)
  (recipient principal)
  (amount uint)
  (description (string-ascii 500))
  (category (string-ascii 100))
  (fiscal-year uint)
  (is-emergency bool)
)
  (let
    (
      (expenditure-id (var-get next-expenditure-id))
      (requester tx-sender)
    )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (is-department-official department requester) ERR-UNAUTHORIZED)
    (asserts! (<= amount (var-get daily-spending-limit)) ERR-EXPENDITURE-LIMIT)
    
    ;; Create expenditure request
    (map-set expenditure-requests
      { expenditure-id: expenditure-id }
      {
        department: department,
        requester: requester,
        recipient: recipient,
        amount: amount,
        description: description,
        category: category,
        request-date: stacks-block-height,
        approval-date: none,
        execution-date: none,
        status: EXPENDITURE-PENDING,
        approver: none,
        fiscal-year: fiscal-year,
        is-emergency: is-emergency
      }
    )
    
    ;; Increment expenditure ID
    (var-set next-expenditure-id (+ expenditure-id u1))
    
    (ok expenditure-id)
  )
)

(define-public (approve-expenditure (expenditure-id uint))
  (let
    (
      (expenditure-data (unwrap! (map-get? expenditure-requests { expenditure-id: expenditure-id }) ERR-NOT-FOUND))
      (approver tx-sender)
      (department (get department expenditure-data))
    )
    (asserts! (is-eq (get status expenditure-data) EXPENDITURE-PENDING) ERR-ALREADY-APPROVED)
    (asserts! (is-department-official department approver) ERR-UNAUTHORIZED)
    (asserts! (>= (var-get treasury-balance) (get amount expenditure-data)) ERR-INSUFFICIENT-BUDGET)
    
    ;; Update expenditure status
    (map-set expenditure-requests
      { expenditure-id: expenditure-id }
      (merge expenditure-data
        {
          status: EXPENDITURE-APPROVED,
          approver: (some approver),
          approval-date: (some stacks-block-height)
        }
      )
    )
    
    (ok true)
  )
)

(define-public (execute-expenditure (expenditure-id uint))
  (let
    (
      (expenditure-data (unwrap! (map-get? expenditure-requests { expenditure-id: expenditure-id }) ERR-NOT-FOUND))
      (amount (get amount expenditure-data))
      (recipient (get recipient expenditure-data))
    )
    (asserts! (is-eq (get status expenditure-data) EXPENDITURE-APPROVED) ERR-UNAUTHORIZED)
    (asserts! (>= (var-get treasury-balance) amount) ERR-INSUFFICIENT-BUDGET)
    
    ;; Execute payment (in real implementation, this would transfer funds)
    ;; For demonstration purposes, we'll update the treasury balance
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    
    ;; Update expenditure status
    (map-set expenditure-requests
      { expenditure-id: expenditure-id }
      (merge expenditure-data
        {
          status: EXPENDITURE-EXECUTED,
          execution-date: (some stacks-block-height)
        }
      )
    )
    
    ;; Update treasury metrics
    (let
      (
        (current-metrics (default-to
          { total-expenditures: u0, total-approvals: u0, average-approval-time: u0, emergency-fund-usage: u0, audit-compliance-rate: u0, last-updated: u0 }
          (map-get? treasury-metrics { metric-key: "global", fiscal-year: (get fiscal-year expenditure-data) })
        ))
      )
      (map-set treasury-metrics
        { metric-key: "global", fiscal-year: (get fiscal-year expenditure-data) }
        {
          total-expenditures: (+ (get total-expenditures current-metrics) amount),
          total-approvals: (+ (get total-approvals current-metrics) u1),
          average-approval-time: (get average-approval-time current-metrics),
          emergency-fund-usage: (get emergency-fund-usage current-metrics),
          audit-compliance-rate: (get audit-compliance-rate current-metrics),
          last-updated: stacks-block-height
        }
      )
    )
    
    (ok true)
  )
)

(define-public (create-emergency-fund
  (purpose (string-ascii 500))
  (allocated-amount uint)
  (emergency-level uint)
  (duration-blocks uint)
)
  (let
    (
      (fund-id (var-get next-emergency-fund-id))
      (creator tx-sender)
      (expiry-date (+ stacks-block-height duration-blocks))
    )
    (asserts! (is-eq creator CONTRACT-OWNER) ERR-OWNER-ONLY) ;; Only admin can create emergency funds
    (asserts! (> allocated-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (and (>= emergency-level EMERGENCY-LOW) (<= emergency-level EMERGENCY-CRITICAL)) ERR-INVALID-AMOUNT)
    (asserts! (>= (var-get treasury-balance) allocated-amount) ERR-INSUFFICIENT-BUDGET)
    
    ;; Create emergency fund
    (map-set emergency-funds
      { fund-id: fund-id }
      {
        creator: creator,
        purpose: purpose,
        allocated-amount: allocated-amount,
        spent-amount: u0,
        emergency-level: emergency-level,
        creation-date: stacks-block-height,
        expiry-date: expiry-date,
        is-active: true
      }
    )
    
    ;; Update emergency fund total
    (var-set emergency-fund-total (+ (var-get emergency-fund-total) allocated-amount))
    
    ;; Reserve funds from treasury
    (var-set treasury-balance (- (var-get treasury-balance) allocated-amount))
    
    ;; Increment fund ID
    (var-set next-emergency-fund-id (+ fund-id u1))
    
    (ok fund-id)
  )
)

(define-public (use-emergency-fund (fund-id uint) (amount uint) (recipient principal) (justification (string-ascii 500)))
  (let
    (
      (fund-data (unwrap! (map-get? emergency-funds { fund-id: fund-id }) ERR-NOT-FOUND))
      (available-amount (- (get allocated-amount fund-data) (get spent-amount fund-data)))
    )
    (asserts! (get is-active fund-data) ERR-EMERGENCY-ONLY)
    (asserts! (< stacks-block-height (get expiry-date fund-data)) ERR-EMERGENCY-ONLY)
    (asserts! (<= amount available-amount) ERR-INSUFFICIENT-BUDGET)
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY) ;; Emergency use requires admin approval
    
    ;; Update fund usage
    (map-set emergency-funds
      { fund-id: fund-id }
      (merge fund-data
        { spent-amount: (+ (get spent-amount fund-data) amount) }
      )
    )
    
    ;; Execute emergency payment (simplified for demonstration)
    (var-set emergency-fund-total (- (var-get emergency-fund-total) amount))
    
    (ok true)
  )
)

(define-public (conduct-audit
  (department uint)
  (fiscal-year uint)
  (findings (string-ascii 1000))
  (compliance-score uint)
  (recommendations (string-ascii 1000))
)
  (let
    (
      (audit-id (var-get next-audit-id))
      (auditor tx-sender)
    )
    (asserts! (is-eq auditor CONTRACT-OWNER) ERR-OWNER-ONLY) ;; Only admin can conduct audits
    (asserts! (and (>= compliance-score u0) (<= compliance-score u100)) ERR-INVALID-AMOUNT)
    
    ;; Create audit record
    (map-set audit-records
      { audit-id: audit-id }
      {
        auditor: auditor,
        department: department,
        fiscal-year: fiscal-year,
        findings: findings,
        compliance-score: compliance-score,
        recommendations: recommendations,
        audit-date: stacks-block-height,
        follow-up-required: (< compliance-score u80)
      }
    )
    
    ;; Increment audit ID
    (var-set next-audit-id (+ audit-id u1))
    
    (ok audit-id)
  )
)

(define-public (process-vendor-payment
  (vendor principal)
  (department uint)
  (amount uint)
  (service-description (string-ascii 500))
  (contract-reference (string-ascii 100))
  (fiscal-year uint)
)
  (let
    (
      (payment-id (var-get next-payment-id))
    )
    (asserts! (is-department-official department tx-sender) ERR-UNAUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= (var-get treasury-balance) amount) ERR-INSUFFICIENT-BUDGET)
    
    ;; Create vendor payment record
    (map-set vendor-payments
      { payment-id: payment-id }
      {
        vendor: vendor,
        department: department,
        amount: amount,
        service-description: service-description,
        contract-reference: contract-reference,
        payment-date: stacks-block-height,
        fiscal-year: fiscal-year,
        is-verified: true
      }
    )
    
    ;; Execute payment (simplified)
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    
    ;; Increment payment ID
    (var-set next-payment-id (+ payment-id u1))
    
    (ok payment-id)
  )
)

;; Administrative functions
(define-public (appoint-department-official
  (department uint)
  (official principal)
  (role (string-ascii 50))
  (spending-limit uint)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (map-set department-officials
      { department: department, official: official }
      {
        role: role,
        spending-limit: spending-limit,
        appointment-date: stacks-block-height,
        is-active: true
      }
    )
    (ok true)
  )
)

(define-public (set-treasury-balance (new-balance uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (var-set treasury-balance new-balance)
    (ok true)
  )
)

(define-public (update-spending-limits (daily-limit uint) (multi-approval bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (var-set daily-spending-limit daily-limit)
    (var-set require-multi-approval multi-approval)
    (ok true)
  )
)

;; title: civic-treasury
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

