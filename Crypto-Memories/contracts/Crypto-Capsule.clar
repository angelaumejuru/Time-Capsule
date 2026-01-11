;; TimeCapsule: Blockchain-Based Digital Memory Vault Contract
;; 
;; This smart contract enables users to create time-locked digital memories that automatically
;; become accessible after a predetermined blockchain height. Each capsule can store encrypted
;; content with full metadata, support both public discovery and private sharing modes, and
;; maintain comprehensive access logs. The system enforces storage quotas and provides
;; administrative controls for platform configuration.

;; Contract administrator with configuration privileges
(define-constant contract-administrator tx-sender)

;; Error codes for operation failures
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-CAPSULE-ALREADY-ACCESSED (err u101))
(define-constant ERR-TIME-LOCK-NOT-EXPIRED (err u102))
(define-constant ERR-CAPSULE-DOES-NOT-EXIST (err u103))
(define-constant ERR-PERMISSION-DENIED (err u104))
(define-constant ERR-INVALID-PARAMETER (err u105))
(define-constant ERR-NOT-CAPSULE-CREATOR (err u106))
(define-constant ERR-NO-PUBLIC-CAPSULES-AVAILABLE (err u107))
(define-constant ERR-USER-QUOTA-LIMIT-REACHED (err u108))
(define-constant ERR-REQUIRED-CONTENT-MISSING (err u109))
(define-constant ERR-INVALID-RECIPIENT-ADDRESS (err u110))
(define-constant ERR-VALUE-OUT-OF-BOUNDS (err u111))

;; Platform configuration parameters
(define-data-var min-time-lock-blocks uint u1)
(define-data-var max-time-lock-blocks uint u52560)
(define-data-var max-capsules-per-user uint u127)

;; System-wide state variables
(define-data-var capsule-counter uint u0)
(define-data-var random-seed uint u1)

;; Primary capsule data storage maps
(define-map capsule-to-creator uint principal)
(define-map capsule-to-content-hash uint (string-ascii 256))
(define-map capsule-to-unlock-height uint uint)
(define-map capsule-to-privacy-mode uint bool)
(define-map capsule-to-viewed-status uint bool)
(define-map capsule-to-recipient uint principal)
(define-map capsule-to-has-recipient uint bool)
(define-map capsule-to-is-active uint bool)

;; Capsule metadata storage maps
(define-map capsule-to-title uint (string-ascii 256))
(define-map capsule-to-description uint (string-ascii 1024))
(define-map capsule-to-content-type uint (string-ascii 64))
(define-map capsule-to-creation-height uint uint)

;; User capsule ownership index
(define-map user-to-capsule-list principal (list 127 uint))

;; Adds a capsule to user's ownership list with quota enforcement
(define-private (add-capsule-to-user-list (user-principal principal) (capsule-identifier uint))
  (let (
    (current-capsule-list (default-to (list) (map-get? user-to-capsule-list user-principal)))
    (current-quota-limit (var-get max-capsules-per-user))
  )
    (if (>= (len current-capsule-list) current-quota-limit)
      false
      (begin
        (map-set user-to-capsule-list user-principal 
          (unwrap! (as-max-len? (append current-capsule-list capsule-identifier) u127) false))
        true
      )
    )
  )
)

;; Generates pseudo-random number using linear congruential generator
(define-private (get-next-random-number)
  (let ((current-seed-value (var-get random-seed)))
    (var-set random-seed (+ (* current-seed-value u37) (+ block-height u17)))
    (var-get random-seed)
  )
)

;; Checks whether a capsule is eligible for public discovery
(define-private (check-capsule-discoverable (capsule-identifier uint))
  (let (
    (capsule-is-active (default-to false (map-get? capsule-to-is-active capsule-identifier)))
    (unlock-at-height (default-to u0 (map-get? capsule-to-unlock-height capsule-identifier)))
    (capsule-is-private (default-to true (map-get? capsule-to-privacy-mode capsule-identifier)))
  )
    (and 
      capsule-is-active
      (>= block-height unlock-at-height)
      (not capsule-is-private)
    )
  )
)

;; Constructs complete capsule data structure from storage
(define-private (build-capsule-data (capsule-identifier uint))
  {
    creator-address: (default-to tx-sender (map-get? capsule-to-creator capsule-identifier)),
    content-hash-fingerprint: (default-to "" (map-get? capsule-to-content-hash capsule-identifier)),
    unlock-at-block-height: (default-to u0 (map-get? capsule-to-unlock-height capsule-identifier)),
    is-private-capsule: (default-to false (map-get? capsule-to-privacy-mode capsule-identifier)),
    has-been-accessed: (default-to false (map-get? capsule-to-viewed-status capsule-identifier)),
    designated-viewer-address: (default-to tx-sender (map-get? capsule-to-recipient capsule-identifier)),
    has-designated-viewer-set: (default-to false (map-get? capsule-to-has-recipient capsule-identifier)),
    is-active-capsule: (default-to false (map-get? capsule-to-is-active capsule-identifier))
  }
)

