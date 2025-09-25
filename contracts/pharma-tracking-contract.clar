;; Pharma Tracking Contract
;; Track drug manufacturing, distribution, authenticity verification, and recall management

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_DRUG (err u101))
(define-constant ERR_DRUG_NOT_FOUND (err u102))
(define-constant ERR_BATCH_NOT_FOUND (err u103))
(define-constant ERR_MANUFACTURER_NOT_FOUND (err u104))
(define-constant ERR_INVALID_STATUS (err u105))
(define-constant ERR_EXPIRED_DRUG (err u106))
(define-constant ERR_RECALLED_DRUG (err u107))
(define-constant ERR_INSUFFICIENT_PERMISSIONS (err u108))
(define-constant ERR_INVALID_TRANSFER (err u109))

;; Status constants
(define-constant STATUS_PENDING u0)
(define-constant STATUS_APPROVED u1)
(define-constant STATUS_IN_TRANSIT u2)
(define-constant STATUS_DELIVERED u3)
(define-constant STATUS_RECALLED u4)
(define-constant STATUS_EXPIRED u5)

;; Manufacturer verification levels
(define-constant VERIFICATION_NONE u0)
(define-constant VERIFICATION_BASIC u1)
(define-constant VERIFICATION_PREMIUM u2)
(define-constant VERIFICATION_FDA_APPROVED u3)

;; Data Variables
(define-data-var next-drug-id uint u1)
(define-data-var next-batch-id uint u1)
(define-data-var next-manufacturer-id uint u1)
(define-data-var next-transfer-id uint u1)
(define-data-var total-manufacturers uint u0)
(define-data-var total-drugs uint u0)
(define-data-var total-batches uint u0)

;; Data Maps
(define-map manufacturers
  { manufacturer-id: uint }
  {
    name: (string-ascii 100),
    address: (string-ascii 500),
    license-number: (string-ascii 50),
    verification-level: uint,
    wallet: principal,
    active: bool,
    registration-date: uint,
    last-audit: uint
  }
)

(define-map drugs
  { drug-id: uint }
  {
    name: (string-ascii 100),
    generic-name: (string-ascii 100),
    drug-code: (string-ascii 50),
    manufacturer-id: uint,
    approval-number: (string-ascii 50),
    description: (string-ascii 500),
    dosage-form: (string-ascii 50),
    strength: (string-ascii 50),
    active-ingredients: (string-ascii 300),
    approved: bool,
    registration-date: uint
  }
)

(define-map drug-batches
  { batch-id: uint }
  {
    drug-id: uint,
    batch-number: (string-ascii 50),
    manufacturing-date: uint,
    expiration-date: uint,
    quantity: uint,
    current-holder: principal,
    status: uint,
    temperature-range: (string-ascii 50),
    storage-conditions: (string-ascii 200),
    quality-tested: bool,
    recall-status: bool
  }
)

(define-map supply-chain-transfers
  { transfer-id: uint }
  {
    batch-id: uint,
    from-holder: principal,
    to-holder: principal,
    transfer-date: uint,
    location: (string-ascii 200),
    temperature-log: (string-ascii 100),
    condition-notes: (string-ascii 300),
    verified: bool,
    transfer-type: (string-ascii 50)
  }
)

(define-map authenticity-records
  { drug-id: uint, batch-id: uint }
  {
    unique-identifier: (string-ascii 100),
    digital-signature: (string-ascii 128),
    verification-hash: (string-ascii 64),
    qr-code: (string-ascii 200),
    tamper-evident: bool,
    verification-count: uint,
    last-verified: uint
  }
)

(define-map recall-notices
  { recall-id: uint }
  {
    drug-id: uint,
    batch-ids: (list 50 uint),
    reason: (string-ascii 500),
    severity-level: uint,
    issued-by: principal,
    issue-date: uint,
    affected-quantity: uint,
    recall-status: uint
  }
)

(define-map regulatory-approvals
  { drug-id: uint }
  {
    fda-approval: bool,
    approval-date: uint,
    approval-number: (string-ascii 50),
    regulatory-body: (string-ascii 100),
    approval-expiry: uint,
    clinical-trial-data: (string-ascii 64)
  }
)

