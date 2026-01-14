# PR: Introduce HomeChain Housing Registry Contract

This PR adds the initial HomeChain smart contract written in Clarity. The contract enables on-chain registration of properties, landlord/tenant verification flags, lease lifecycle (propose, accept, terminate), rent payment recording (metadata-only), dispute filing and resolution by an admin, and simple reputation tracking. It includes admin controls for pause and identity verification without any cross-contract calls or trait usage.

Key points:
- Single contract: `contracts/homechain.clar` (200+ lines) using only core Clarity primitives.
- Admin flow: optional admin bootstrap with `set-admin`, pause switch, verification edits.
- Property/lease state: landlord-auth updates; tenants accept leases and record payments.
- Disputes: either party can file; admin resolves with outcomes recorded on-chain.
- Reputation: updates on recorded payments (on-time vs late) for transparency.
- Read-only views for safe integration.

Validation:
- `clarinet check` passes for syntax and type checks.

No tokens, no cross-contract calls, and no traits for maximal simplicity.