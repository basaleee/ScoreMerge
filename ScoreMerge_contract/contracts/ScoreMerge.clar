;; title: ScoreMerge
;; version: 1.0.0
;; summary: Aggregates and normalizes reputation scores from decentralized platforms
;; description: A smart contract that collects reputation scores from various platforms,
;;              normalizes them using configurable weights, and produces a single synthetic
;;              reputation metric stored on-chain.

;; ========================================
;; TRAITS
;; ========================================

;; ========================================
;; CONSTANTS
;; ========================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PLATFORM-NOT-FOUND (err u101))
(define-constant ERR-PLATFORM-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-SCORE (err u103))
(define-constant ERR-INVALID-WEIGHT (err u104))
(define-constant ERR-USER-NOT-FOUND (err u105))
(define-constant ERR-PLATFORM-INACTIVE (err u106))
(define-constant ERR-NO-SCORES (err u107))

;; Score boundaries (scores are 0-10000, representing 0.00-100.00)
(define-constant MAX-SCORE u10000)
(define-constant MIN-SCORE u0)

;; Weight boundaries (weights are 0-1000, representing 0-100% with one decimal)
(define-constant MAX-WEIGHT u1000)
(define-constant MIN-WEIGHT u0)

;; Maximum platforms per user for aggregation
(define-constant MAX-PLATFORMS u20)

;; ========================================
;; DATA VARIABLES
;; ========================================

;; Contract administrator
(define-data-var contract-admin principal tx-sender)

;; Platform counter for unique IDs
(define-data-var platform-counter uint u0)

;; ========================================
;; DATA MAPS
;; ========================================

;; Platform registry: stores information about registered reputation platforms
(define-map platforms
  { platform-id: uint }
  {
    name: (string-ascii 64),
    oracle: principal,
    weight: uint,
    is-active: bool,
    min-score: uint,
    max-score: uint
  }
)

;; Platform name to ID lookup
(define-map platform-name-to-id
  { name: (string-ascii 64) }
  { platform-id: uint }
)

;; User scores per platform
(define-map user-platform-scores
  { user: principal, platform-id: uint }
  {
    raw-score: uint,
    normalized-score: uint,
    last-updated: uint
  }
)

;; Aggregated user scores (the synthetic metric)
(define-map user-aggregate-scores
  { user: principal }
  {
    aggregate-score: uint,
    total-platforms: uint,
    last-calculated: uint
  }
)

;; Authorized oracles that can submit scores
(define-map authorized-oracles
  { oracle: principal }
  { is-authorized: bool }
)

;; Track which platforms a user has scores from
(define-map user-platforms
  { user: principal, index: uint }
  { platform-id: uint }
)

;; Count of platforms per user
(define-map user-platform-count
  { user: principal }
  { count: uint }
)

;; ========================================
;; AUTHORIZATION FUNCTIONS
;; ========================================

;; Check if caller is admin
(define-private (is-admin)
  (is-eq tx-sender (var-get contract-admin))
)

;; Check if caller is authorized oracle
(define-private (is-authorized-oracle (oracle principal))
  (default-to false (get is-authorized (map-get? authorized-oracles { oracle: oracle })))
)

;; ========================================
;; ADMIN FUNCTIONS
;; ========================================

;; Transfer admin rights
(define-public (set-admin (new-admin principal))
  (begin
    (asserts! (is-admin) ERR-NOT-AUTHORIZED)
    (var-set contract-admin new-admin)
    (ok true)
  )
)

;; Authorize an oracle to submit scores
(define-public (authorize-oracle (oracle principal))
  (begin
    (asserts! (is-admin) ERR-NOT-AUTHORIZED)
    (map-set authorized-oracles { oracle: oracle } { is-authorized: true })
    (ok true)
  )
)

;; Revoke oracle authorization
(define-public (revoke-oracle (oracle principal))
  (begin
    (asserts! (is-admin) ERR-NOT-AUTHORIZED)
    (map-set authorized-oracles { oracle: oracle } { is-authorized: false })
    (ok true)
  )
)

