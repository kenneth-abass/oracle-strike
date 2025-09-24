;; OracleStrike: Advanced Bitcoin Price Oracle & Prediction Platform
;;
;; Summary: A sophisticated decentralized prediction market enabling users to forecast Bitcoin price movements
;; with transparent oracle-based settlements and automatic reward distribution on Stacks blockchain.
;;
;; Description: OracleStrike revolutionizes Bitcoin price speculation by creating trustless prediction markets
;; where users can stake STX tokens on Bitcoin's price direction. The platform leverages verified oracles
;; for accurate price feeds, implements fair reward mechanics based on proportional stakes, and ensures
;; transparent market resolution. Each market represents a time-bounded prediction window with defined
;; start and end blocks, allowing participants to bet on whether Bitcoin's price will increase or decrease.
;; Winners receive proportional rewards minus platform fees, creating an engaging and profitable DeFi
;; experience built on Bitcoin's Layer 2 infrastructure.

;; CONSTANTS & ERROR CODES

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_PREDICTION (err u102))
(define-constant ERR_MARKET_INACTIVE (err u103))
(define-constant ERR_REWARDS_CLAIMED (err u104))
(define-constant ERR_INSUFFICIENT_FUNDS (err u105))
(define-constant ERR_INVALID_PARAMS (err u106))
(define-constant ERR_MARKET_UNRESOLVED (err u107))

;; DATA STORAGE

(define-data-var oracle-principal principal 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
(define-data-var min-stake-amount uint u1000000) ;; 1 STX minimum
(define-data-var platform-fee-rate uint u200) ;; 2% in basis points
(define-data-var next-market-id uint u1)

;; DATA MAPS

(define-map prediction-markets
  uint
  {
    initial-price: uint,
    final-price: uint,
    total-bullish-stakes: uint,
    total-bearish-stakes: uint,
    market-start-height: uint,
    market-end-height: uint,
    is-resolved: bool,
    creator: principal,
  }
)

(define-map participant-positions
  {
    market-id: uint,
    participant: principal,
  }
  {
    position-type: (string-ascii 8),
    stake-amount: uint,
    rewards-claimed: bool,
    entry-block: uint,
  }
)

(define-map market-participants
  uint
  (list 100 principal)
)

;; CORE MARKET FUNCTIONS

;; Create new prediction market
(define-public (launch-prediction-market
    (initial-btc-price uint)
    (start-block-height uint)
    (end-block-height uint)
  )
  (let ((market-id (var-get next-market-id)))
    ;; Validate permissions and parameters
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> end-block-height start-block-height) ERR_INVALID_PARAMS)
    (asserts! (> initial-btc-price u0) ERR_INVALID_PARAMS)
    (asserts! (>= start-block-height stacks-block-height) ERR_INVALID_PARAMS)

    ;; Store market data
    (map-set prediction-markets market-id {
      initial-price: initial-btc-price,
      final-price: u0,
      total-bullish-stakes: u0,
      total-bearish-stakes: u0,
      market-start-height: start-block-height,
      market-end-height: end-block-height,
      is-resolved: false,
      creator: tx-sender,
    })

    ;; Initialize empty participants list
    (map-set market-participants market-id (list))

    ;; Update counter
    (var-set next-market-id (+ market-id u1))
    (ok market-id)
  )
)

;; Submit price prediction with stake
(define-public (submit-prediction
    (market-id uint)
    (price-direction (string-ascii 8))
    (stake-amount uint)
  )
  (let (
      (market-data (unwrap! (map-get? prediction-markets market-id) ERR_NOT_FOUND))
      (current-height stacks-block-height)
      (participants-list (default-to (list) (map-get? market-participants market-id)))
    )
    ;; Validate market timing
    (asserts!
      (and
        (>= current-height (get market-start-height market-data))
        (< current-height (get market-end-height market-data))
      )
      ERR_MARKET_INACTIVE
    )

    ;; Validate prediction parameters
    (asserts!
      (or (is-eq price-direction "bullish") (is-eq price-direction "bearish"))
      ERR_INVALID_PREDICTION
    )
    (asserts! (>= stake-amount (var-get min-stake-amount)) ERR_INVALID_PARAMS)
    (asserts! (<= stake-amount (stx-get-balance tx-sender))
      ERR_INSUFFICIENT_FUNDS
    )

    ;; Transfer stake to contract
    (try! (stx-transfer? stake-amount tx-sender (as-contract tx-sender)))

    ;; Record participant position
    (map-set participant-positions {
      market-id: market-id,
      participant: tx-sender,
    } {
      position-type: price-direction,
      stake-amount: stake-amount,
      rewards-claimed: false,
      entry-block: current-height,
    })

    ;; Update market totals
    (map-set prediction-markets market-id
      (merge market-data {
        total-bullish-stakes: (if (is-eq price-direction "bullish")
          (+ (get total-bullish-stakes market-data) stake-amount)
          (get total-bullish-stakes market-data)
        ),
        total-bearish-stakes: (if (is-eq price-direction "bearish")
          (+ (get total-bearish-stakes market-data) stake-amount)
          (get total-bearish-stakes market-data)
        ),
      })
    )

    ;; Add participant to list if not already present
    (map-set market-participants market-id
      (unwrap! (as-max-len? (append participants-list tx-sender) u100)
        ERR_INVALID_PARAMS
      ))

    (ok true)
  )
)

