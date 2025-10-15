;; Multi-Party Digital Agreement Smart Contract
;; A blockchain-based system for creating, negotiating, and executing legally-binding
;; digital contracts with multi-signature support, automated escrow, version control,
;; and comprehensive audit trails for secure business agreements

;; Platform owner principal - set at deployment
(define-constant platform-owner tx-sender)

;; Business rule constraints
(define-constant maximum-parties-per-agreement u10)
(define-constant minimum-agreement-duration-blocks u86400)
(define-constant platform-fee-ceiling-bps u1000)
(define-constant administrative-time-floor u3600)

;; Authorization errors
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-UNAUTHORIZED-ACCESS (err u102))
(define-constant ERR-INVALID-STATE (err u103))
(define-constant ERR-ALREADY-SIGNED (err u104))
(define-constant ERR-INVALID-AMOUNT (err u105))
(define-constant ERR-AGREEMENT-EXPIRED (err u106))
(define-constant ERR-INSUFFICIENT-BALANCE (err u107))
(define-constant ERR-INVALID-PARTICIPANT (err u108))
(define-constant ERR-AGREEMENT-FINALIZED (err u109))
(define-constant ERR-INVALID-REVISION (err u110))

;; Input validation errors
(define-constant ERR-INVALID-TITLE (err u400))
(define-constant ERR-INVALID-PARTICIPANTS-COUNT (err u401))
(define-constant ERR-TOO-MANY-PARTICIPANTS (err u402))
(define-constant ERR-INVALID-REQUIRED-SIGNATURES (err u403))
(define-constant ERR-SIGNATURES-EXCEED-PARTICIPANTS (err u404))
(define-constant ERR-DURATION-TOO-SHORT (err u405))
(define-constant ERR-FEE-TOO-HIGH (err u500))
(define-constant ERR-DURATION-TOO-SHORT-ADMIN (err u501))
(define-constant ERR-INVALID-DESCRIPTION (err u502))
(define-constant ERR-INVALID-TERMS (err u503))
(define-constant ERR-INVALID-SIGNATURE (err u504))
(define-constant ERR-INVALID-CHANGE-DESCRIPTION (err u505))

;; Agreement lifecycle status codes
(define-constant status-draft u1)
(define-constant status-negotiating u2)
(define-constant status-awaiting-signatures u3)
(define-constant status-partially-executed u4)
(define-constant status-fully-executed u5)
(define-constant status-completed u6)
(define-constant status-terminated u7)
(define-constant status-lapsed u8)

;; Platform state variables
(define-data-var agreement-id-counter uint u0)
(define-data-var platform-fee-bps uint u250)
(define-data-var minimum-duration-blocks uint minimum-agreement-duration-blocks)

;; Primary agreement records storage
(define-map agreements
  uint
  {
    initiator: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    parties: (list 10 principal),
    signatures-required: uint,
    signatures-collected: uint,
    status: uint,
    value: uint,
    created-at: uint,
    expires-at: uint,
    version: uint,
    execution-deadline: uint
  }
)

;; Party participation tracking
(define-map party-participation
  { agreement-id: uint, party: principal }
  {
    has-signed: bool,
    signed-at: uint,
    role: (string-ascii 50),
    can-edit: bool
  }
)

;; Legal document storage
(define-map legal-documents
  uint
  {
    content-hash: (buff 32),
    full-text: (string-ascii 1000),
    author: principal,
    created-at: uint,
    is-current: bool
  }
)

;; Version history tracking
(define-map version-history
  { agreement-id: uint, version: uint }
  {
    content-hash: (buff 32),
    author: principal,
    created-at: uint,
    change-notes: (string-ascii 200),
    approved-by: (list 10 principal)
  }
)

;; Digital signature records
(define-map digital-signatures
  { agreement-id: uint, signer: principal }
  {
    signature-hash: (buff 64),
    signed-at: uint,
    document-version: uint
  }
)

;; Escrow balance tracking
(define-map escrow-balances
  { agreement-id: uint, depositor: principal }
  uint
)

;; Platform metrics
(define-map analytics
  (string-ascii 30)
  uint
)

;; Validates description length and content
(define-private (validate-description (desc (string-ascii 500)))
  (and (> (len desc) u0) (<= (len desc) u500))
)

;; Validates monetary amounts are within acceptable range
(define-private (validate-amount (amount uint))
  (and (>= amount u0) (<= amount u340282366920938463463374607431768211455))
)

;; Validates legal terms format and length
(define-private (validate-terms (terms (string-ascii 1000)))
  (and (> (len terms) u0) (<= (len terms) u1000))
)

;; Validates change description format
(define-private (validate-change-notes (notes (string-ascii 200)))
  (and (> (len notes) u0) (<= (len notes) u200))
)

