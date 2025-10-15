
;; title: cleanup-cost-distributor
;; version: 1.0
;; summary: Distributes cleanup costs among satellite operators based on orbital debris risk
;; description: Fair cost allocation system for space debris cleanup missions

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u800))
(define-constant ERR-NOT-FOUND (err u801))
(define-constant ERR-INVALID-AMOUNT (err u802))
(define-constant ERR-MISSION-COMPLETE (err u803))
(define-constant ERR-INSUFFICIENT-FUNDS (err u804))
(define-constant ERR-ALREADY-PAID (err u805))

;; Data variables
(define-data-var contract-owner principal tx-sender)
(define-data-var mission-counter uint u0)
(define-data-var total-missions-funded uint u0)
(define-data-var total-cleanup-cost uint u0)

;; Mission status
(define-constant MISSION-PROPOSED u0)
(define-constant MISSION-FUNDED u1)
(define-constant MISSION-ACTIVE u2)
(define-constant MISSION-COMPLETE u3)
(define-constant MISSION-FAILED u4)

;; Risk categories for cost calculation
(define-constant RISK-MINIMAL u1)
(define-constant RISK-LOW u2)
(define-constant RISK-MEDIUM u3)
(define-constant RISK-HIGH u4)
(define-constant RISK-CRITICAL u5)

;; Data maps
(define-map cleanup-missions
    { mission-id: uint }
    {
        debris-targets: (list 20 uint),
        total-cost: uint,
        cost-per-debris: uint,
        target-altitude: uint,
        mission-type: (string-ascii 50),
        cleanup-company: principal,
        proposed-at: uint,
        target-completion: uint,
        status: uint,
        success-rate: uint,
        funds-collected: uint
    }
)

(define-map cost-assessments
    { assessment-id: uint }
    {
        operator: principal,
        mission-id: uint,
        satellites-at-risk: uint,
        risk-factor: uint,
        cost-share: uint,
        debris-contribution-score: uint,
        assessment-date: uint,
        payment-due: uint
    }
)

(define-map operator-contributions
    { operator: principal, mission-id: uint }
    {
        assessed-amount: uint,
        paid-amount: uint,
        risk-score: uint,
        satellites-count: uint,
        orbital-overlap: uint,
        contribution-factor: uint,
        payment-date: uint,
        incentive-bonus: uint
    }
)

(define-map payment-history
    { payment-id: uint }
    {
        operator: principal,
        mission-id: uint,
        amount: uint,
        payment-date: uint,
        payment-type: (string-ascii 20),
        transaction-hash: (buff 32)
    }
)

(define-map operator-profiles
    { operator: principal }
    {
        total-satellites: uint,
        active-satellites: uint,
        orbital-regions: (list 10 uint),
        debris-generation-score: uint,
        cleanup-participation: uint,
        insurance-coverage: uint,
        compliance-rating: uint
    }
)

;; Public functions
(define-public (register-operator
    (total-satellites uint)
    (orbital-regions (list 10 uint))
    (insurance-coverage uint)
)
    (let (
        (operator tx-sender)
        (debris-score (calculate-debris-score total-satellites orbital-regions))
    )
        (map-set operator-profiles
            { operator: operator }
            {
                total-satellites: total-satellites,
                active-satellites: total-satellites,
                orbital-regions: orbital-regions,
                debris-generation-score: debris-score,
                cleanup-participation: u0,
                insurance-coverage: insurance-coverage,
                compliance-rating: u100
            }
        )
        
        (ok operator)
    )
)

