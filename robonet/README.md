# RoboNet – Tokenized Robotics-as-a-Service DAO

RoboNet is a simple, single-contract Clarity project that lets people:

- Register and list robots/machines for rent
- Rent listed machines using an internal fungible token (RBT)
- Handle deposits and rental settlement with a platform fee to a DAO treasury
- Govern key parameters (e.g., platform fee) via token-weighted proposals and voting

This project purposefully lives in one .clar file, with no traits or cross-contract calls, to keep the design clean and auditable.

## Components

- Internal token (RBT)
  - Basic ledger: balances, allowances, total supply
  - Admin-controlled minting (admin set during one-time bootstrap)
- Machine registry
  - Owners can register, update, list/unlist machines with hourly rate and deposit
- Rentals and escrow
  - Renters escrow cost + deposit in-contract
  - Settlement pays owner and refunds deposit (or transfers it to owner on failure)
  - Platform fee routed to the treasury principal as RBT
- Simple governance
  - Token-weighted proposals to change parameters like platform-fee-bps
  - Voting within a fixed block window; execution if quorum and majority are met

## Constraints

- Single contract, no cross-contract calls, no trait usage
- Clarity-only types and functions
- Straightforward arithmetic with basis points (10000 = 100%)

## Key Parameters (defaults)

- platform-fee-bps: 200 (2%)
- voting-period: 144 blocks
- quorum-bps: 2000 (20%)
- max-duration: 1000 blocks

All parameters can be changed through proposals.

## Workflow

1. Admin bootstrap sets the treasury principal and admin.
2. Admin mints RBT to bootstrap participants.
3. Machine owners register and list machines with rate and deposit.
4. Renters start rentals by escrowing tokens; later end rentals for settlement.
5. Token holders govern parameters via proposals and voting.

## Development

- Install Clarinet: https://docs.hiro.so/clarinet
- Check contracts:
  - `clarinet check`
- Run tests (none provided by default):
  - `npm test`

## Files

- `contracts/robonet-core.clar` – All logic lives here
- `Clarinet.toml` – Project configuration
- `package.json` – Test tooling
- `docs/` – PR and commit message templates

## Security Notes

- This is a reference implementation for demonstration and education.
- No economic audits or production hardening have been performed.
