;; TaxChain Tax Distribution Smart Contract
;; Handles tax collection, budget proposals, democratic voting, and fund allocation

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-UNAUTHORIZED (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-INVALID-PROPOSAL (err u104))
(define-constant ERR-ALREADY-VOTED (err u105))
(define-constant ERR-VOTING-CLOSED (err u106))
(define-constant ERR-INSUFFICIENT-FUNDS (err u107))

;; Tax Types
(define-constant TAX-PROPERTY u1)
(define-constant TAX-INCOME u2)
(define-constant TAX-SALES u3)
(define-constant TAX-SPECIAL u4)
(define-constant TAX-EMERGENCY u5)

;; Department Categories
(define-constant DEPT-EDUCATION u1)
(define-constant DEPT-HEALTHCARE u2)
(define-constant DEPT-INFRASTRUCTURE u3)
(define-constant DEPT-PUBLIC-SAFETY u4)
(define-constant DEPT-PARKS-RECREATION u5)
(define-constant DEPT-ADMINISTRATION u6)

;; Proposal Status
(define-constant PROPOSAL-ACTIVE u1)
(define-constant PROPOSAL-APPROVED u2)
(define-constant PROPOSAL-REJECTED u3)
(define-constant PROPOSAL-EXECUTED u4)

;; Data structures
(define-map tax-collections
  { tax-id: uint }
  {
    taxpayer: principal,
    tax-type: uint,
    amount: uint,
    collection-date: uint,
    fiscal-year: uint,
    is-verified: bool
  }
)

(define-map budget-proposals
  { proposal-id: uint }
  {
    proposer: principal,
    department: uint,
    requested-amount: uint,
    description: (string-ascii 500),
    proposal-date: uint,
    voting-deadline: uint,
    votes-for: uint,
    votes-against: uint,
    total-voters: uint,
    status: uint,
    execution-date: (optional uint)
  }
)

(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  {
    vote: bool, ;; true = for, false = against
    voting-power: uint,
    vote-date: uint
  }
)

(define-map department-budgets
  { department: uint, fiscal-year: uint }
  {
    allocated-amount: uint,
    spent-amount: uint,
    reserved-amount: uint,
    last-updated: uint
  }
)

(define-map tax-revenue-stats
  { tax-type: uint, fiscal-year: uint }
  {
    total-collected: uint,
    transaction-count: uint,
    average-payment: uint,
    last-collection: uint
  }
)

(define-map citizen-participation
  { citizen: principal }
  {
    total-taxes-paid: uint,
    proposals-submitted: uint,
    votes-cast: uint,
    participation-score: uint
  }
)

;; Variables
(define-data-var next-tax-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var current-fiscal-year uint u2024)
(define-data-var total-treasury uint u0)
(define-data-var voting-period-blocks uint u1440) ;; ~24 hours
(define-data-var minimum-voting-threshold uint u1000000) ;; 1 STX voting power minimum
(define-data-var proposal-approval-threshold uint u6000) ;; 60% approval required

;; Read-only functions
(define-read-only (get-tax-collection (tax-id uint))
  (map-get? tax-collections { tax-id: tax-id })
)

(define-read-only (get-budget-proposal (proposal-id uint))
  (map-get? budget-proposals { proposal-id: proposal-id })
)

(define-read-only (get-proposal-vote (proposal-id uint) (voter principal))
  (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-department-budget (department uint) (fiscal-year uint))
  (map-get? department-budgets { department: department, fiscal-year: fiscal-year })
)

(define-read-only (get-tax-revenue-stats (tax-type uint) (fiscal-year uint))
  (map-get? tax-revenue-stats { tax-type: tax-type, fiscal-year: fiscal-year })
)

(define-read-only (get-citizen-participation (citizen principal))
  (map-get? citizen-participation { citizen: citizen })
)

(define-read-only (get-total-treasury)
  (var-get total-treasury)
)

(define-read-only (get-current-fiscal-year)
  (var-get current-fiscal-year)
)

(define-read-only (get-next-tax-id)
  (var-get next-tax-id)
)

(define-read-only (get-next-proposal-id)
  (var-get next-proposal-id)
)

(define-read-only (calculate-voting-power (citizen principal))
  (let
    (
      (participation (default-to
        { total-taxes-paid: u0, proposals-submitted: u0, votes-cast: u0, participation-score: u0 }
        (map-get? citizen-participation { citizen: citizen })
      ))
    )
    (+ (get total-taxes-paid participation) (get participation-score participation))
  )
)

