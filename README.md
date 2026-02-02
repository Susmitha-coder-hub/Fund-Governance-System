# CryptoVentures DAO Governance System

Production-grade governance system with weighted voting, multi-tier treasury management, and timelocked execution.

## Architecture

- **DAOGovernance**: Core logic for proposals, voting, and delegation.
- **Treasury**: Manages funds in 3 buckets (High-Conviction, Experimental, Operational).
- **Timelock**: Secure execution delay. Ownership of Treasury.
- **AccessControl**: Role-based permissions (PROPOSER, GUARDIAN, EXECUTOR).

## Features

- **Weighted Voting**: Square Root of Stake (`sqrt(stake)`) to mitigate whale dominance.
- **Delegation**: Liquid delegation of voting power.
- **Proposal Types**:
    - **High-Conviction**: 60% Approval, 7-day delay.
    - **Experimental**: 50% Approval, 3-day delay.
    - **Operational**: 50% Approval, 1-day delay.

## Setup

1. Install dependencies:
   ```bash
   npm install
   ```
2. Compile contracts:
   ```bash
   npx hardhat compile
   ```
3. Run tests:
   ```bash
   npx hardhat test
   ```

## Deployment

To deploy to local network:
```bash
npx hardhat node
npx hardhat run scripts/deploy.ts --network localhost
```

## Design Decisions

- **Sqrt Voting**: Chosen to balance influence. 100 ETH = 10 votes, 400 ETH = 20 votes.
- **Timelock**: Compound-style timelock ensures no flash-governance attacks.
- **Separation of Concerns**: Treasury is separate from Governance to allow future upgrades of governance logic without moving funds.

## Security

- **Checks-Effects-Interactions**: Used in all state-changing functions.
- **Access Control**: Strict roles for execution and sensitive actions.
- **Guardians**: Can cancel malicious proposals during timelock.
