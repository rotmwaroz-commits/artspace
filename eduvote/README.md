# EduVote – E‑Voting for Public Schools

EduVote is a minimal, single‑contract Clarity system that lets registered parents vote on school policy proposals. No cross‑contract calls or traits are used. The contract supports parent registration, proposal creation, weighted one‑person‑one‑vote (weight=1) ballots, quorum, and finalization of results after the voting window.

## Features
- Single contract: `contracts/eduvote.clar`
- Owner initializes parameters (voting period and quorum)
- Parents register (free) and can unregister
- Proposals include title, description, and voting window
- Voting options: yes, no, abstain; one vote per parent per proposal
- Finalization marks proposals executed if quorum met and yes > no

## Parameters
- Voting period (in blocks)
- Minimum quorum (absolute number of votes: yes+no+abstain)

## Typical Flow
1. Initialize once: `init-system` with voting period and quorum.
2. Parents `register-parent`.
3. A parent submits a proposal with `submit-policy`.
4. Parents cast votes via `cast-vote` during the window.
5. Anyone may `finalize` after the window; if conditions pass, the proposal is marked executed.

## Development
- Check syntax: `clarinet check`
- Optional tests can be added under `tests/` (not included in this minimal deliverable).

## Files
- `Clarinet.toml` – project configuration
- `contracts/eduvote.clar` – main contract (200+ lines)
- `settings/*.toml` – network settings
- `package.json` – test scripts (Vitest)
- `docs/` – PR title/description and commit message

## License
MIT.
