# PR: SourceChain — Supply Chain Auditing Smart Contract

## Summary
Implements a single-contract Clarity system to register producers, attach certifications, create production batches, and record independent audit attestations. Provides read-only verification helpers to validate ethical sourcing claims without any cross-contract calls or traits.

## Changes
- New Clarinet project `sourcechain` with one `.clar` contract
- Producers CRUD with ownership controls
- Certifications with issuer and expiry, enable/disable lifecycle
- Batch creation/finalization linked to a producer
- Auditor attestations (pass/fail, score, notes)
- Read-only verification utilities and simple event logs via `print`
- Project docs and configuration

## Motivation
Enable transparent, on-chain attestations that help consumers and businesses verify ethical sourcing while keeping the on-chain surface minimal and auditable.

## Testing
- `clarinet check` passes with clean syntax
- Manual review of function guards and invariants

## Notes
- No tokens or cross-contract interactions are included
- Can be extended with richer schemas and off-chain indexing
