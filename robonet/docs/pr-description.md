# PR: RoboNet – Tokenized Robotics-as-a-Service DAO

## Summary
- Introduces a single-contract Clarity implementation for RoboNet.
- Features:
  - Internal fungible token (RBT) with balances, allowances, minting (admin-only).
  - Machine registry (register, update, list/unlist) with rates and deposits.
  - Rental flow with escrow, settlement, and platform fee routed to treasury.
  - Simple on-chain governance (propose/vote/execute) to update parameters.
- No traits and no cross-contract calls.

## Details
- Parameters (defaults): platform-fee-bps=200, voting-period=144, quorum-bps=2000, max-duration=1000.
- Bootstrap sets admin and treasury once.
- Governance uses token-weighted votes; snapshots are not implemented (uses current balances).
- All arithmetic in uint; basis-points for fee/quorum.

## Testing / Verification
- `clarinet check` passes.
- No unit tests included by default; scaffolding is present via Clarinet.

## Security / Risks
- Reference implementation; not production-audited.
- Governance uses current balances (no historical snapshots).

## Migration / Rollout
- Deploy contract, then call `bootstrap` to set admin and treasury.
- Admin can mint initial RBT to participants.
- Owners register and list machines; renters start and end rentals.