;; Validates signature data format
(define-private (validate-signature-format (sig (buff 64)))
  (is-eq (len sig) u64)
)

;; Validates payment amounts are positive and valid
(define-private (validate-payment-amount (amount uint))
  (and (> amount u0) (<= amount u340282366920938463463374607431768211455))
)

;; Checks if caller initiated the agreement
(define-private (is-initiator (agreement-id uint))
  (match (map-get? agreements agreement-id)
    agreement (is-eq tx-sender (get initiator agreement))
    false
  )
)

;; Checks if caller is a registered party
(define-private (is-registered-party (agreement-id uint) (party principal))
  (is-some (map-get? party-participation { agreement-id: agreement-id, party: party }))
)

;; Checks if caller has editing privileges
(define-private (can-modify-agreement (agreement-id uint))
  (match (map-get? party-participation { agreement-id: agreement-id, party: tx-sender })
    party-info (get can-edit party-info)
    false
  )
)

;; Returns current blockchain timestamp
(define-private (get-block-time)
  block-height
)

;; Checks if agreement has passed expiration time
(define-private (has-expired (agreement-id uint))
  (match (map-get? agreements agreement-id)
    agreement (> (get-block-time) (get expires-at agreement))
    false
  )
)

;; Calculates platform fee from base amount
(define-private (compute-platform-fee (base uint))
  (/ (* base (var-get platform-fee-bps)) u10000)
)

;; Updates platform statistics counter
(define-private (increment-metric (metric (string-ascii 30)) (increment uint))
  (let ((current (default-to u0 (map-get? analytics metric))))
    (map-set analytics metric (+ current increment))
  )
)

;; Creates new digital agreement with validation and initialization
(define-public (create-agreement 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (parties (list 10 principal))
  (signatures-needed uint)
  (value uint)
  (duration uint)
  (terms (string-ascii 1000))
)
  (let 
    (
      (new-id (+ (var-get agreement-id-counter) u1))
      (now (get-block-time))
      (expiration (+ now duration))
      (terms-hash (sha256 (unwrap-panic (to-consensus-buff? terms))))
      (party-count (len parties))
    )
    ;; Validate all inputs
    (asserts! (> (len title) u0) ERR-INVALID-TITLE)
    (asserts! (validate-description description) ERR-INVALID-DESCRIPTION)
    (asserts! (> party-count u0) ERR-INVALID-PARTICIPANTS-COUNT)
    (asserts! (<= party-count maximum-parties-per-agreement) ERR-TOO-MANY-PARTICIPANTS)
    (asserts! (> signatures-needed u0) ERR-INVALID-REQUIRED-SIGNATURES)
    (asserts! (<= signatures-needed party-count) ERR-SIGNATURES-EXCEED-PARTICIPANTS)
    (asserts! (>= duration (var-get minimum-duration-blocks)) ERR-DURATION-TOO-SHORT)
    (asserts! (validate-amount value) ERR-INVALID-AMOUNT)
    (asserts! (validate-terms terms) ERR-INVALID-TERMS)
    
    ;; Store agreement record
    (map-set agreements new-id
      {
        initiator: tx-sender,
        title: title,
        description: description,
        parties: parties,
        signatures-required: signatures-needed,
        signatures-collected: u0,
        status: status-draft,
        value: value,
        created-at: now,
        expires-at: expiration,
        version: u0,
        execution-deadline: (+ expiration u86400)
      }
    )
    
    ;; Store legal documentation
    (map-set legal-documents new-id
      {
        content-hash: terms-hash,
        full-text: terms,
        author: tx-sender,
        created-at: now,
        is-current: true
      }
    )
    
    ;; Initialize all party records
    (try! (fold initialize-party parties (ok new-id)))
    
    ;; Update platform state
    (var-set agreement-id-counter new-id)
    (increment-metric "total-agreements" u1)
    
    (ok new-id)
  )
)

;; Initializes participation record for each party
(define-private (initialize-party (party principal) (result (response uint uint)))
  (match result
    id
    (begin
      (map-set party-participation 
        { agreement-id: id, party: party }
        {
          has-signed: false,
          signed-at: u0,
          role: "participant",
          can-edit: (is-eq party tx-sender)
        }
      )
      (ok id)
    )
    error (err error)
  )
)

;; Updates agreement lifecycle status
(define-public (update-status (agreement-id uint) (new-status uint))
  (let ((agreement (unwrap! (map-get? agreements agreement-id) ERR-NOT-FOUND)))
    (asserts! (is-initiator agreement-id) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (<= new-status u8) ERR-INVALID-STATE)
    
    (map-set agreements agreement-id
      (merge agreement { status: new-status })
    )
    (ok true)
  )
)

