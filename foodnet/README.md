# FoodNet – Blockchain Local Food Co‑ops

FoodNet is a simple Clarity smart contract that helps neighborhood co‑ops coordinate groceries with shared governance.

Core features:
- Open membership: anyone may join or leave the co‑op.
- Inventory registry: on‑chain list of items (name, unit, quantity, price).
- Proposals and voting: members propose actions (add/update/restock/remove items), vote during a fixed window, then execute if quorum and majority are met.
- Credits ledger: basic member credits tracked in‑contract (not STX or tokens) to represent contributions.

Design principles:
- Single contract, no cross‑contract calls or traits.
- Simple majority with configurable quorum percent.
- Clean data model using Clarity maps and data‑vars.

Workflow overview:
1) A user joins the co‑op to become a member.
2) Any member submits a proposal (e.g., add a new item or restock an existing one) with a voting duration.
3) Members vote yes/no while the proposal is open.
4) After the voting window, anyone can execute the proposal. If quorum is met and yes > no, the proposed action is applied to the inventory.

Notes:
- “Credits” are purely internal points and do not transfer STX.
- All fields use Clarity types with explicit maximum string lengths.

Development
- Built with Clarinet. Run `clarinet check` to type‑check contracts.
- Tests are scaffolded by Clarinet; add integration/unit tests as needed.

License
- MIT
