# PR: FranNet DAO – Micro-Franchise Ownership

## Summary
This PR introduces a single-contract Clarity implementation of a DAO for managing micro-franchises (FranNet). It supports member registration with stake-based governance, franchise creation/activation, unit purchases, and revenue accounting via a cumulative revenue-per-unit index.

## Key Features
- Members: register and set a stake (governance weight).
- Governance: proposals, weighted voting, quorum/majority checks, and finalization.
- Franchises: create/update/activate, buy fractional units, track units sold.
- Revenue: record revenue per franchise and accrue to unit holders using a precision-scaled revenue-per-unit index; holders can sync/claim accruals on demand.

## Architecture
- Single .clar contract; no cross-contract calls or traits.
- Simple data maps for members, franchises, holdings, proposals, votes.
- Read-only getters for introspection and UI integration.

## Limitations
- No on-chain STX transfers; monetary flows are ledgered counts only.
- Future work could add audited payment/distribution contracts and tests.

## Testing
- Run `clarinet check` to validate syntax and types.
- Extend test scaffolding in `tests/` for end-to-end flows.

## Checklist
- [x] Contract compiles (clarinet check passes)
- [x] README and docs added
- [x] No cross-contract calls or trait usage
