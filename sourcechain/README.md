# SourceChain: Supply Chain Auditing for Ethical Sourcing

SourceChain is a Clarity smart contract that records producers, certifications, production batches, and independent audit attestations to help consumers and businesses verify ethical sourcing claims.

The contract is intentionally simple: no cross-contract calls, no traits, and a single `.clar` file implementing the core features.

## Core Concepts

- Producers: Organizations or individuals that create goods. Registered with name, country, optional metadata, and an owner principal.
- Certifications: High-level labels (e.g., FairTrade, Organic) attached to a producer with issuer info and an expiry block height.
- Batches: Lots of goods (identified by an on-chain batch-id) produced by a producer with product metadata and origin details.
- Audits: Independent attestations by auditors about a specific batch, including pass/fail, score, and notes.
- Consumer Verification: Read-only views to validate that a batch is from a registered producer and holds active certifications, optionally requiring a minimum passed-audits count and/or min score.

## Features

- Register/update/remove producers by owner.
- Add/update/revoke certifications for producers.
- Create/finalize batches by producer owners.
- Submit/withdraw audit attestations by any principal.
- Read-only verification helpers for consumers.
- Event logs via `print` for key changes.

## Roles and Permissions

- Producer owner: The principal who registered a producer; controls producer updates and batch lifecycle for that producer.
- Auditor: Any principal can submit an audit attestation about a batch; they can also withdraw their own attestation.
- Reader: Anyone can read and verify state via public read-only functions.

## Data Model (Maps)

- producers: maps producer-id => { owner, name, country, metadata, created-at, updated-at }
- producer-certifications: maps { producer-id, cert-id } => { issuer, name, expiry, active, note }
- batches: maps batch-id => { producer-id, sku, description, origin, produced-at, finalized }
- batch-audits: maps { batch-id, auditor } => { passed, score, notes, timestamp }

## Invariants

- A batch must reference an existing producer.
- Only the producer owner may mutate their producer and its batches.
- Certification expiry is respected during verification.
- Audits are one-per-auditor-per-batch; later submissions overwrite prior ones from the same auditor.

## Typical Workflow

1. A producer owner registers a producer.
2. The owner adds certifications (with issuer and expiry).
3. The owner creates batches for produced goods.
4. Independent auditors submit attestations for a batch.
5. Consumers call the read-only verification functions to check that:
   - the producer exists and has active certifications;
   - the batch references that producer and is finalized (optional);
   - audits meet minimum thresholds (optional).

## Project Layout

- contracts/sourcechain.clar — the single Clarity contract implementing SourceChain.
- Clarinet.toml — Clarinet workspace configuration.
- package.json — project metadata and scripts.
- docs/ — GitHub artifacts (PR title/description and commit message).

## Development

- Create new contracts: `clarinet contract new <contract-name>`
- Check Clarity syntax: `clarinet check`

## Testing and Linting

This minimal project focuses on contract compilation with `clarinet check`. You can extend with tests under `tests/` using Clarinet’s testing framework.

## Security Notes

- No on-chain identities are verified beyond principals provided by callers.
- No tokenization or value transfer is implemented.
- Be cautious when interpreting audit data; the contract does not vet auditor identities.