(define-read-only (is-proposal-active (proposal-id uint))
  (match (map-get? budget-proposals { proposal-id: proposal-id })
    proposal-data
    (and
      (is-eq (get status proposal-data) PROPOSAL-ACTIVE)
      (< stacks-block-height (get voting-deadline proposal-data))
    )
    false
  )
)

;; Public functions
(define-public (collect-tax (tax-type uint) (amount uint) (fiscal-year uint))
  (let
    (
      (tax-id (var-get next-tax-id))
      (taxpayer tx-sender)
    )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (and (>= tax-type TAX-PROPERTY) (<= tax-type TAX-EMERGENCY)) ERR-INVALID-AMOUNT)
    
    ;; Transfer tax payment to contract
    (try! (stx-transfer? amount taxpayer (as-contract tx-sender)))
    
    ;; Record tax collection
    (map-set tax-collections
      { tax-id: tax-id }
      {
        taxpayer: taxpayer,
        tax-type: tax-type,
        amount: amount,
        collection-date: stacks-block-height,
        fiscal-year: fiscal-year,
        is-verified: true
      }
    )
    
    ;; Update treasury
    (var-set total-treasury (+ (var-get total-treasury) amount))
    
    ;; Update tax revenue statistics
    (let
      (
        (current-stats (default-to
          { total-collected: u0, transaction-count: u0, average-payment: u0, last-collection: u0 }
          (map-get? tax-revenue-stats { tax-type: tax-type, fiscal-year: fiscal-year })
        ))
        (new-total (+ (get total-collected current-stats) amount))
        (new-count (+ (get transaction-count current-stats) u1))
      )
      (map-set tax-revenue-stats
        { tax-type: tax-type, fiscal-year: fiscal-year }
        {
          total-collected: new-total,
          transaction-count: new-count,
          average-payment: (/ new-total new-count),
          last-collection: stacks-block-height
        }
      )
    )
    
    ;; Update citizen participation
    (let
      (
        (current-participation (default-to
          { total-taxes-paid: u0, proposals-submitted: u0, votes-cast: u0, participation-score: u0 }
          (map-get? citizen-participation { citizen: taxpayer })
        ))
      )
      (map-set citizen-participation
        { citizen: taxpayer }
        (merge current-participation
          { total-taxes-paid: (+ (get total-taxes-paid current-participation) amount) }
        )
      )
    )
    
    ;; Increment tax ID
    (var-set next-tax-id (+ tax-id u1))
    
    (ok tax-id)
  )
)

