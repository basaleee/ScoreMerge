# ScoreMerge

Aggregates and normalizes reputation scores from various decentralized platforms into a single on-chain, synthetic metric.

## Overview

ScoreMerge is a Clarity smart contract deployed on the Stacks blockchain that provides a unified reputation scoring system. It collects reputation data from multiple decentralized platforms, normalizes the scores using configurable weights, and produces a single aggregate reputation metric stored immutably on-chain.

This enables applications to make trust decisions based on a user's comprehensive reputation across the decentralized ecosystem rather than relying on isolated platform-specific scores.

## Features

- **Multi-Platform Score Aggregation**: Collect and aggregate reputation scores from up to 20 different platforms per user
- **Score Normalization**: Automatically normalizes scores from different platforms to a standard 0-10000 scale (representing 0.00% to 100.00%)
- **Configurable Weights**: Assign different weights to platforms based on their relevance or trustworthiness
- **Oracle-Based Architecture**: Authorized oracles submit scores, enabling integration with off-chain data sources
- **Platform Management**: Register, activate, deactivate, and configure reputation platforms dynamically
- **Threshold Checking**: Built-in function to verify if users meet minimum reputation requirements
- **Administrative Controls**: Secure admin functions for platform and oracle management

## Technical Specifications

| Specification | Value |
|--------------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| Score Range | 0-10000 (0.00%-100.00%) |
| Weight Range | 0-1000 (0%-100%) |
| Max Platforms Per User | 20 |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks required permissions |
| u101 | ERR-PLATFORM-NOT-FOUND | Referenced platform does not exist |
| u102 | ERR-PLATFORM-ALREADY-EXISTS | Platform with the same name already registered |
| u103 | ERR-INVALID-SCORE | Score is outside valid range |
| u104 | ERR-INVALID-WEIGHT | Weight exceeds maximum allowed value |
| u105 | ERR-USER-NOT-FOUND | User record not found |
| u106 | ERR-PLATFORM-INACTIVE | Platform is currently inactive |
| u107 | ERR-NO-SCORES | User has no scores to aggregate |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- Node.js (for running tests)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/ScoreMerge.git
cd ScoreMerge
```

2. Install dependencies:
```bash
cd ScoreMerge_contract
npm install
```

3. Verify the installation:
```bash
clarinet check
```

## Usage Examples

### Registering a Platform (Admin)

Register a new reputation platform with custom score ranges and weights:

```clarity
;; Register a platform named "DefiLlama" with:
;; - Oracle address: 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
;; - Weight: 500 (50%)
;; - Score range: 0-1000

(contract-call? .ScoreMerge register-platform
  "DefiLlama"
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
  u500
  u0
  u1000)
```

### Submitting a Score (Oracle)

Authorized oracles submit raw scores for users:

```clarity
;; Submit a score of 750 for a user on platform ID 1
(contract-call? .ScoreMerge submit-score
  'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE
  u1
  u750)
