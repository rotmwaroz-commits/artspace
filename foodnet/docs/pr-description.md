# FoodNet – Local Food Co-ops on Clarity

This PR introduces the initial FoodNet smart contract enabling shared governance for community grocery co-ops.

Highlights:
- Open membership with join/leave and internal credits ledger
- Inventory registry: items with name, unit, quantity, price
- Proposal system: add/update/restock/remove items
- Voting with quorum and majority; time-bounded windows and single-execution semantics
- No cross-contract calls or traits; single Clarity contract

Dev notes:
- Built with Clarinet; run `clarinet check` to type-check
- Strings use explicit max lengths; safe uint math; simple error codes
- Future work: tests, UI, and richer accounting