(define-map adverse-events
  { event-id: uint }
  {
    drug-id: uint,
    batch-id: uint,
    reporter: principal,
    event-description: (string-ascii 500),
    severity: uint,
    report-date: uint,
    verified: bool,
    follow-up-required: bool
  }
)

;; Public Functions

;; Register a pharmaceutical manufacturer
(define-public (register-manufacturer 
    (name (string-ascii 100)) 
    (address (string-ascii 500)) 
    (license-number (string-ascii 50)) 
    (wallet principal))
  (let
    (
      (manufacturer-id (var-get next-manufacturer-id))
    )
    (try! (is-contract-owner))
    (map-set manufacturers
      { manufacturer-id: manufacturer-id }
      {
        name: name,
        address: address,
        license-number: license-number,
        verification-level: VERIFICATION_BASIC,
        wallet: wallet,
        active: true,
        registration-date: block-height,
        last-audit: u0
      }
    )
    (var-set next-manufacturer-id (+ manufacturer-id u1))
    (var-set total-manufacturers (+ (var-get total-manufacturers) u1))
    (ok manufacturer-id)
  )
)

;; Register a new pharmaceutical drug
(define-public (register-drug
    (name (string-ascii 100))
    (generic-name (string-ascii 100))
    (drug-code (string-ascii 50))
    (manufacturer-id uint)
    (description (string-ascii 500))
    (dosage-form (string-ascii 50))
    (strength (string-ascii 50))
    (active-ingredients (string-ascii 300)))
  (let
    (
      (drug-id (var-get next-drug-id))
      (manufacturer-data (unwrap! (map-get? manufacturers { manufacturer-id: manufacturer-id }) ERR_MANUFACTURER_NOT_FOUND))
    )
    (asserts! (is-eq (get wallet manufacturer-data) tx-sender) ERR_UNAUTHORIZED)
    (map-set drugs
      { drug-id: drug-id }
      {
        name: name,
        generic-name: generic-name,
        drug-code: drug-code,
        manufacturer-id: manufacturer-id,
        approval-number: "",
        description: description,
        dosage-form: dosage-form,
        strength: strength,
        active-ingredients: active-ingredients,
        approved: false,
        registration-date: block-height
      }
    )
    (var-set next-drug-id (+ drug-id u1))
    (var-set total-drugs (+ (var-get total-drugs) u1))
    (ok drug-id)
  )
)