;; Constructs capsule metadata structure from storage
(define-private (build-capsule-metadata (capsule-identifier uint))
  {
    display-title: (default-to "" (map-get? capsule-to-title capsule-identifier)),
    detailed-description: (default-to "" (map-get? capsule-to-description capsule-identifier)),
    content-format-type: (default-to "" (map-get? capsule-to-content-type capsule-identifier)),
    created-at-block-height: (default-to u0 (map-get? capsule-to-creation-height capsule-identifier))
  }
)

;; Verifies that string input contains non-empty content
(define-private (check-string-not-empty (text-input (string-ascii 1024)))
  (not (is-eq text-input ""))
)

;; Validates recipient principal when designated viewer is enabled
(define-private (check-valid-recipient (recipient-principal principal) (has-recipient-flag bool))
  (if has-recipient-flag
    (not (is-eq recipient-principal 'SP000000000000000000002Q6VF78))
    true
  )
)

;; Creates a new time-locked memory capsule with complete metadata and access controls
(define-public (create-memory-capsule 
  (content-hash-input (string-ascii 256)) 
  (title-input (string-ascii 256))
  (description-input (string-ascii 1024))
  (content-type-input (string-ascii 64))
  (lock-duration uint)
  (is-private bool)
  (viewer-principal principal)
  (has-designated-viewer bool))
  (begin
    ;; Validate lock duration is within allowed range
    (asserts! 
      (and 
        (>= lock-duration (var-get min-time-lock-blocks)) 
        (<= lock-duration (var-get max-time-lock-blocks))
      ) 
      ERR-INVALID-PARAMETER
    )
    
    ;; Ensure all required fields have content
    (asserts! (check-string-not-empty content-hash-input) ERR-REQUIRED-CONTENT-MISSING)
    (asserts! (check-string-not-empty title-input) ERR-REQUIRED-CONTENT-MISSING)
    (asserts! (check-string-not-empty description-input) ERR-REQUIRED-CONTENT-MISSING)
    (asserts! (check-string-not-empty content-type-input) ERR-REQUIRED-CONTENT-MISSING)
    
    ;; Validate recipient address when applicable
    (asserts! 
      (check-valid-recipient viewer-principal has-designated-viewer) 
      ERR-INVALID-RECIPIENT-ADDRESS
    )
    
    (let (
      (new-capsule-identifier (var-get capsule-counter))
      (calculated-unlock-height (+ block-height lock-duration))
    )
      ;; Store primary capsule data
      (map-set capsule-to-creator new-capsule-identifier tx-sender)
      (map-set capsule-to-content-hash new-capsule-identifier content-hash-input)
      (map-set capsule-to-unlock-height new-capsule-identifier calculated-unlock-height)
      (map-set capsule-to-privacy-mode new-capsule-identifier is-private)
      (map-set capsule-to-viewed-status new-capsule-identifier false)
      (map-set capsule-to-recipient new-capsule-identifier viewer-principal)
      (map-set capsule-to-has-recipient new-capsule-identifier has-designated-viewer)
      (map-set capsule-to-is-active new-capsule-identifier true)
      
      ;; Store capsule metadata
      (map-set capsule-to-title new-capsule-identifier title-input)
      (map-set capsule-to-description new-capsule-identifier description-input)
      (map-set capsule-to-content-type new-capsule-identifier content-type-input)
      (map-set capsule-to-creation-height new-capsule-identifier block-height)
      
      ;; Add capsule to user's collection with quota verification
      (asserts! 
        (add-capsule-to-user-list tx-sender new-capsule-identifier) 
        ERR-USER-QUOTA-LIMIT-REACHED
      )
      
      ;; Increment global capsule counter
      (var-set capsule-counter (+ new-capsule-identifier u1))
      (ok new-capsule-identifier)
    )
  )
)

;; Unlocks and grants access to a capsule after time lock expires
(define-public (unlock-memory-capsule (capsule-identifier uint))
  (let (
    (capsule-is-active (default-to false (map-get? capsule-to-is-active capsule-identifier)))
    (unlock-at-height (default-to u0 (map-get? capsule-to-unlock-height capsule-identifier)))
    (capsule-is-private (default-to false (map-get? capsule-to-privacy-mode capsule-identifier)))
    (creator-principal (default-to tx-sender (map-get? capsule-to-creator capsule-identifier)))
    (has-recipient-flag (default-to false (map-get? capsule-to-has-recipient capsule-identifier)))
    (recipient-principal (default-to tx-sender (map-get? capsule-to-recipient capsule-identifier)))
  )
    ;; Verify capsule exists and is active
    (asserts! capsule-is-active ERR-CAPSULE-DOES-NOT-EXIST)
    
    ;; Verify time lock has expired
    (asserts! (>= block-height unlock-at-height) ERR-TIME-LOCK-NOT-EXPIRED)
    
    ;; Apply privacy-based access control
    (if capsule-is-private
      (begin
        ;; Verify caller has permission to access private capsule
        (asserts! 
          (or
            (is-eq tx-sender creator-principal)
            (and has-recipient-flag (is-eq tx-sender recipient-principal))
          )
          ERR-PERMISSION-DENIED
        )
        
        ;; Mark as viewed if accessed by non-creator
        (if (not (is-eq tx-sender creator-principal))
          (map-set capsule-to-viewed-status capsule-identifier true)
          true
        )
        (ok true)
      )
      
      ;; Grant access to public capsule and mark as viewed
      (begin
        (map-set capsule-to-viewed-status capsule-identifier true)
        (ok true)
      )
    )
  )
)

;; Deactivates a capsule, removing it from discovery and access
(define-public (deactivate-capsule (capsule-identifier uint))
  (let ((creator-principal (default-to tx-sender (map-get? capsule-to-creator capsule-identifier))))
    ;; Verify caller is the capsule creator
    (asserts! (is-eq tx-sender creator-principal) ERR-NOT-CAPSULE-CREATOR)
    
    ;; Set capsule as inactive
    (map-set capsule-to-is-active capsule-identifier false)
    (ok true)
  )
)

;; Clears the viewed status flag for a capsule
(define-public (reset-access-history (capsule-identifier uint))
  (let ((creator-principal (default-to tx-sender (map-get? capsule-to-creator capsule-identifier))))
    ;; Verify caller is the capsule creator
    (asserts! (is-eq tx-sender creator-principal) ERR-NOT-CAPSULE-CREATOR)
    
    ;; Reset viewed status
    (map-set capsule-to-viewed-status capsule-identifier false)
    (ok true)
  )
)

;; Returns capsule data if it meets public discovery criteria
(define-read-only (get-discoverable-capsule (capsule-identifier uint))
  (if (check-capsule-discoverable capsule-identifier)
    (some (build-capsule-data capsule-identifier))
    none
  )
)

;; Searches for a discoverable capsule at a specific offset
(define-private (find-capsule-at-offset (search-offset uint))
  (let (
    (random-number (get-next-random-number))
    (candidate-capsule-id (mod (+ random-number search-offset) (var-get capsule-counter)))
  )
    (if (check-capsule-discoverable candidate-capsule-id)
      candidate-capsule-id
      u0
    )
  )
)

;; Discovers a random public capsule using multi-attempt search strategy
(define-public (discover-random-capsule)
  (let ((total-capsules (var-get capsule-counter)))
    ;; Ensure at least one capsule exists
    (asserts! (> total-capsules u0) ERR-CAPSULE-DOES-NOT-EXIST)
    
    ;; Perform five search attempts with different offsets
    (let (
      (first-attempt (find-capsule-at-offset u0))
      (second-attempt (find-capsule-at-offset u1))
      (third-attempt (find-capsule-at-offset u2))
      (fourth-attempt (find-capsule-at-offset u3))
      (fifth-attempt (find-capsule-at-offset u4))
    )
      ;; Return first successful match
      (if (> first-attempt u0)
        (ok first-attempt)
        (if (> second-attempt u0)
          (ok second-attempt)
          (if (> third-attempt u0)
            (ok third-attempt)
            (if (> fourth-attempt u0)
              (ok fourth-attempt)
              (if (> fifth-attempt u0)
                (ok fifth-attempt)
                ERR-NO-PUBLIC-CAPSULES-AVAILABLE
              )
            )
          )
        )
      )
    )
  )
)

;; Retrieves complete capsule data and metadata with access control enforcement
(define-read-only (retrieve-capsule-details (capsule-identifier uint))
  (let (
    (capsule-is-active (default-to false (map-get? capsule-to-is-active capsule-identifier)))
    (unlock-at-height (default-to u0 (map-get? capsule-to-unlock-height capsule-identifier)))
    (capsule-is-private (default-to false (map-get? capsule-to-privacy-mode capsule-identifier)))
    (creator-principal (default-to tx-sender (map-get? capsule-to-creator capsule-identifier)))
    (has-recipient-flag (default-to false (map-get? capsule-to-has-recipient capsule-identifier)))
    (recipient-principal (default-to tx-sender (map-get? capsule-to-recipient capsule-identifier)))
  )
    ;; Verify capsule exists and is active
    (asserts! capsule-is-active ERR-CAPSULE-DOES-NOT-EXIST)
    
    ;; Verify time lock has expired
    (asserts! (>= block-height unlock-at-height) ERR-TIME-LOCK-NOT-EXPIRED)
    
    ;; Apply privacy-based access control
    (if capsule-is-private
      (if 
        (or
          (is-eq tx-sender creator-principal)
          (and has-recipient-flag (is-eq tx-sender recipient-principal))
        )
        (ok {
          record-data: (build-capsule-data capsule-identifier),
          metadata-info: (build-capsule-metadata capsule-identifier)
        })
        ERR-PERMISSION-DENIED
      )
      
      ;; Return data for public capsules
      (ok {
        record-data: (build-capsule-data capsule-identifier),
        metadata-info: (build-capsule-metadata capsule-identifier)
      })
    )
  )
)

;; Returns total number of capsules created in the system
(define-read-only (query-total-capsules)
  (ok (var-get capsule-counter))
)

;; Checks lock status and calculates remaining time until unlock
(define-read-only (query-lock-status (capsule-identifier uint))
  (let (
    (capsule-is-active (default-to false (map-get? capsule-to-is-active capsule-identifier)))
    (unlock-at-height (default-to u0 (map-get? capsule-to-unlock-height capsule-identifier)))
  )
    (if capsule-is-active
      (ok {
        is-unlocked: (>= block-height unlock-at-height),
        blocks-until-unlock: (if (>= block-height unlock-at-height)
          u0
          (- unlock-at-height block-height)
        )
      })
      ERR-CAPSULE-DOES-NOT-EXIST
    )
  )
)

;; Returns complete list of capsules created by a specific user
(define-read-only (query-user-capsule-list (user-principal principal))
  (ok (default-to (list) (map-get? user-to-capsule-list user-principal)))
)

;; Returns minimum allowed time lock duration in blocks
(define-read-only (query-minimum-lock-period)
  (ok (var-get min-time-lock-blocks))
)

;; Returns maximum allowed time lock duration in blocks
(define-read-only (query-maximum-lock-period)
  (ok (var-get max-time-lock-blocks))
)

;; Returns maximum capsules allowed per user
(define-read-only (query-user-quota-limit)
  (ok (var-get max-capsules-per-user))
)

;; Returns complete system configuration as a single data structure
(define-read-only (query-system-configuration)
  (ok {
    minimum-lock-duration: (var-get min-time-lock-blocks),
    maximum-lock-duration: (var-get max-time-lock-blocks),
    maximum-capsules-per-user: (var-get max-capsules-per-user)
  })
)

;; Updates minimum time lock duration with validation
(define-public (update-minimum-lock-period (new-minimum-value uint))
  (begin
    (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (> new-minimum-value u0) ERR-VALUE-OUT-OF-BOUNDS)
    (asserts! (<= new-minimum-value (var-get max-time-lock-blocks)) ERR-VALUE-OUT-OF-BOUNDS)
    (var-set min-time-lock-blocks new-minimum-value)
    (ok true)
  )
)

;; Updates maximum time lock duration with validation
(define-public (update-maximum-lock-period (new-maximum-value uint))
  (begin
    (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (>= new-maximum-value (var-get min-time-lock-blocks)) ERR-VALUE-OUT-OF-BOUNDS)
    (asserts! (> new-maximum-value u0) ERR-VALUE-OUT-OF-BOUNDS)
    (var-set max-time-lock-blocks new-maximum-value)
    (ok true)
  )
)

;; Updates per-user capsule quota with validation
(define-public (update-user-quota-limit (new-quota-value uint))
  (begin
    (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (and (> new-quota-value u0) (<= new-quota-value u127)) ERR-VALUE-OUT-OF-BOUNDS)
    (var-set max-capsules-per-user new-quota-value)
    (ok true)
  )
)

;; Updates all system configuration parameters atomically with cross-validation
(define-public (configure-system-parameters (new-min-value uint) (new-max-value uint) (new-quota-value uint))
  (begin
    (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Validate all parameters meet requirements
    (asserts! (> new-min-value u0) ERR-VALUE-OUT-OF-BOUNDS)
    (asserts! (> new-max-value u0) ERR-VALUE-OUT-OF-BOUNDS)
    (asserts! (<= new-min-value new-max-value) ERR-VALUE-OUT-OF-BOUNDS)
    (asserts! (and (> new-quota-value u0) (<= new-quota-value u127)) ERR-VALUE-OUT-OF-BOUNDS)
    
    ;; Apply all configuration changes together
    (var-set min-time-lock-blocks new-min-value)
    (var-set max-time-lock-blocks new-max-value)
    (var-set max-capsules-per-user new-quota-value)
    (ok true)
  )
)