```

### Calculating Aggregate Score

Calculate and store a user's aggregate reputation score:

```clarity
;; Calculate aggregate score for a user
(contract-call? .ScoreMerge calculate-aggregate-score
  'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE)
```

### Querying Scores

```clarity
;; Get a user's aggregate score
(contract-call? .ScoreMerge get-user-aggregate-score
  'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE)

;; Get a user's score for a specific platform
(contract-call? .ScoreMerge get-user-platform-score
  'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE
  u1)

;; Check if user meets a reputation threshold of 5000 (50%)
(contract-call? .ScoreMerge meets-reputation-threshold
  'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE
  u5000)
```

## Contract Functions

### Administrative Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `set-admin` | `new-admin: principal` | Transfer admin rights to a new address |
| `authorize-oracle` | `oracle: principal` | Grant an address permission to submit scores |
| `revoke-oracle` | `oracle: principal` | Remove an address's permission to submit scores |

### Platform Management

| Function | Parameters | Description |
|----------|------------|-------------|
| `register-platform` | `name: string-ascii, oracle: principal, weight: uint, min-score: uint, max-score: uint` | Register a new reputation platform |
| `update-platform-weight` | `platform-id: uint, new-weight: uint` | Update the weight assigned to a platform |
| `set-platform-active` | `platform-id: uint, is-active: bool` | Activate or deactivate a platform |

### Score Operations

| Function | Parameters | Description |
|----------|------------|-------------|
| `submit-score` | `user: principal, platform-id: uint, raw-score: uint` | Submit a raw score for a user (oracle only) |
| `calculate-aggregate-score` | `user: principal` | Calculate and store weighted aggregate score |

### Read-Only Functions

| Function | Parameters | Returns |
|----------|------------|---------|
| `get-platform` | `platform-id: uint` | Platform details (name, oracle, weight, status, score range) |
| `get-platform-id-by-name` | `name: string-ascii` | Platform ID for a given name |
| `get-user-platform-score` | `user: principal, platform-id: uint` | User's raw and normalized score for a platform |
| `get-user-aggregate-score` | `user: principal` | User's aggregate score, platform count, and last calculation time |
| `get-user-platform-count` | `user: principal` | Number of platforms the user has scores from |
| `is-oracle-authorized` | `oracle: principal` | Whether an address is an authorized oracle |
| `get-admin` | none | Current admin address |
| `get-total-platforms` | none | Total number of registered platforms |
| `score-to-percentage` | `score: uint` | Convert internal score to percentage (whole and decimal parts) |
| `meets-reputation-threshold` | `user: principal, threshold: uint` | Check if user meets minimum reputation |

## Deployment

### Local Development

1. Start a local Clarinet console:
```bash
cd ScoreMerge_contract
clarinet console
```

2. Deploy and interact with the contract in the REPL.

### Testnet Deployment

1. Configure your deployment settings in `settings/Devnet.toml` or `settings/Testnet.toml`.

2. Deploy using Clarinet:
```bash
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`.

2. Ensure you have sufficient STX for deployment fees.

3. Deploy to mainnet:
```bash
clarinet deployments apply --mainnet
```

## Running Tests

Execute the test suite using Vitest:

```bash
cd ScoreMerge_contract
npm test
```

Or run tests with Clarinet:

```bash
clarinet test
```

## Architecture

### Data Structures

- **platforms**: Registry of reputation platforms with configuration
- **platform-name-to-id**: Lookup table for platform names to IDs
- **user-platform-scores**: Individual user scores per platform (raw and normalized)
- **user-aggregate-scores**: Calculated aggregate scores per user
- **authorized-oracles**: Registry of addresses permitted to submit scores
- **user-platforms**: Index of which platforms each user has scores from
- **user-platform-count**: Count of platforms per user

### Score Calculation

1. **Normalization**: Raw scores are normalized to a 0-10000 scale using the formula:
   ```
   normalized = ((raw_score - min_score) * 10000) / (max_score - min_score)
   ```

2. **Weighted Aggregation**: The aggregate score is calculated as:
   ```
   aggregate = sum(normalized_score * weight) / sum(weights)
   ```

## Security Considerations

- **Access Control**: All administrative and score submission functions are protected by role-based access control
- **Input Validation**: Score and weight values are validated against defined boundaries
- **Oracle Trust Model**: Only authorized oracles can submit scores; carefully vet oracle addresses before authorization
- **Platform Deactivation**: Inactive platforms are excluded from aggregate calculations
- **Immutability**: Once deployed, contract logic cannot be changed; thoroughly audit before mainnet deployment
- **Admin Key Security**: The admin private key should be secured using a hardware wallet or multisig arrangement
- **Score Manipulation Risk**: Consider implementing rate limiting or staking mechanisms to prevent oracle abuse

## License

This project is open source. See the LICENSE file for details.

## Contributing

Contributions are welcome. Please submit issues and pull requests to the project repository.
