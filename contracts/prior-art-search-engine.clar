;; Prior Art Search Engine Smart Contract
;; Manages patent searches, prior art analysis, novelty assessments, and search reporting

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-params (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-score (err u105))

;; Search status types
(define-constant status-pending u1)
(define-constant status-in-progress u2)
(define-constant status-completed u3)
(define-constant status-failed u4)

;; Novelty score thresholds
(define-constant high-novelty-threshold u80)
(define-constant medium-novelty-threshold u50)
(define-constant low-novelty-threshold u30)

;; Data Variables
(define-data-var search-counter uint u0)
(define-data-var prior-art-counter uint u0)
(define-data-var report-counter uint u0)
(define-data-var total-searches uint u0)

;; Data Maps

;; Patent search records
(define-map patent-searches
  { search-id: uint }
  {
    inventor: principal,
    invention-title: (string-ascii 256),
    description-hash: (buff 32),
    keywords: (list 10 (string-ascii 64)),
    status: uint,
    novelty-score: uint,
    created-at: uint,
    completed-at: uint
  }
)

;; Prior art references discovered
(define-map prior-art-references
  { reference-id: uint }
  {
    search-id: uint,
    patent-number: (string-ascii 64),
    title: (string-ascii 256),
    similarity-score: uint,
    conflict-level: uint,
    publication-date: uint,
    jurisdictions: (list 5 (string-ascii 32)),
    citation-count: uint
  }
)

;; Novelty assessments
(define-map novelty-assessments
  { assessment-id: uint }
  {
    search-id: uint,
    overall-novelty: uint,
    inventiveness-score: uint,
    prior-art-count: uint,
    high-conflict-count: uint,
    recommendation: (string-ascii 256),
    confidence-level: uint
  }
)

;; Search reports
(define-map search-reports
  { report-id: uint }
  {
    search-id: uint,
    assessor: principal,
    total-references: uint,
    relevant-references: uint,
    report-hash: (buff 32),
    citations-included: uint,
    generated-at: uint
  }
)

;; User search history
(define-map user-search-history
  { user: principal, index: uint }
  { search-id: uint }
)

;; User search counts
(define-map user-search-counts
  { user: principal }
  { count: uint }
)

;; Search to reference mapping
(define-map search-reference-links
  { search-id: uint, reference-index: uint }
  { reference-id: uint }
)

;; Reference counts per search
(define-map search-reference-counts
  { search-id: uint }
  { count: uint }
)

;; Read-only functions

(define-read-only (get-search-details (search-id uint))
  (map-get? patent-searches { search-id: search-id })
)

(define-read-only (get-prior-art-reference (reference-id uint))
  (map-get? prior-art-references { reference-id: reference-id })
)

(define-read-only (get-novelty-assessment (assessment-id uint))
  (map-get? novelty-assessments { assessment-id: assessment-id })
)

(define-read-only (get-search-report (report-id uint))
  (map-get? search-reports { report-id: report-id })
)

(define-read-only (get-user-search-count (user principal))
  (default-to { count: u0 } (map-get? user-search-counts { user: user }))
)

(define-read-only (get-user-search-at-index (user principal) (index uint))
  (map-get? user-search-history { user: user, index: index })
)

(define-read-only (get-search-reference-count (search-id uint))
  (default-to { count: u0 } (map-get? search-reference-counts { search-id: search-id }))
)

(define-read-only (get-search-reference-at-index (search-id uint) (index uint))
  (map-get? search-reference-links { search-id: search-id, reference-index: index })
)

(define-read-only (get-total-searches)
  (var-get total-searches)
)

(define-read-only (get-search-counter)
  (var-get search-counter)
)

(define-read-only (get-prior-art-counter)
  (var-get prior-art-counter)
)

(define-read-only (calculate-novelty-level (score uint))
  (if (>= score high-novelty-threshold)
    "high"
    (if (>= score medium-novelty-threshold)
      "medium"
      (if (>= score low-novelty-threshold)
        "low"
        "insufficient"
      )
    )
  )
)

;; Public functions

;; Initiate a new patent search
(define-public (initiate-patent-search
  (invention-title (string-ascii 256))
  (description-hash (buff 32))
  (keywords (list 10 (string-ascii 64))))
  (let
    (
      (search-id (+ (var-get search-counter) u1))
      (user-count (get count (get-user-search-count tx-sender)))
    )
    (asserts! (> (len invention-title) u0) err-invalid-params)
    (asserts! (> (len keywords) u0) err-invalid-params)
    
    (map-set patent-searches
      { search-id: search-id }
      {
        inventor: tx-sender,
        invention-title: invention-title,
        description-hash: description-hash,
        keywords: keywords,
        status: status-pending,
        novelty-score: u0,
        created-at: u0,
        completed-at: u0
      }
    )
    
    ;; Update user search history
    (map-set user-search-history
      { user: tx-sender, index: user-count }
      { search-id: search-id }
    )
    
    (map-set user-search-counts
      { user: tx-sender }
      { count: (+ user-count u1) }
    )
    
    (var-set search-counter search-id)
    (var-set total-searches (+ (var-get total-searches) u1))
    (ok search-id)
  )
)