;; Oracle resolves market with final price
(define-public (resolve-market-outcome
    (market-id uint)
    (final-btc-price uint)
  )
  (let ((market-data (unwrap! (map-get? prediction-markets market-id) ERR_NOT_FOUND)))
    ;; Validate oracle permissions
    (asserts! (is-eq tx-sender (var-get oracle-principal)) ERR_UNAUTHORIZED)
    (asserts! (>= stacks-block-height (get market-end-height market-data))
      ERR_MARKET_INACTIVE
    )
    (asserts! (not (get is-resolved market-data)) ERR_INVALID_PARAMS)
    (asserts! (> final-btc-price u0) ERR_INVALID_PARAMS)

    ;; Update market with resolution
    (map-set prediction-markets market-id
      (merge market-data {
        final-price: final-btc-price,
        is-resolved: true,
      })
    )
    (ok true)
  )
)

;; Claim prediction rewards
(define-public (claim-prediction-rewards (market-id uint))
  (let (
      (market-data (unwrap! (map-get? prediction-markets market-id) ERR_NOT_FOUND))
      (position-data (unwrap!
        (map-get? participant-positions {
          market-id: market-id,
          participant: tx-sender,
        })
        ERR_NOT_FOUND
      ))
    )
    ;; Validate claim conditions
    (asserts! (get is-resolved market-data) ERR_MARKET_UNRESOLVED)
    (asserts! (not (get rewards-claimed position-data)) ERR_REWARDS_CLAIMED)

    (let (
        (price-increased (> (get final-price market-data) (get initial-price market-data)))
        (winning-direction (if price-increased
          "bullish"
          "bearish"
        ))
        (total-pool (+ (get total-bullish-stakes market-data)
          (get total-bearish-stakes market-data)
        ))
        (winning-pool (if price-increased
          (get total-bullish-stakes market-data)
          (get total-bearish-stakes market-data)
        ))
        (participant-stake (get stake-amount position-data))
      )
      ;; Verify winning position
      (asserts! (is-eq (get position-type position-data) winning-direction)
        ERR_INVALID_PREDICTION
      )
      (asserts! (> winning-pool u0) ERR_INVALID_PARAMS)

      (let (
          (gross-rewards (/ (* participant-stake total-pool) winning-pool))
          (platform-fee (/ (* gross-rewards (var-get platform-fee-rate)) u10000))
          (net-payout (- gross-rewards platform-fee))
        )
        ;; Process transfers
        (try! (as-contract (stx-transfer? net-payout (as-contract tx-sender) tx-sender)))
        (try! (as-contract (stx-transfer? platform-fee (as-contract tx-sender) CONTRACT_OWNER)))

        ;; Mark rewards as claimed
        (map-set participant-positions {
          market-id: market-id,
          participant: tx-sender,
        }
          (merge position-data { rewards-claimed: true })
        )

        (ok net-payout)
      )
    )
  )
)

;; READ-ONLY FUNCTIONS

(define-read-only (get-market-details (market-id uint))
  (map-get? prediction-markets market-id)
)

(define-read-only (get-participant-position
    (market-id uint)
    (participant principal)
  )
  (map-get? participant-positions {
    market-id: market-id,
    participant: participant,
  })
)

(define-read-only (get-platform-balance)
  (stx-get-balance (as-contract tx-sender))
)

(define-read-only (get-market-participants (market-id uint))
  (map-get? market-participants market-id)
)

(define-read-only (get-platform-stats)
  {
    oracle: (var-get oracle-principal),
    min-stake: (var-get min-stake-amount),
    fee-rate: (var-get platform-fee-rate),
    next-market: (var-get next-market-id),
    contract-balance: (stx-get-balance (as-contract tx-sender)),
  }
)

;; ADMINISTRATIVE FUNCTIONS

(define-public (update-oracle-address (new-oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (ok (var-set oracle-principal new-oracle))
  )
)

(define-public (adjust-minimum-stake (new-minimum uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> new-minimum u0) ERR_INVALID_PARAMS)
    (ok (var-set min-stake-amount new-minimum))
  )
)

(define-public (modify-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= new-rate u1000) ERR_INVALID_PARAMS) ;; Max 10%
    (ok (var-set platform-fee-rate new-rate))
  )
)

(define-public (withdraw-platform-fees (withdrawal-amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= withdrawal-amount (stx-get-balance (as-contract tx-sender)))
      ERR_INSUFFICIENT_FUNDS
    )
    (try! (as-contract (stx-transfer? withdrawal-amount (as-contract tx-sender) CONTRACT_OWNER)))
    (ok withdrawal-amount)
  )
)
