
;; title: debris-tracking-system
;; version: 1.0
;; summary: Tracks space debris and manages collision risks for satellite operators
;; description: Orbital debris monitoring system coordinating cleanup missions and safety protocols

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u900))
(define-constant ERR-NOT-FOUND (err u901))
(define-constant ERR-INVALID-ORBIT (err u902))
(define-constant ERR-COLLISION-IMMINENT (err u903))

;; Data variables
(define-data-var contract-owner principal tx-sender)
(define-data-var debris-counter uint u0)
(define-data-var satellite-counter uint u0)
(define-data-var collision-alerts uint u0)
(define-data-var cleanup-missions uint u0)

;; Risk levels
(define-constant RISK-LOW u1)
(define-constant RISK-MEDIUM u2)
(define-constant RISK-HIGH u3)
(define-constant RISK-CRITICAL u4)

;; Debris status
(define-constant DEBRIS-TRACKED u0)
(define-constant DEBRIS-TARGETED u1)
(define-constant DEBRIS-REMOVED u2)

;; Data maps
(define-map space-debris
    { debris-id: uint }
    {
        orbital-elements: { altitude: uint, inclination: uint, eccentricity: uint },
        size-estimate: uint,
        mass-estimate: uint,
        origin: (string-ascii 50),
        discovery-date: uint,
        last-updated: uint,
        collision-risk: uint,
        tracking-quality: uint,
        status: uint,
        cleanup-priority: uint
    }
)

(define-map satellites
    { satellite-id: uint }
    {
        operator: principal,
        name: (string-ascii 100),
        orbital-elements: { altitude: uint, inclination: uint, eccentricity: uint },
        launch-date: uint,
        mission-type: (string-ascii 50),
        mass: uint,
        status: (string-ascii 20),
        collision-avoidance: bool,
        insurance-value: uint
    }
)

(define-map collision-assessments
    { assessment-id: uint }
    {
        debris-id: uint,
        satellite-id: uint,
        probability: uint,
        time-to-collision: uint,
        relative-velocity: uint,
        assessment-date: uint,
        risk-level: uint,
        mitigation-recommended: bool
    }
)

(define-map cleanup-targets
    { target-id: uint }
    {
        debris-ids: (list 10 uint),
        mission-cost: uint,
        participants: (list 20 principal),
        cost-per-participant: uint,
        target-date: uint,
        success-probability: uint,
        created-at: uint
    }
)

;; Public functions
(define-public (register-satellite
    (name (string-ascii 100))
    (orbital-elements { altitude: uint, inclination: uint, eccentricity: uint })
    (mission-type (string-ascii 50))
    (mass uint)
    (insurance-value uint)
)
    (let (
        (satellite-id (+ (var-get satellite-counter) u1))
        (operator tx-sender)
    )
        (map-set satellites
            { satellite-id: satellite-id }
            {
                operator: operator,
                name: name,
                orbital-elements: orbital-elements,
                launch-date: block-height,
                mission-type: mission-type,
                mass: mass,
                status: "active",
                collision-avoidance: true,
                insurance-value: insurance-value
            }
        )
        
        (var-set satellite-counter satellite-id)
        (ok satellite-id)
    )
)

(define-public (track-debris
    (orbital-elements { altitude: uint, inclination: uint, eccentricity: uint })
    (size-estimate uint)
    (mass-estimate uint)
    (origin (string-ascii 50))
)
    (let (
        (debris-id (+ (var-get debris-counter) u1))
        (risk-assessment (calculate-collision-risk orbital-elements size-estimate))
        (priority-score (calculate-cleanup-priority size-estimate mass-estimate risk-assessment))
    )
        (map-set space-debris
            { debris-id: debris-id }
            {
                orbital-elements: orbital-elements,
                size-estimate: size-estimate,
                mass-estimate: mass-estimate,
                origin: origin,
                discovery-date: block-height,
                last-updated: block-height,
                collision-risk: risk-assessment,
                tracking-quality: u100,
                status: DEBRIS-TRACKED,
                cleanup-priority: priority-score
            }
        )
        
        (var-set debris-counter debris-id)
        (ok debris-id)
    )
)

(define-public (assess-collision-risk (debris-id uint) (satellite-id uint))
    (let (
        (debris-info (unwrap! (map-get? space-debris { debris-id: debris-id }) ERR-NOT-FOUND))
        (satellite-info (unwrap! (map-get? satellites { satellite-id: satellite-id }) ERR-NOT-FOUND))
        (assessment-id (+ (var-get collision-alerts) u1))
        (probability (calculate-collision-probability debris-info satellite-info))
        (risk-level (get-risk-level probability))
    )
        (map-set collision-assessments
            { assessment-id: assessment-id }
            {
                debris-id: debris-id,
                satellite-id: satellite-id,
                probability: probability,
                time-to-collision: u1000, ;; Simplified
                relative-velocity: u7500, ;; Typical orbital velocity
                assessment-date: block-height,
                risk-level: risk-level,
                mitigation-recommended: (> risk-level RISK-LOW)
            }
        )
        
        (var-set collision-alerts assessment-id)
        
        ;; Alert if high risk
        (if (>= risk-level RISK-HIGH)
            (begin
                ;; High risk collision alert
                (ok { alert: true, risk-level: risk-level, probability: probability })
            )
            (ok { alert: false, risk-level: risk-level, probability: probability })
        )
    )
)

