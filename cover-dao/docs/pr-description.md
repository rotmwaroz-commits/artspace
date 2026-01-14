# PR: Add CoverDAO — Decentralized Insurance Platform (Pool-based Risk Sharing)

This PR introduces a new Clarinet project implementing CoverDAO, a minimal decentralized insurance pool in a single Clarity contract without cross-contract calls or traits.

Highlights:
- Pool of STX contributions with per-contribution lock period
- Policy purchase with on-chain premium calculation and expiry
- Claims filing with DAO-style weighted voting by contributors
- Quorum and approval thresholds enforced on-chain; anyone can finalize
- Clean, single-contract design suitable for local development and demos

Files:
- contracts/cover-dao.clar — core logic (≥200 lines)
- Clarinet.toml — project configuration
- README.md — architecture and usage guide
- docs/pr-title.txt, docs/commit-message.txt — GitHub helper text

Validation:
- clarinet check passes