(define-public (propose-cleanup-mission
    (debris-targets (list 20 uint))
    (total-cost uint)
    (target-altitude uint)
    (mission-type (string-ascii 50))
    (target-completion uint)
    (success-rate uint)
)
    (let (
        (mission-id (+ (var-get mission-counter) u1))
        (cleanup-company tx-sender)
        (cost-per-debris (/ total-cost (len debris-targets)))
    )
        (map-set cleanup-missions
            { mission-id: mission-id }
            {
                debris-targets: debris-targets,
                total-cost: total-cost,
                cost-per-debris: cost-per-debris,
                target-altitude: target-altitude,
                mission-type: mission-type,
                cleanup-company: cleanup-company,
                proposed-at: block-height,
                target-completion: target-completion,
                status: MISSION-PROPOSED,
                success-rate: success-rate,
                funds-collected: u0
            }
        )
        
        (var-set mission-counter mission-id)
        (ok mission-id)
    )
)

(define-public (assess-operator-cost
    (mission-id uint)
    (operator principal)
    (satellites-at-risk uint)
    (orbital-overlap uint)
)
    (let (
        (mission-info (unwrap! (map-get? cleanup-missions { mission-id: mission-id }) ERR-NOT-FOUND))
        (operator-profile (unwrap! (map-get? operator-profiles { operator: operator }) ERR-NOT-FOUND))
        (risk-factor (calculate-risk-factor satellites-at-risk orbital-overlap operator-profile))
        (cost-share (calculate-cost-share mission-info risk-factor))
        (debris-score (get debris-generation-score operator-profile))
    )
        ;; Store cost assessment
        (map-set cost-assessments
            { assessment-id: (+ mission-id satellites-at-risk) }
            {
                operator: operator,
                mission-id: mission-id,
                satellites-at-risk: satellites-at-risk,
                risk-factor: risk-factor,
                cost-share: cost-share,
                debris-contribution-score: debris-score,
                assessment-date: block-height,
                payment-due: (+ block-height u1000) ;; Due in 1000 blocks
            }
        )
        
        ;; Store in contributions map
        (map-set operator-contributions
            { operator: operator, mission-id: mission-id }
            {
                assessed-amount: cost-share,
                paid-amount: u0,
                risk-score: risk-factor,
                satellites-count: satellites-at-risk,
                orbital-overlap: orbital-overlap,
                contribution-factor: (calculate-contribution-factor risk-factor debris-score),
                payment-date: u0,
                incentive-bonus: u0
            }
        )
        
        (ok cost-share)
    )
)

(define-public (contribute-to-mission (mission-id uint) (amount uint))
    (let (
        (operator tx-sender)
        (mission-info (unwrap! (map-get? cleanup-missions { mission-id: mission-id }) ERR-NOT-FOUND))
        (contribution-info (unwrap! (map-get? operator-contributions { operator: operator, mission-id: mission-id }) ERR-NOT-FOUND))
        (current-funds (get funds-collected mission-info))
    )
        ;; Validate amount
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (<= amount (get assessed-amount contribution-info)) ERR-INVALID-AMOUNT)
        
        ;; Update contribution
        (map-set operator-contributions
            { operator: operator, mission-id: mission-id }
            (merge contribution-info {
                paid-amount: (+ (get paid-amount contribution-info) amount),
                payment-date: block-height,
                incentive-bonus: (calculate-early-payment-bonus amount)
            })
        )
        
        ;; Update mission funds
        (map-set cleanup-missions
            { mission-id: mission-id }
            (merge mission-info {
                funds-collected: (+ current-funds amount)
            })
        )
        
        ;; Check if mission fully funded
        (if (>= (+ current-funds amount) (get total-cost mission-info))
            (begin
                (map-set cleanup-missions
                    { mission-id: mission-id }
                    (merge mission-info { status: MISSION-FUNDED })
                )
                (var-set total-missions-funded (+ (var-get total-missions-funded) u1))
            )
            true
        )
        
        (var-set total-cleanup-cost (+ (var-get total-cleanup-cost) amount))
        (ok true)
    )
)

(define-public (distribute-refund (mission-id uint))
    (let (
        (mission-info (unwrap! (map-get? cleanup-missions { mission-id: mission-id }) ERR-NOT-FOUND))
    )
        ;; Only if mission failed
        (asserts! (is-eq (get status mission-info) MISSION-FAILED) ERR-UNAUTHORIZED)
        
        ;; Implementation would distribute proportional refunds
        ;; Simplified for this example
        (ok true)
    )
)

