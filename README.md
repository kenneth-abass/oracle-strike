# OracleStrike

## Advanced Bitcoin Price Oracle & Prediction Platform

OracleStrike is a decentralized prediction market protocol built on the [Stacks blockchain](https://stacks.co), leveraging Bitcoin settlement for transparency and trust. The platform enables participants to speculate on Bitcoin’s price direction within defined market windows using **STX token stakes**. Outcomes are resolved through verified oracle feeds, with automatic distribution of rewards to winners.

---

## ✨ Key Features

* **Trustless Prediction Markets** — Anyone can participate in time-bound prediction markets for Bitcoin’s price movement.
* **Oracle-Backed Settlements** — Reliable oracle feeds ensure transparent and verifiable market resolution.
* **Fair Reward Mechanics** — Winners are rewarded proportionally based on their stake share, minus platform fees.
* **Permissioned Market Creation** — Only the contract owner can launch new markets, ensuring integrity of market parameters.
* **Administrative Controls** — Configurable oracle, fee rate, and minimum stake values to adapt the platform as needed.

---

## 🏗️ System Overview

OracleStrike operates on **Stacks smart contracts**, secured by Bitcoin finality:

1. **Market Creation**

   * Admin (contract owner) initializes a new market with:

     * Initial BTC price
     * Start and end block heights
   * Markets are uniquely identified by `market-id`.

2. **Prediction Submission**

   * Participants choose a price direction (`bullish` or `bearish`) and stake STX tokens.
   * Stakes are locked in the contract until market resolution.

3. **Oracle Resolution**

   * After the end block, the designated oracle submits the final BTC price.
   * Market is marked as **resolved**.

4. **Reward Distribution**

   * Winners (matching the correct price direction) claim rewards.
   * Rewards = proportional share of losing pool + own stake – platform fee.
   * Fees are transferred to the contract owner.

---

## ⚙️ Contract Architecture

### **Constants & Error Codes**

* `CONTRACT_OWNER` — Initial deployer, holds admin privileges.
* `oracle-principal` — Oracle address authorized to resolve outcomes.
* `ERR_*` codes — Standardized error handling for unauthorized actions, invalid states, or insufficient balances.

### **Data Storage**

* `prediction-markets` — Stores metadata of each market (prices, stakes, block heights, resolution state).
* `participant-positions` — Tracks each participant’s stake, position type, and claim status.
* `market-participants` — Maintains participant list per market.
* Global variables (`min-stake-amount`, `platform-fee-rate`, `next-market-id`).

### **Core Functions**

* **Market Lifecycle**

  * `launch-prediction-market` → Create new market.
  * `submit-prediction` → Submit stake & position.
  * `resolve-market-outcome` → Oracle finalizes market.
  * `claim-prediction-rewards` → Winners withdraw payouts.

* **Read-Only Utilities**

  * `get-market-details`, `get-participant-position`, `get-market-participants`, `get-platform-stats`.

* **Admin Controls**

  * `update-oracle-address`
  * `adjust-minimum-stake`
  * `modify-fee-rate`
  * `withdraw-platform-fees`

---

## 🔄 Data Flow (Simplified)

```mermaid
flowchart TD

A[Admin: Launch Market] --> B[Market Created with ID]
B --> C[Participants Submit Predictions]
C --> D[Stakes Locked in Contract]

D -->|After End Block| E[Oracle Submits Final Price]
E --> F[Market Marked Resolved]

F --> G[Winners Claim Rewards]
G --> H[Platform Fee Sent to Owner]
```

---

## 📚 Example Usage

### Launch Market

```clarity
(contract-call? .oracle-strike launch-prediction-market
  u26000 ;; Initial BTC price
  u80000 ;; Start block
  u82000 ;; End block
)
```

### Submit Prediction

```clarity
(contract-call? .oracle-strike submit-prediction
  u1 "bullish" u2000000 ;; Market 1, bullish, 2 STX
)
```

### Resolve Market

```clarity
(contract-call? .oracle-strike resolve-market-outcome
  u1 u26500 ;; Market 1 final BTC price = 26,500
)
```

### Claim Rewards

```clarity
(contract-call? .oracle-strike claim-prediction-rewards u1)
```

---

## 🔐 Security Considerations

* Only the registered oracle can resolve market outcomes.
* Stakes are escrowed in the contract to prevent manipulation.
* Platform fees are capped (≤ 10%).
* Reward claims are single-use per participant.

---

## 📊 Future Improvements

* Multi-oracle aggregation for stronger reliability.
* Dynamic market categories (beyond binary up/down).
* Governance-driven parameter adjustments.
* Cross-market liquidity pooling.

---

## 🛠️ Developer Notes

* Contract written in [Clarity](https://docs.stacks.co/write-smart-contracts/clarity-language).
* Deployable on Stacks mainnet/testnet.
* Designed for composability with other Bitcoin-native DeFi protocols.