;; ========================================
;; PLATFORM MANAGEMENT
;; ========================================

;; Register a new reputation platform
(define-public (register-platform
  (name (string-ascii 64))
  (oracle principal)
  (weight uint)
  (min-score uint)
  (max-score uint))
  (let
    (
      (platform-id (+ (var-get platform-counter) u1))
    )
    (asserts! (is-admin) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? platform-name-to-id { name: name })) ERR-PLATFORM-ALREADY-EXISTS)
    (asserts! (<= weight MAX-WEIGHT) ERR-INVALID-WEIGHT)
    (asserts! (< min-score max-score) ERR-INVALID-SCORE)

    (map-set platforms
      { platform-id: platform-id }
      {
        name: name,
        oracle: oracle,
        weight: weight,
        is-active: true,
        min-score: min-score,
        max-score: max-score
      }
    )
    (map-set platform-name-to-id { name: name } { platform-id: platform-id })
    (map-set authorized-oracles { oracle: oracle } { is-authorized: true })
    (var-set platform-counter platform-id)
    (ok platform-id)
  )
)

;; Update platform weight
(define-public (update-platform-weight (platform-id uint) (new-weight uint))
  (let
    (
      (platform (unwrap! (map-get? platforms { platform-id: platform-id }) ERR-PLATFORM-NOT-FOUND))
    )
    (asserts! (is-admin) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-weight MAX-WEIGHT) ERR-INVALID-WEIGHT)

    (map-set platforms
      { platform-id: platform-id }
      (merge platform { weight: new-weight })
    )
    (ok true)
  )
)

;; Activate/deactivate platform
(define-public (set-platform-active (platform-id uint) (is-active bool))
  (let
    (
      (platform (unwrap! (map-get? platforms { platform-id: platform-id }) ERR-PLATFORM-NOT-FOUND))
    )
    (asserts! (is-admin) ERR-NOT-AUTHORIZED)

    (map-set platforms
      { platform-id: platform-id }
      (merge platform { is-active: is-active })
    )
    (ok true)
  )
)

;; ========================================
;; SCORE SUBMISSION
;; ========================================

;; Normalize a raw score to the standard 0-10000 range
(define-private (normalize-score (raw-score uint) (min-score uint) (max-score uint))
  (let
    (
      (range (- max-score min-score))
      (adjusted-score (if (< raw-score min-score) u0 (- raw-score min-score)))
    )
    (if (is-eq range u0)
      u0
      (/ (* adjusted-score MAX-SCORE) range)
    )
  )
)

;; Submit a score for a user from an authorized oracle
(define-public (submit-score (user principal) (platform-id uint) (raw-score uint))
  (let
    (
      (platform (unwrap! (map-get? platforms { platform-id: platform-id }) ERR-PLATFORM-NOT-FOUND))
      (normalized (normalize-score raw-score (get min-score platform) (get max-score platform)))
      (current-count (default-to { count: u0 } (map-get? user-platform-count { user: user })))
      (existing-score (map-get? user-platform-scores { user: user, platform-id: platform-id }))
    )
    (asserts! (is-authorized-oracle tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active platform) ERR-PLATFORM-INACTIVE)
    (asserts! (and (>= raw-score (get min-score platform)) (<= raw-score (get max-score platform))) ERR-INVALID-SCORE)

    ;; If this is a new platform for the user, add to their platform list
    (if (is-none existing-score)
      (begin
        (map-set user-platforms
          { user: user, index: (get count current-count) }
          { platform-id: platform-id }
        )
        (map-set user-platform-count
          { user: user }
          { count: (+ (get count current-count) u1) }
        )
      )
      true
    )

    ;; Store the score
    (map-set user-platform-scores
      { user: user, platform-id: platform-id }
      {
        raw-score: raw-score,
        normalized-score: normalized,
        last-updated: stacks-block-height
      }
    )

    (ok normalized)
  )
)

;; ========================================
;; SCORE AGGREGATION
;; ========================================