(define-public (update-mission-status (mission-id uint) (new-status uint))
    (let (
        (mission-info (unwrap! (map-get? cleanup-missions { mission-id: mission-id }) ERR-NOT-FOUND))
    )
        ;; Only cleanup company can update
        (asserts! (is-eq tx-sender (get cleanup-company mission-info)) ERR-UNAUTHORIZED)
        
        (map-set cleanup-missions
            { mission-id: mission-id }
            (merge mission-info { status: new-status })
        )
        
        (ok true)
    )
)

(define-public (claim-cleanup-completion
    (mission-id uint)
    (debris-removed (list 20 uint))
    (success-percentage uint)
)
    (let (
        (mission-info (unwrap! (map-get? cleanup-missions { mission-id: mission-id }) ERR-NOT-FOUND))
        (cleanup-company tx-sender)
    )
        ;; Verify cleanup company
        (asserts! (is-eq cleanup-company (get cleanup-company mission-info)) ERR-UNAUTHORIZED)
        
        ;; Update mission status
        (map-set cleanup-missions
            { mission-id: mission-id }
            (merge mission-info {
                status: MISSION-COMPLETE,
                success-rate: success-percentage
            })
        )
        
        ;; Distribute rewards based on success
        (ok true)
    )
)

;; Read-only functions
(define-read-only (get-mission-info (mission-id uint))
    (map-get? cleanup-missions { mission-id: mission-id })
)

(define-read-only (get-operator-contribution (operator principal) (mission-id uint))
    (map-get? operator-contributions { operator: operator, mission-id: mission-id })
)

(define-read-only (get-cost-assessment (assessment-id uint))
    (map-get? cost-assessments { assessment-id: assessment-id })
)

(define-read-only (get-operator-profile (operator principal))
    (map-get? operator-profiles { operator: operator })
)

(define-read-only (get-system-stats)
    {
        total-missions: (var-get mission-counter),
        funded-missions: (var-get total-missions-funded),
        total-cleanup-investment: (var-get total-cleanup-cost)
    }
)

;; Private functions
(define-private (calculate-debris-score (satellites uint) (orbital-regions (list 10 uint)))
    ;; Simplified debris generation score
    (+ (* satellites u2) (* (len orbital-regions) u5))
)

(define-private (calculate-risk-factor (satellites-at-risk uint) (orbital-overlap uint) (operator-profile { total-satellites: uint, active-satellites: uint, orbital-regions: (list 10 uint), debris-generation-score: uint, cleanup-participation: uint, insurance-coverage: uint, compliance-rating: uint }))
    ;; Risk based on satellites at risk and orbital overlap
    (let (
        (base-risk (* satellites-at-risk u10))
        (overlap-multiplier (+ u1 (/ orbital-overlap u100)))
        (participation-discount (if (> (get cleanup-participation operator-profile) u0) u90 u100))
    )
        (/ (* base-risk overlap-multiplier) participation-discount)
    )
)

(define-private (calculate-cost-share (mission-info { debris-targets: (list 20 uint), total-cost: uint, cost-per-debris: uint, target-altitude: uint, mission-type: (string-ascii 50), cleanup-company: principal, proposed-at: uint, target-completion: uint, status: uint, success-rate: uint, funds-collected: uint }) (risk-factor uint))
    ;; Cost share based on risk factor
    (let (
        (base-cost (get cost-per-debris mission-info))
        (risk-multiplier (+ u100 risk-factor))
    )
        (/ (* base-cost risk-multiplier) u100)
    )
)

(define-private (calculate-contribution-factor (risk-factor uint) (debris-score uint))
    ;; Higher risk and debris generation = higher contribution
    (+ risk-factor (/ debris-score u10))
)

(define-private (calculate-early-payment-bonus (amount uint))
    ;; 2% bonus for early payment
    (/ (* amount u2) u100)
)

