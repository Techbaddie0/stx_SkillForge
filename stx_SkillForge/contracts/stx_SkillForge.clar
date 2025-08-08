;; stx_SkillForge - Decentralized Work Marketplace
;; Smart contract for managing freelance projects, payments, and dispute resolution

(define-constant contract-owner tx-sender)
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-INVALID-PROJECT (err u101))
(define-constant ERR-INSUFFICIENT-BALANCE (err u102))
(define-constant ERR-ALREADY-COMPLETED (err u103))
(define-constant ERR-INVALID-SCORE (err u104))
(define-constant ERR-NO-ARBITER (err u105))
(define-constant ERR-INVALID-INPUT (err u106))
(define-constant ERR-SELF-ASSIGNMENT (err u107))

;; Core data structures
(define-map WorkProjects
    { project-id: uint }
    {
        employer: principal,
        freelancer: principal,
        compensation: uint,
        work-description: (string-ascii 512),
        project-state: (string-ascii 32),
        start-block: uint,
        completion-block: uint,
        arbiter: (optional principal)
    }
)

(define-map FreelancerRecords
    { worker-address: principal }
    {
        total-feedback: uint,
        feedback-total: uint,
        tasks-finished: uint,
        credibility-rating: uint
    }
)

(define-data-var project-counter uint u0)
(define-data-var service-fee-percentage uint u250) ;; 2.5% = 250 basis points

;; Input validation helpers
(define-private (is-valid-address (addr principal))
    (not (is-eq addr tx-sender)))

(define-private (is-valid-project-id (project-id uint))
    (and (> project-id u0) (<= project-id (var-get project-counter))))

(define-private (is-valid-work-description (desc (string-ascii 512)))
    (> (len desc) u0))

(define-private (is-valid-payment (amount uint))
    (> amount u0))

;; Create new freelance project
(define-public (create-project (freelancer-address principal) (compensation uint) (work-description (string-ascii 512)))
    (let
        ((new-project-id (+ (var-get project-counter) u1))
         (service-fee (/ (* compensation (var-get service-fee-percentage)) u10000)))
        
        ;; Input validation
        (asserts! (is-valid-address freelancer-address) ERR-INVALID-INPUT)
        (asserts! (not (is-eq tx-sender freelancer-address)) ERR-SELF-ASSIGNMENT)
        (asserts! (is-valid-payment compensation) ERR-INVALID-INPUT)
        (asserts! (is-valid-work-description work-description) ERR-INVALID-INPUT)
        (asserts! (>= (stx-get-balance tx-sender) (+ compensation service-fee)) ERR-INSUFFICIENT-BALANCE)
        
        (try! (stx-transfer? (+ compensation service-fee) tx-sender (as-contract tx-sender)))
        (map-set WorkProjects
            { project-id: new-project-id }
            {
                employer: tx-sender,
                freelancer: freelancer-address,
                compensation: compensation,
                work-description: work-description,
                project-state: "ongoing",
                start-block: stacks-block-height,
                completion-block: u0,
                arbiter: none
            }
        )
        (var-set project-counter new-project-id)
        (ok new-project-id)))

;; Complete project and release payment
(define-public (complete-project (project-id uint))
    (let ((project (unwrap! (map-get? WorkProjects { project-id: project-id }) ERR-INVALID-PROJECT)))
        
        ;; Input validation
        (asserts! (is-valid-project-id project-id) ERR-INVALID-INPUT)
        (asserts! (is-eq (get project-state project) "ongoing") ERR-ALREADY-COMPLETED)
        (asserts! (or (is-eq tx-sender (get employer project)) 
                     (is-eq tx-sender (get freelancer project)))
                 ERR-UNAUTHORIZED)
        
        (try! (as-contract (stx-transfer? (get compensation project) tx-sender (get freelancer project))))
        (map-set WorkProjects
            { project-id: project-id }
            (merge project { 
                project-state: "finished",
                completion-block: stacks-block-height
            })
        )
        (update-freelancer-metrics (get freelancer project))
        (ok true)))

;; Submit feedback for freelancer
(define-public (submit-feedback (freelancer-address principal) (feedback-score uint))
    (let ((current-record (default-to 
            { total-feedback: u0, feedback-total: u0, tasks-finished: u0, credibility-rating: u0 }
            (map-get? FreelancerRecords { worker-address: freelancer-address }))))
        
        ;; Input validation
        (asserts! (is-valid-address freelancer-address) ERR-INVALID-INPUT)
        (asserts! (and (>= feedback-score u1) (<= feedback-score u5)) ERR-INVALID-SCORE)
        
        (let ((new-total-feedback (+ (get total-feedback current-record) u1))
              (new-feedback-total (+ (get feedback-total current-record) feedback-score)))
            (map-set FreelancerRecords
                { worker-address: freelancer-address }
                {
                    total-feedback: new-total-feedback,
                    feedback-total: new-feedback-total,
                    tasks-finished: (get tasks-finished current-record),
                    credibility-rating: (calculate-credibility new-total-feedback new-feedback-total (get tasks-finished current-record))
                }
            ))
        (ok true)))