;; Proposes new version with updated terms
(define-public (propose-revision 
  (agreement-id uint)
  (updated-terms (string-ascii 1000))
  (change-notes (string-ascii 200))
)
  (let 
    (
      (agreement (unwrap! (map-get? agreements agreement-id) ERR-NOT-FOUND))
      (current-ver (get version agreement))
      (next-ver (+ current-ver u1))
      (terms-hash (sha256 (unwrap-panic (to-consensus-buff? updated-terms))))
    )
    (asserts! (can-modify-agreement agreement-id) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (not (has-expired agreement-id)) ERR-AGREEMENT-EXPIRED)
    (asserts! (< (get status agreement) status-fully-executed) ERR-AGREEMENT-FINALIZED)
    (asserts! (validate-terms updated-terms) ERR-INVALID-TERMS)
    (asserts! (validate-change-notes change-notes) ERR-INVALID-CHANGE-DESCRIPTION)
    
    ;; Record version history
    (map-set version-history 
      { agreement-id: agreement-id, version: next-ver }
      {
        content-hash: terms-hash,
        author: tx-sender,
        created-at: (get-block-time),
        change-notes: change-notes,
        approved-by: (list tx-sender)
      }
    )
    
    ;; Update agreement record
    (map-set agreements agreement-id
      (merge agreement 
        { 
          version: next-ver,
          signatures-collected: u0,
          status: status-negotiating
        }
      )
    )
    
    ;; Update legal document
    (map-set legal-documents agreement-id
      {
        content-hash: terms-hash,
        full-text: updated-terms,
        author: tx-sender,
        created-at: (get-block-time),
        is-current: true
      }
    )
    
    ;; Reset all signatures
    (try! (fold clear-party-signature (get parties agreement) (ok agreement-id)))
    
    (ok next-ver)
  )
)

;; Clears signature status for party after revision
(define-private (clear-party-signature (party principal) (result (response uint uint)))
  (match result
    id
    (begin
      (map-set party-participation 
        { agreement-id: id, party: party }
        (merge 
          (default-to 
            { has-signed: false, signed-at: u0, role: "participant", can-edit: false }
            (map-get? party-participation { agreement-id: id, party: party })
          )
          { has-signed: false, signed-at: u0 }
        )
      )
      (ok id)
    )
    error (err error)
  )
)

;; Applies digital signature to agreement
(define-public (apply-signature (agreement-id uint) (signature-data (buff 64)))
  (let 
    (
      (agreement (unwrap! (map-get? agreements agreement-id) ERR-NOT-FOUND))
      (party-info (unwrap! 
        (map-get? party-participation { agreement-id: agreement-id, party: tx-sender })
        ERR-INVALID-PARTICIPANT
      ))
      (current-sigs (get signatures-collected agreement))
      (required-sigs (get signatures-required agreement))
    )
    (asserts! (not (get has-signed party-info)) ERR-ALREADY-SIGNED)
    (asserts! (not (has-expired agreement-id)) ERR-AGREEMENT-EXPIRED)
    (asserts! (>= (get status agreement) status-awaiting-signatures) ERR-INVALID-STATE)
    (asserts! (validate-signature-format signature-data) ERR-INVALID-SIGNATURE)
    
    ;; Store digital signature
    (map-set digital-signatures
      { agreement-id: agreement-id, signer: tx-sender }
      {
        signature-hash: signature-data,
        signed-at: (get-block-time),
        document-version: (get version agreement)
      }
    )
    
    ;; Update party status
    (map-set party-participation
      { agreement-id: agreement-id, party: tx-sender }
      (merge party-info 
        { 
          has-signed: true, 
          signed-at: (get-block-time) 
        }
      )
    )
    
    ;; Update agreement signature count and status
    (let ((new-sig-count (+ current-sigs u1)))
      (map-set agreements agreement-id
        (merge agreement 
          { 
            signatures-collected: new-sig-count,
            status: (if (>= new-sig-count required-sigs)
                       status-fully-executed
                       status-partially-executed)
          }
        )
      )
      
      (increment-metric "total-signatures" u1)
      
      (ok new-sig-count)
    )
  )
)