;; Helper to get score contribution for a single platform
(define-private (get-platform-score-contribution (user principal) (platform-id uint))
  (let
    (
      (platform-data (map-get? platforms { platform-id: platform-id }))
      (score-data (map-get? user-platform-scores { user: user, platform-id: platform-id }))
    )
    (match platform-data
      platform
        (if (get is-active platform)
          (match score-data
            score
              { weighted-score: (* (get normalized-score score) (get weight platform)), weight: (get weight platform) }
            { weighted-score: u0, weight: u0 }
          )
          { weighted-score: u0, weight: u0 }
        )
      { weighted-score: u0, weight: u0 }
    )
  )
)

;; Calculate aggregate score for a user (iterates through their platforms)
(define-public (calculate-aggregate-score (user principal))
  (let
    (
      (count-data (map-get? user-platform-count { user: user }))
      (platform-count (default-to u0 (get count count-data)))
    )
    (asserts! (> platform-count u0) ERR-NO-SCORES)

    (let
      (
        (result (fold aggregate-score-fold
          (list u0 u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19)
          { user: user, total-weighted: u0, total-weight: u0, count: platform-count, processed: u0 }
        ))
        (final-score (if (> (get total-weight result) u0)
          (/ (get total-weighted result) (get total-weight result))
          u0
        ))
      )
      (map-set user-aggregate-scores
        { user: user }
        {
          aggregate-score: final-score,
          total-platforms: (get processed result),
          last-calculated: stacks-block-height
        }
      )
      (ok final-score)
    )
  )
)

;; Fold function for aggregating scores
(define-private (aggregate-score-fold
  (index uint)
  (state { user: principal, total-weighted: uint, total-weight: uint, count: uint, processed: uint }))
  (if (>= index (get count state))
    state
    (let
      (
        (user (get user state))
        (platform-entry (map-get? user-platforms { user: user, index: index }))
      )
      (match platform-entry
        entry
          (let
            (
              (contribution (get-platform-score-contribution user (get platform-id entry)))
            )
            {
              user: user,
              total-weighted: (+ (get total-weighted state) (get weighted-score contribution)),
              total-weight: (+ (get total-weight state) (get weight contribution)),
              count: (get count state),
              processed: (+ (get processed state) u1)
            }
          )
        state
      )
    )
  )
)

;; ========================================
;; READ-ONLY FUNCTIONS
;; ========================================

;; Get platform information
(define-read-only (get-platform (platform-id uint))
  (map-get? platforms { platform-id: platform-id })
)

;; Get platform ID by name
(define-read-only (get-platform-id-by-name (name (string-ascii 64)))
  (map-get? platform-name-to-id { name: name })
)

;; Get user's score for a specific platform
(define-read-only (get-user-platform-score (user principal) (platform-id uint))
  (map-get? user-platform-scores { user: user, platform-id: platform-id })
)

;; Get user's aggregate score
(define-read-only (get-user-aggregate-score (user principal))
  (map-get? user-aggregate-scores { user: user })
)

;; Get number of platforms a user has scores from
(define-read-only (get-user-platform-count (user principal))
  (default-to { count: u0 } (map-get? user-platform-count { user: user }))
)

;; Check if an oracle is authorized
(define-read-only (is-oracle-authorized (oracle principal))
  (is-authorized-oracle oracle)
)

;; Get current admin
(define-read-only (get-admin)
  (var-get contract-admin)
)

;; Get total registered platforms
(define-read-only (get-total-platforms)
  (var-get platform-counter)
)

;; Get normalized score representation (converts internal score to percentage)
(define-read-only (score-to-percentage (score uint))
  {
    whole: (/ score u100),
    decimal: (mod score u100)
  }
)

;; Check if user has minimum reputation threshold
(define-read-only (meets-reputation-threshold (user principal) (threshold uint))
  (let
    (
      (aggregate (map-get? user-aggregate-scores { user: user }))
    )
    (match aggregate
      data (>= (get aggregate-score data) threshold)
      false
    )
  )
)