;; Request arbitration
(define-public (request-arbitration (project-id uint) (arbiter-address principal))
    (let ((project (unwrap! (map-get? WorkProjects { project-id: project-id }) ERR-INVALID-PROJECT)))
        
        ;; Input validation
        (asserts! (is-valid-project-id project-id) ERR-INVALID-INPUT)
        (asserts! (is-valid-address arbiter-address) ERR-INVALID-INPUT)
        (asserts! (is-eq (get project-state project) "ongoing") ERR-ALREADY-COMPLETED)
        (asserts! (or (is-eq tx-sender (get employer project)) 
                     (is-eq tx-sender (get freelancer project)))
                 ERR-UNAUTHORIZED)
        
        (map-set WorkProjects
            { project-id: project-id }
            (merge project { 
                project-state: "arbitration",
                arbiter: (some arbiter-address)
            })
        )
        (ok true)))

;; Resolve arbitration
(define-public (resolve-arbitration (project-id uint) (payment-recipient principal))
    (let ((project (unwrap! (map-get? WorkProjects { project-id: project-id }) ERR-INVALID-PROJECT)))
        
        ;; Input validation
        (asserts! (is-valid-project-id project-id) ERR-INVALID-INPUT)
        (asserts! (is-valid-address payment-recipient) ERR-INVALID-INPUT)
        (asserts! (is-eq (get project-state project) "arbitration") ERR-INVALID-PROJECT)
        (asserts! (is-eq tx-sender (unwrap! (get arbiter project) ERR-NO-ARBITER))
                 ERR-UNAUTHORIZED)
        
        (try! (as-contract (stx-transfer? (get compensation project) tx-sender payment-recipient)))
        (map-set WorkProjects
            { project-id: project-id }
            (merge project { 
                project-state: "settled",
                completion-block: stacks-block-height
            })
        )
        (ok true)))

;; Update service fee (owner only)
(define-public (update-service-fee (new-fee-percentage uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED)
        (asserts! (<= new-fee-percentage u1000) ERR-INVALID-SCORE) ;; Max 10%
        (var-set service-fee-percentage new-fee-percentage)
        (ok true)))

;; Internal helper functions
(define-private (update-freelancer-metrics (freelancer-address principal))
    (let ((current-record (default-to 
            { total-feedback: u0, feedback-total: u0, tasks-finished: u0, credibility-rating: u0 }
            (map-get? FreelancerRecords { worker-address: freelancer-address }))))
        (map-set FreelancerRecords
            { worker-address: freelancer-address }
            (merge current-record { 
                tasks-finished: (+ (get tasks-finished current-record) u1)
            })
        )))

(define-private (calculate-credibility (total-feedback uint) (feedback-total uint) (tasks-finished uint))
    (if (> total-feedback u0)
        (+ (/ (* feedback-total u20) total-feedback) tasks-finished)
        tasks-finished))

;; Read-only functions
(define-read-only (get-project (project-id uint))
    (if (is-valid-project-id project-id)
        (map-get? WorkProjects { project-id: project-id })
        none))

(define-read-only (get-freelancer-record (freelancer-address principal))
    (let ((record (map-get? FreelancerRecords { worker-address: freelancer-address })))
        (match record
            some-record (ok {
                average-score: (if (> (get total-feedback some-record) u0)
                                  (/ (get feedback-total some-record) (get total-feedback some-record))
                                  u0),
                total-feedback: (get total-feedback some-record),
                tasks-finished: (get tasks-finished some-record),
                credibility-rating: (get credibility-rating some-record)
            })
            (err ERR-INVALID-INPUT))))

(define-read-only (get-service-fee-percentage)
    (var-get service-fee-percentage))

(define-read-only (get-project-count)
    (var-get project-counter))

;; Additional validation functions
(define-read-only (is-project-ongoing (project-id uint))
    (match (get-project project-id)
        some-project (is-eq (get project-state some-project) "ongoing")
        false))

(define-read-only (get-project-state (project-id uint))
    (match (get-project project-id)
        some-project (some (get project-state some-project))
        none))