;; Create a new drug batch
(define-public (create-batch
    (drug-id uint)
    (batch-number (string-ascii 50))
    (expiration-date uint)
    (quantity uint)
    (temperature-range (string-ascii 50))
    (storage-conditions (string-ascii 200)))
  (let
    (
      (batch-id (var-get next-batch-id))
      (drug-data (unwrap! (map-get? drugs { drug-id: drug-id }) ERR_DRUG_NOT_FOUND))
      (manufacturer-data (unwrap! (map-get? manufacturers { manufacturer-id: (get manufacturer-id drug-data) }) ERR_MANUFACTURER_NOT_FOUND))
    )
    (asserts! (is-eq (get wallet manufacturer-data) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (get approved drug-data) ERR_INVALID_DRUG)
    (map-set drug-batches
      { batch-id: batch-id }
      {
        drug-id: drug-id,
        batch-number: batch-number,
        manufacturing-date: block-height,
        expiration-date: expiration-date,
        quantity: quantity,
        current-holder: tx-sender,
        status: STATUS_PENDING,
        temperature-range: temperature-range,
        storage-conditions: storage-conditions,
        quality-tested: false,
        recall-status: false
      }
    )
    (var-set next-batch-id (+ batch-id u1))
    (var-set total-batches (+ (var-get total-batches) u1))
    (ok batch-id)
  )
)

;; Transfer batch custody in supply chain
(define-public (transfer-batch
    (batch-id uint)
    (to-holder principal)
    (location (string-ascii 200))
    (temperature-log (string-ascii 100))
    (condition-notes (string-ascii 300))
    (transfer-type (string-ascii 50)))
  (let
    (
      (transfer-id (var-get next-transfer-id))
      (batch-data (unwrap! (map-get? drug-batches { batch-id: batch-id }) ERR_BATCH_NOT_FOUND))
    )
    (asserts! (is-eq (get current-holder batch-data) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (not (get recall-status batch-data)) ERR_RECALLED_DRUG)
    (asserts! (< block-height (get expiration-date batch-data)) ERR_EXPIRED_DRUG)
    
    ;; Record transfer
    (map-set supply-chain-transfers
      { transfer-id: transfer-id }
      {
        batch-id: batch-id,
        from-holder: tx-sender,
        to-holder: to-holder,
        transfer-date: block-height,
        location: location,
        temperature-log: temperature-log,
        condition-notes: condition-notes,
        verified: false,
        transfer-type: transfer-type
      }
    )
    
    ;; Update batch holder
    (map-set drug-batches
      { batch-id: batch-id }
      (merge batch-data { current-holder: to-holder, status: STATUS_IN_TRANSIT })
    )
    
    (var-set next-transfer-id (+ transfer-id u1))
    (ok transfer-id)
  )
)

;; Verify batch delivery
(define-public (confirm-delivery (transfer-id uint))
  (let
    (
      (transfer-data (unwrap! (map-get? supply-chain-transfers { transfer-id: transfer-id }) ERR_INVALID_TRANSFER))
      (batch-data (unwrap! (map-get? drug-batches { batch-id: (get batch-id transfer-data) }) ERR_BATCH_NOT_FOUND))
    )
    (asserts! (is-eq (get to-holder transfer-data) tx-sender) ERR_UNAUTHORIZED)
    
    ;; Update transfer as verified
    (map-set supply-chain-transfers
      { transfer-id: transfer-id }
      (merge transfer-data { verified: true })
    )
    
    ;; Update batch status
    (map-set drug-batches
      { batch-id: (get batch-id transfer-data) }
      (merge batch-data { status: STATUS_DELIVERED })
    )
    
    (ok true)
  )
)

;; Create authenticity record for batch
(define-public (create-authenticity-record
    (drug-id uint)
    (batch-id uint)
    (unique-identifier (string-ascii 100))
    (digital-signature (string-ascii 128))
    (verification-hash (string-ascii 64))
    (qr-code (string-ascii 200)))
  (let
    (
      (drug-data (unwrap! (map-get? drugs { drug-id: drug-id }) ERR_DRUG_NOT_FOUND))
      (batch-data (unwrap! (map-get? drug-batches { batch-id: batch-id }) ERR_BATCH_NOT_FOUND))
      (manufacturer-data (unwrap! (map-get? manufacturers { manufacturer-id: (get manufacturer-id drug-data) }) ERR_MANUFACTURER_NOT_FOUND))
    )
    (asserts! (is-eq (get wallet manufacturer-data) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get drug-id batch-data) drug-id) ERR_INVALID_DRUG)
    
    (map-set authenticity-records
      { drug-id: drug-id, batch-id: batch-id }
      {
        unique-identifier: unique-identifier,
        digital-signature: digital-signature,
        verification-hash: verification-hash,
        qr-code: qr-code,
        tamper-evident: true,
        verification-count: u0,
        last-verified: block-height
      }
    )
    (ok true)
  )
)

;; Verify drug authenticity
(define-public (verify-authenticity (drug-id uint) (batch-id uint) (provided-hash (string-ascii 64)))
  (let
    (
      (auth-record (unwrap! (map-get? authenticity-records { drug-id: drug-id, batch-id: batch-id }) ERR_DRUG_NOT_FOUND))
    )
    (let
      (
        (is-authentic (is-eq (get verification-hash auth-record) provided-hash))
      )
      (if is-authentic
        (begin
          ;; Update verification count
          (map-set authenticity-records
            { drug-id: drug-id, batch-id: batch-id }
            (merge auth-record { 
              verification-count: (+ (get verification-count auth-record) u1),
              last-verified: block-height
            })
          )
          (ok true)
        )
        (ok false)
      )
    )
  )
)

;; Issue drug recall
(define-public (issue-recall
    (recall-id uint)
    (drug-id uint)
    (batch-ids (list 50 uint))
    (reason (string-ascii 500))
    (severity-level uint))
  (let
    (
      (drug-data (unwrap! (map-get? drugs { drug-id: drug-id }) ERR_DRUG_NOT_FOUND))
      (affected-quantity (fold calculate-recall-quantity batch-ids u0))
    )
    (try! (is-contract-owner))
    
    ;; Record recall notice
    (map-set recall-notices
      { recall-id: recall-id }
      {
        drug-id: drug-id,
        batch-ids: batch-ids,
        reason: reason,
        severity-level: severity-level,
        issued-by: tx-sender,
        issue-date: block-height,
        affected-quantity: affected-quantity,
        recall-status: STATUS_RECALLED
      }
    )
    
    ;; Mark batches as recalled
    (map mark-batch-recalled batch-ids)
    
    (ok true)
  )
)

;; Approve drug for distribution
(define-public (approve-drug (drug-id uint) (approval-number (string-ascii 50)))
  (let
    (
      (drug-data (unwrap! (map-get? drugs { drug-id: drug-id }) ERR_DRUG_NOT_FOUND))
    )
    (try! (is-contract-owner))
    (map-set drugs
      { drug-id: drug-id }
      (merge drug-data { approved: true, approval-number: approval-number })
    )
    
    ;; Record regulatory approval
    (map-set regulatory-approvals
      { drug-id: drug-id }
      {
        fda-approval: true,
        approval-date: block-height,
        approval-number: approval-number,
        regulatory-body: "FDA",
        approval-expiry: (+ block-height u525600), ;; 1 year
        clinical-trial-data: ""
      }
    )
    
    (ok true)
  )
)

;; Read-only Functions

;; Get manufacturer information
(define-read-only (get-manufacturer (manufacturer-id uint))
  (map-get? manufacturers { manufacturer-id: manufacturer-id })
)

;; Get drug information
(define-read-only (get-drug (drug-id uint))
  (map-get? drugs { drug-id: drug-id })
)

;; Get batch information
(define-read-only (get-batch (batch-id uint))
  (map-get? drug-batches { batch-id: batch-id })
)

;; Get supply chain transfer
(define-read-only (get-transfer (transfer-id uint))
  (map-get? supply-chain-transfers { transfer-id: transfer-id })
)

;; Get authenticity record
(define-read-only (get-authenticity-record (drug-id uint) (batch-id uint))
  (map-get? authenticity-records { drug-id: drug-id, batch-id: batch-id })
)

;; Get recall information
(define-read-only (get-recall (recall-id uint))
  (map-get? recall-notices { recall-id: recall-id })
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-manufacturers: (var-get total-manufacturers),
    total-drugs: (var-get total-drugs),
    total-batches: (var-get total-batches),
    total-transfers: (- (var-get next-transfer-id) u1)
  }
)

;; Check if drug is recalled
(define-read-only (is-drug-recalled (batch-id uint))
  (match (map-get? drug-batches { batch-id: batch-id })
    batch-data (get recall-status batch-data)
    false
  )
)

;; Check if drug is expired
(define-read-only (is-drug-expired (batch-id uint))
  (match (map-get? drug-batches { batch-id: batch-id })
    batch-data (>= block-height (get expiration-date batch-data))
    false
  )
)

;; Private Functions

;; Check if caller is contract owner
(define-private (is-contract-owner)
  (if (is-eq tx-sender CONTRACT_OWNER)
    (ok true)
    ERR_UNAUTHORIZED
  )
)

;; Calculate total quantity for recall
(define-private (calculate-recall-quantity (batch-id uint) (acc uint))
  (match (map-get? drug-batches { batch-id: batch-id })
    batch-data (+ acc (get quantity batch-data))
    acc
  )
)

;; Mark batch as recalled
(define-private (mark-batch-recalled (batch-id uint))
  (match (map-get? drug-batches { batch-id: batch-id })
    batch-data
    (map-set drug-batches
      { batch-id: batch-id }
      (merge batch-data { recall-status: true, status: STATUS_RECALLED })
    )
    false
  )
)
