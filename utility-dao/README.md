# UtilityDAO – Local Utility Management on Stacks

UtilityDAO is a simple, single‑contract Clarity DAO to manage shared local utilities (power/water). It enables residents to join as members, propose maintenance or improvement actions, vote, and—if approved—disburse funds from a DAO‑controlled STX treasury to a recipient (e.g., contractor or supplier). No cross‑contract calls or traits are used.

## Highlights
- Single Clarity contract: `contracts/utility-dao.clar`
- Membership with optional STX deposit and per‑member voting power
- Proposal lifecycle: create → vote → execute/cancel
- Treasury management: members deposit STX; approved proposals can disburse STX from the contract to a recipient
- Governance controls: voting period, minimum quorum, max disbursement per proposal, admin role

## Core Concepts
- Members: principals tracked with `active`, `joined-at`, `voting-power`, and `is-admin`.
- Proposals: request funds and specify the utility type (power/water). Each proposal records title, description, recipient, amount, voting window, and tallies.
- Voting: one vote per member per proposal with weight = member voting power. Choices: yes/no/abstain.
- Execution: after the voting window, if quorum is met and yes > no, anyone may execute to transfer STX from the DAO to the proposal recipient.

## Setup
1. Install Clarinet (see Hiro docs) and ensure `clarinet` is on your PATH.
2. Install dependencies (optional; Clarinet projects include a `package.json` with scripts):
   - `npm install` (if desired)
3. Check contract syntax:
   - `clarinet check`

## Usage
- Initialize configuration (owner-only):
  - `init-dao` sets the voting period, minimum quorum (absolute votes), membership fee (deposit), and maximum single disbursement.
- Join as a member:
  - `join-dao` (transfers the configured membership fee into the DAO treasury and records 1 voting power by default).
- Deposit more STX to treasury:
  - `deposit` lets any caller fund the DAO treasury.
- Create a proposal:
  - `propose` includes title, description, utility type (0=power, 1=water), recipient, and amount.
- Vote:
  - `vote` accepts one of 0=no, 1=yes, 2=abstain during the voting window.
- Execute:
  - `execute` performs the STX transfer to the proposal recipient if the proposal passed.
- Cancel:
  - `cancel` allows proposer or admin to cancel an active proposal before execution.

## Safety and Limits
- No cross-contract calls or trait usage.
- Execution checks ensure: voting window ended, quorum met, yes > no, not canceled/executed, amount within configured maximum, and treasury balance sufficient.
- Admins (including contract owner after init) may adjust key parameters.

## Development
- Lint/typecheck: use your preferred tooling. Clarinet focuses on Clarity syntax and static checks with `clarinet check`.
- Tests: you can add JS tests under `tests/` to exercise flows (omitted in this minimal deliverable).

## Files
- `Clarinet.toml` – project configuration
- `contracts/utility-dao.clar` – the DAO contract (200+ lines)
- `settings/*.toml` – network settings
- `package.json` – scripts, optional helpers
- `docs/` – PR title/description and commit message templates

## License
MIT (or choose your preferred license).