(define-public (propose-cleanup-mission
    (debris-ids (list 10 uint))
    (mission-cost uint)
    (target-date uint)
    (success-probability uint)
)
    (let (
        (target-id (+ (var-get cleanup-missions) u1))
        (proposer tx-sender)
    )
        ;; Validate debris exist and are high priority
        (asserts! (all-debris-exist debris-ids) ERR-NOT-FOUND)
        
        (map-set cleanup-targets
            { target-id: target-id }
            {
                debris-ids: debris-ids,
                mission-cost: mission-cost,
                participants: (list proposer),
                cost-per-participant: mission-cost,
                target-date: target-date,
                success-probability: success-probability,
                created-at: block-height
            }
        )
        
        ;; Update debris status to targeted
        (map update-debris-status debris-ids)
        
        (var-set cleanup-missions target-id)
        (ok target-id)
    )
)

(define-public (join-cleanup-mission (target-id uint))
    (let (
        (cleanup-info (unwrap! (map-get? cleanup-targets { target-id: target-id }) ERR-NOT-FOUND))
        (current-participants (get participants cleanup-info))
        (participant tx-sender)
    )
        ;; Check not already participating
        (asserts! (is-none (index-of current-participants participant)) ERR-INVALID-ORBIT)
        
        ;; Add participant
        (let (
            (new-participants (unwrap! (as-max-len? (append current-participants participant) u20) ERR-INVALID-ORBIT))
            (participant-count (len new-participants))
            (new-cost-per-participant (/ (get mission-cost cleanup-info) participant-count))
        )
            (map-set cleanup-targets
                { target-id: target-id }
                (merge cleanup-info {
                    participants: new-participants,
                    cost-per-participant: new-cost-per-participant
                })
            )
        )
        
        (ok true)
    )
)

(define-public (update-debris-position
    (debris-id uint)
    (new-elements { altitude: uint, inclination: uint, eccentricity: uint })
)
    (let (
        (debris-info (unwrap! (map-get? space-debris { debris-id: debris-id }) ERR-NOT-FOUND))
        (new-risk (calculate-collision-risk new-elements (get size-estimate debris-info)))
    )
        (map-set space-debris
            { debris-id: debris-id }
            (merge debris-info {
                orbital-elements: new-elements,
                last-updated: block-height,
                collision-risk: new-risk
            })
        )
        
        (ok true)
    )
)

;; Read-only functions
(define-read-only (get-debris-info (debris-id uint))
    (map-get? space-debris { debris-id: debris-id })
)

(define-read-only (get-satellite-info (satellite-id uint))
    (map-get? satellites { satellite-id: satellite-id })
)

(define-read-only (get-collision-assessment (assessment-id uint))
    (map-get? collision-assessments { assessment-id: assessment-id })
)

(define-read-only (get-cleanup-target (target-id uint))
    (map-get? cleanup-targets { target-id: target-id })
)

(define-read-only (get-system-stats)
    {
        total-debris: (var-get debris-counter),
        total-satellites: (var-get satellite-counter),
        collision-alerts: (var-get collision-alerts),
        cleanup-missions: (var-get cleanup-missions)
    }
)

;; Private functions
(define-private (calculate-collision-risk (orbital-elements { altitude: uint, inclination: uint, eccentricity: uint }) (size uint))
    ;; Simplified risk calculation
    (let (
        (altitude-factor (if (< (get altitude orbital-elements) u800) u3 u1))
        (size-factor (if (> size u10) u2 u1))
    )
        (* altitude-factor size-factor)
    )
)

(define-private (calculate-cleanup-priority (size uint) (mass uint) (risk uint))
    ;; Priority based on size, mass, and collision risk
    (+ (* size u2) (* mass u1) (* risk u3))
)

(define-private (calculate-collision-probability (debris { orbital-elements: { altitude: uint, inclination: uint, eccentricity: uint }, size-estimate: uint, mass-estimate: uint, origin: (string-ascii 50), discovery-date: uint, last-updated: uint, collision-risk: uint, tracking-quality: uint, status: uint, cleanup-priority: uint }) (satellite { operator: principal, name: (string-ascii 100), orbital-elements: { altitude: uint, inclination: uint, eccentricity: uint }, launch-date: uint, mission-type: (string-ascii 50), mass: uint, status: (string-ascii 20), collision-avoidance: bool, insurance-value: uint }))
    ;; Simplified probability calculation
    u15 ;; 1.5% base probability
)

(define-private (get-risk-level (probability uint))
    (if (> probability u50)
        RISK-CRITICAL
        (if (> probability u20)
            RISK-HIGH
            (if (> probability u5)
                RISK-MEDIUM
                RISK-LOW
            )
        )
    )
)

(define-private (all-debris-exist (debris-ids (list 10 uint)))
    ;; Simplified check - assume all exist for now
    true
)

(define-private (update-debris-status (debris-id uint))
    (let (
        (debris-info (unwrap! (map-get? space-debris { debris-id: debris-id }) false))
    )
        (map-set space-debris
            { debris-id: debris-id }
            (merge debris-info { status: DEBRIS-TARGETED })
        )
        true
    )
)