;; Update search status
(define-public (update-search-status (search-id uint) (new-status uint))
  (let
    (
      (search (unwrap! (get-search-details search-id) err-not-found))
    )
    (asserts! (is-eq (get inventor search) tx-sender) err-unauthorized)
    (asserts! (<= new-status status-failed) err-invalid-params)
    
    (map-set patent-searches
      { search-id: search-id }
      (merge search { status: new-status })
    )
    (ok true)
  )
)

;; Add prior art reference
(define-public (add-prior-art-reference
  (search-id uint)
  (patent-number (string-ascii 64))
  (title (string-ascii 256))
  (similarity-score uint)
  (conflict-level uint)
  (publication-date uint)
  (jurisdictions (list 5 (string-ascii 32))))
  (let
    (
      (search (unwrap! (get-search-details search-id) err-not-found))
      (reference-id (+ (var-get prior-art-counter) u1))
      (ref-count (get count (get-search-reference-count search-id)))
    )
    (asserts! (is-eq (get inventor search) tx-sender) err-unauthorized)
    (asserts! (<= similarity-score u100) err-invalid-score)
    (asserts! (<= conflict-level u10) err-invalid-params)
    
    (map-set prior-art-references
      { reference-id: reference-id }
      {
        search-id: search-id,
        patent-number: patent-number,
        title: title,
        similarity-score: similarity-score,
        conflict-level: conflict-level,
        publication-date: publication-date,
        jurisdictions: jurisdictions,
        citation-count: u0
      }
    )
    
    ;; Link reference to search
    (map-set search-reference-links
      { search-id: search-id, reference-index: ref-count }
      { reference-id: reference-id }
    )
    
    (map-set search-reference-counts
      { search-id: search-id }
      { count: (+ ref-count u1) }
    )
    
    (var-set prior-art-counter reference-id)
    (ok reference-id)
  )
)

;; Create novelty assessment
(define-public (create-novelty-assessment
  (search-id uint)
  (overall-novelty uint)
  (inventiveness-score uint)
  (prior-art-count uint)
  (high-conflict-count uint)
  (recommendation (string-ascii 256))
  (confidence-level uint))
  (let
    (
      (search (unwrap! (get-search-details search-id) err-not-found))
      (assessment-id search-id)
    )
    (asserts! (is-eq (get inventor search) tx-sender) err-unauthorized)
    (asserts! (<= overall-novelty u100) err-invalid-score)
    (asserts! (<= inventiveness-score u100) err-invalid-score)
    (asserts! (<= confidence-level u100) err-invalid-score)
    
    (map-set novelty-assessments
      { assessment-id: assessment-id }
      {
        search-id: search-id,
        overall-novelty: overall-novelty,
        inventiveness-score: inventiveness-score,
        prior-art-count: prior-art-count,
        high-conflict-count: high-conflict-count,
        recommendation: recommendation,
        confidence-level: confidence-level
      }
    )
    
    ;; Update search with novelty score
    (map-set patent-searches
      { search-id: search-id }
      (merge search {
        novelty-score: overall-novelty,
        status: status-completed,
        completed-at: u0
      })
    )
    
    (ok assessment-id)
  )
)

;; Generate search report
(define-public (generate-search-report
  (search-id uint)
  (report-hash (buff 32))
  (relevant-references uint))
  (let
    (
      (search (unwrap! (get-search-details search-id) err-not-found))
      (report-id (+ (var-get report-counter) u1))
      (total-refs (get count (get-search-reference-count search-id)))
    )
    (asserts! (is-eq (get inventor search) tx-sender) err-unauthorized)
    (asserts! (<= relevant-references total-refs) err-invalid-params)
    
    (map-set search-reports
      { report-id: report-id }
      {
        search-id: search-id,
        assessor: tx-sender,
        total-references: total-refs,
        relevant-references: relevant-references,
        report-hash: report-hash,
        citations-included: relevant-references,
        generated-at: u0
      }
    )
    
    (var-set report-counter report-id)
    (ok report-id)
  )
)

;; Increment citation count for a reference
(define-public (increment-citation-count (reference-id uint))
  (let
    (
      (reference (unwrap! (get-prior-art-reference reference-id) err-not-found))
    )
    (map-set prior-art-references
      { reference-id: reference-id }
      (merge reference { citation-count: (+ (get citation-count reference) u1) })
    )
    (ok true)
  )
)


;; title: prior-art-search-engine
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