(define-public (create-budget-proposal
  (department uint)
  (requested-amount uint)
  (description (string-ascii 500))
)
  (let
    (
      (proposal-id (var-get next-proposal-id))
      (proposer tx-sender)
      (deadline (+ stacks-block-height (var-get voting-period-blocks)))
    )
    (asserts! (> requested-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (and (>= department DEPT-EDUCATION) (<= department DEPT-ADMINISTRATION)) ERR-INVALID-PROPOSAL)
    (asserts! (<= requested-amount (var-get total-treasury)) ERR-INSUFFICIENT-FUNDS)
    
    ;; Create budget proposal
    (map-set budget-proposals
      { proposal-id: proposal-id }
      {
        proposer: proposer,
        department: department,
        requested-amount: requested-amount,
        description: description,
        proposal-date: stacks-block-height,
        voting-deadline: deadline,
        votes-for: u0,
        votes-against: u0,
        total-voters: u0,
        status: PROPOSAL-ACTIVE,
        execution-date: none
      }
    )
    
    ;; Update citizen participation
    (let
      (
        (current-participation (default-to
          { total-taxes-paid: u0, proposals-submitted: u0, votes-cast: u0, participation-score: u0 }
          (map-get? citizen-participation { citizen: proposer })
        ))
      )
      (map-set citizen-participation
        { citizen: proposer }
        (merge current-participation
          {
            proposals-submitted: (+ (get proposals-submitted current-participation) u1),
            participation-score: (+ (get participation-score current-participation) u100)
          }
        )
      )
    )
    
    ;; Increment proposal ID
    (var-set next-proposal-id (+ proposal-id u1))
    
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal (proposal-id uint) (vote bool))
  (let
    (
      (voter tx-sender)
      (voting-power (calculate-voting-power voter))
      (proposal-data (unwrap! (map-get? budget-proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
    )
    (asserts! (is-proposal-active proposal-id) ERR-VOTING-CLOSED)
    (asserts! (>= voting-power (var-get minimum-voting-threshold)) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })) ERR-ALREADY-VOTED)
    
    ;; Record vote
    (map-set proposal-votes
      { proposal-id: proposal-id, voter: voter }
      {
        vote: vote,
        voting-power: voting-power,
        vote-date: stacks-block-height
      }
    )
    
    ;; Update proposal vote counts
    (map-set budget-proposals
      { proposal-id: proposal-id }
      (merge proposal-data
        {
          votes-for: (if vote (+ (get votes-for proposal-data) voting-power) (get votes-for proposal-data)),
          votes-against: (if vote (get votes-against proposal-data) (+ (get votes-against proposal-data) voting-power)),
          total-voters: (+ (get total-voters proposal-data) u1)
        }
      )
    )
    
    ;; Update citizen participation
    (let
      (
        (current-participation (default-to
          { total-taxes-paid: u0, proposals-submitted: u0, votes-cast: u0, participation-score: u0 }
          (map-get? citizen-participation { citizen: voter })
        ))
      )
      (map-set citizen-participation
        { citizen: voter }
        (merge current-participation
          {
            votes-cast: (+ (get votes-cast current-participation) u1),
            participation-score: (+ (get participation-score current-participation) u50)
          }
        )
      )
    )
    
    (ok true)
  )
)

(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal-data (unwrap! (map-get? budget-proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
      (total-votes (+ (get votes-for proposal-data) (get votes-against proposal-data)))
      (approval-percentage (if (> total-votes u0) (/ (* (get votes-for proposal-data) u10000) total-votes) u0))
    )
    (asserts! (not (is-proposal-active proposal-id)) ERR-VOTING-CLOSED)
    (asserts! (is-eq (get status proposal-data) PROPOSAL-ACTIVE) ERR-INVALID-PROPOSAL)
    
    ;; Determine proposal outcome
    (let
      (
        (new-status (if (>= approval-percentage (var-get proposal-approval-threshold))
          PROPOSAL-APPROVED
          PROPOSAL-REJECTED
        ))
      )
      (map-set budget-proposals
        { proposal-id: proposal-id }
        (merge proposal-data { status: new-status })
      )
      
      (ok (is-eq new-status PROPOSAL-APPROVED))
    )
  )
)

(define-public (allocate-funds (proposal-id uint))
  (let
    (
      (proposal-data (unwrap! (map-get? budget-proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
      (department (get department proposal-data))
      (amount (get requested-amount proposal-data))
      (fiscal-year (var-get current-fiscal-year))
    )
    (asserts! (is-eq (get status proposal-data) PROPOSAL-APPROVED) ERR-INVALID-PROPOSAL)
    (asserts! (>= (var-get total-treasury) amount) ERR-INSUFFICIENT-FUNDS)
    
    ;; Update department budget
    (let
      (
        (current-budget (default-to
          { allocated-amount: u0, spent-amount: u0, reserved-amount: u0, last-updated: u0 }
          (map-get? department-budgets { department: department, fiscal-year: fiscal-year })
        ))
      )
      (map-set department-budgets
        { department: department, fiscal-year: fiscal-year }
        {
          allocated-amount: (+ (get allocated-amount current-budget) amount),
          spent-amount: (get spent-amount current-budget),
          reserved-amount: (+ (get reserved-amount current-budget) amount),
          last-updated: stacks-block-height
        }
      )
    )
    
    ;; Update treasury
    (var-set total-treasury (- (var-get total-treasury) amount))
    
    ;; Mark proposal as executed
    (map-set budget-proposals
      { proposal-id: proposal-id }
      (merge proposal-data
        {
          status: PROPOSAL-EXECUTED,
          execution-date: (some stacks-block-height)
        }
      )
    )
    
    (ok true)
  )
)

;; Administrative functions
(define-public (set-fiscal-year (new-year uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (var-set current-fiscal-year new-year)
    (ok true)
  )
)

(define-public (set-voting-parameters (period-blocks uint) (threshold uint) (approval-threshold uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (var-set voting-period-blocks period-blocks)
    (var-set minimum-voting-threshold threshold)
    (var-set proposal-approval-threshold approval-threshold)
    (ok true)
  )
)

;; title: tax-distribution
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