;; Deposits payment into escrow
(define-public (deposit-to-escrow (agreement-id uint))
  (let 
    (
      (agreement (unwrap! (map-get? agreements agreement-id) ERR-NOT-FOUND))
      (payment (get value agreement))
    )
    (asserts! (is-registered-party agreement-id tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (> payment u0) ERR-INVALID-AMOUNT)
    (asserts! (is-eq (get status agreement) status-fully-executed) ERR-INVALID-STATE)
    
    ;; Transfer to contract escrow
    (try! (stx-transfer? payment tx-sender (as-contract tx-sender)))
    
    ;; Record deposit
    (map-set escrow-balances
      { agreement-id: agreement-id, depositor: tx-sender }
      payment
    )
    
    (increment-metric "escrow-deposits" u1)
    (ok true)
  )
)

;; Executes fully signed agreement and distributes funds
(define-public (execute-agreement (agreement-id uint))
  (let ((agreement (unwrap! (map-get? agreements agreement-id) ERR-NOT-FOUND)))
    (asserts! (is-initiator agreement-id) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get status agreement) status-fully-executed) ERR-INVALID-STATE)
    (asserts! (not (has-expired agreement-id)) ERR-AGREEMENT-EXPIRED)
    
    ;; Process fee and payment
    (let 
      (
        (total (get value agreement))
        (fee (compute-platform-fee total))
        (payout (- total fee))
      )
      (and (> fee u0)
           (try! (as-contract (stx-transfer? fee tx-sender platform-owner))))
      
      ;; Distribute to initiator
      (and (> payout u0)
           (try! (as-contract (stx-transfer? payout tx-sender (get initiator agreement)))))
    )
    
    ;; Mark as completed
    (map-set agreements agreement-id
      (merge agreement { status: status-completed })
    )
    
    (increment-metric "completed-agreements" u1)
    (ok true)
  )
)

;; Terminates agreement before completion
(define-public (terminate-agreement (agreement-id uint))
  (let ((agreement (unwrap! (map-get? agreements agreement-id) ERR-NOT-FOUND)))
    (asserts! (is-initiator agreement-id) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (< (get status agreement) status-fully-executed) ERR-AGREEMENT-FINALIZED)
    
    (map-set agreements agreement-id
      (merge agreement { status: status-terminated })
    )
    
    (ok true)
  )
)

;; Retrieves agreement details
(define-read-only (get-agreement (agreement-id uint))
  (map-get? agreements agreement-id)
)

;; Retrieves legal document
(define-read-only (get-legal-document (agreement-id uint))
  (map-get? legal-documents agreement-id)
)

;; Retrieves party participation details
(define-read-only (get-party-info (agreement-id uint) (party principal))
  (map-get? party-participation { agreement-id: agreement-id, party: party })
)

;; Retrieves signature record
(define-read-only (get-signature (agreement-id uint) (signer principal))
  (map-get? digital-signatures { agreement-id: agreement-id, signer: signer })
)

;; Retrieves version history
(define-read-only (get-version (agreement-id uint) (version uint))
  (map-get? version-history { agreement-id: agreement-id, version: version })
)

;; Retrieves escrow balance
(define-read-only (get-escrow-balance (agreement-id uint) (depositor principal))
  (map-get? escrow-balances { agreement-id: agreement-id, depositor: depositor })
)

;; Retrieves platform metric
(define-read-only (get-metric (metric (string-ascii 30)))
  (map-get? analytics metric)
)

;; Returns total agreement count
(define-read-only (get-total-agreements)
  (var-get agreement-id-counter)
)

;; Checks if agreement is ready for execution
(define-read-only (is-executable (agreement-id uint))
  (match (map-get? agreements agreement-id)
    agreement
    (and 
      (is-eq (get status agreement) status-fully-executed)
      (not (has-expired agreement-id))
    )
    false
  )
)

;; Updates platform fee rate (owner only)
(define-public (set-platform-fee (new-fee-bps uint))
  (begin
    (asserts! (is-eq tx-sender platform-owner) ERR-OWNER-ONLY)
    (asserts! (<= new-fee-bps platform-fee-ceiling-bps) ERR-FEE-TOO-HIGH)
    (var-set platform-fee-bps new-fee-bps)
    (ok true)
  )
)

;; Updates minimum duration requirement (owner only)
(define-public (set-minimum-duration (new-minimum uint))
  (begin
    (asserts! (is-eq tx-sender platform-owner) ERR-OWNER-ONLY)
    (asserts! (>= new-minimum administrative-time-floor) ERR-DURATION-TOO-SHORT-ADMIN)
    (var-set minimum-duration-blocks new-minimum)
    (ok true)
  )
)

;; Withdraws platform earnings (owner only)
(define-public (withdraw-earnings (amount uint))
  (begin
    (asserts! (is-eq tx-sender platform-owner) ERR-OWNER-ONLY)
    (asserts! (validate-payment-amount amount) ERR-INVALID-AMOUNT)
    (as-contract (stx-transfer? amount tx-sender platform-owner))
  )
)

;; Emergency termination (owner only)
(define-public (emergency-terminate (agreement-id uint))
  (let ((agreement (unwrap! (map-get? agreements agreement-id) ERR-NOT-FOUND)))
    (asserts! (is-eq tx-sender platform-owner) ERR-OWNER-ONLY)
    (asserts! (> agreement-id u0) ERR-INVALID-STATE)
    (asserts! (<= agreement-id (var-get agreement-id-counter)) ERR-NOT-FOUND)
    
    (map-set agreements agreement-id
      (merge agreement { status: status-terminated })
    )
    (ok true)
  )
)