# FranNet DAO – Micro-Franchise Ownership

FranNet is a DAO-based system for creating and managing micro-franchises. Members stake governance weight, propose actions, vote, and purchase fractional franchise units. Revenue distribution is tracked on-chain using simple, transparent accounting without cross-contract calls.

## Goals
- Enable the DAO to curate a catalog of local micro-franchises.
- Allow members to buy fractional units in active franchises.
- Track proportional revenue allocation via a cumulative revenue-per-unit index.
- Provide minimal, clean on-chain governance for proposals and voting.

## Design Constraints
- No cross-contract calls or trait usage.
- Simple, single-contract architecture.
- Clean Clarity syntax; only core functionality.

## Data Model
- Members: principal → { stake, joined }
- Franchises: id → { name, description, price-per-unit, total-units, units-sold, active }
- Holdings: (franchise-id, owner) → { units, credited-rpu }
- Franchise Stats: id → { revenue-per-unit, precision }
- Proposals: id → { title, description, kind, franchise-id, proposer, start-height, end-height, executed }
- Votes: (proposal-id, voter) → { weight, choice }

## Governance
- Anyone can join as a member by registering and setting a non-zero stake number (unitless weight).
- Proposals created by members; voting weight equals current stake at vote time.
- Quorum and majority thresholds enforced at finalize.

## Franchise Lifecycle
1. Admin creates franchise metadata and sets active state.
2. Members buy units (no STX transfer enforced on-chain; purely ledgered counts).
3. Admin records revenue via `record-revenue` which increases a cumulative revenue-per-unit index.
4. Holders call `sync-holding` or `claim-dividends` to materialize revenue accruals in their ledgered balance.

## Key Public Functions
- Member management: `register-member`, `set-stake`, `is-member` (read-only)
- Franchise admin: `create-franchise`, `set-franchise-active`, `update-franchise-meta`
- Unit purchase: `buy-units`
- Revenue accounting: `record-revenue`, `sync-holding`, `claim-dividends`
- Governance: `propose`, `vote`, `finalize-proposal`, `get-proposal` (read-only)

## Security Notes
- No asset transfers performed; this design maintains unit counts and revenue indexes only.
- Any real payments or distributions must be handled off-chain or in a separate audited contract.

## Development
- Requirements: Clarinet
- Commands:
  - `clarinet check` – type/syntax check all contracts
  - `clarinet console` – interactive console

## Testing
You can extend the generated test scaffolding in `tests/` to validate flows: register, propose, vote, create franchise, buy units, record revenue, sync/claim.

## License
MIT