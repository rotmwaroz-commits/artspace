# CoverDAO — Decentralized Insurance Platform (Pool-based Risk Sharing)

CoverDAO is a simple, single-contract Clarity implementation of a decentralized insurance pool. Members contribute STX to a shared pool, purchase cover, and collectively vote on claims. Payouts are executed from the pool if a claim meets voting thresholds. No cross-contract calls or traits are used.

## Features

- Pool-based contributions and withdrawals with a per-contribution lock period
- Purchase cover for a fixed duration; premium paid into the pool
- File claims up to the coverage amount while the policy is active
- Tokenless governance: members’ voting weight is based on contribution shares
- On-chain quorum and approval thresholds; anyone can finalize claims meeting conditions
- Clean, single .clar contract with simple state and no external dependencies

## Key Parameters

- Premium rate (basis points)
- Voting quorum threshold (%)
- Voting approval threshold (%)
- Contribution lock period (blocks)
- Max coverage per claim (STX)

All parameters are adjustable by the contract owner (the deployer) to simplify testing and iteration.

## Project Structure

- contracts/cover-dao.clar — main smart contract
- Clarinet.toml — Clarinet configuration
- README.md — this document
- docs/ — PR/title/commit helpers

## Quick Start

1. Install prerequisites: Clarinet and Node.js.
2. Check contracts:
   - npm run check (or `clarinet check`)
3. (Optional) Run tests: `npm test` (template present; tests not included in this iteration).

## Design Overview

- Members call `contribute(amount)` to transfer STX into the contract and mint proportional “shares” for governance and withdrawals.
- A member can buy cover via `purchase-cover(coverage, duration)`, paying a premium derived from `premium-rate-bps` and `coverage`.
- Claims are filed via `file-claim(amount, details)` if the caller has an active policy; voting is open to all contributors with shares.
- Each voter’s weight equals their current shares at the time of voting. Duplicate voting is prevented.
- `finalize-claim(claim-id)` checks quorum and approval thresholds; on success, the pool pays out the claim (limited to pool availability and policy coverage).
- Withdrawals are permitted after the lock period for contributed shares.

## Safety Notes

- This is a minimal reference implementation for demonstration and local development.
- No audits. Use at your own risk. Parameters are adjustable by owner.

## Scripts

- clarinet check — Verify Clarity syntax and analysis
- npm test — Run unit tests with Vitest (template only)

## License

MIT