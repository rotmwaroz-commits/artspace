# Plastix – Smart Plastic Credits Marketplace

Plastix is a Clarity smart contract that tokenizes verified plastic recycling into on-chain credits and provides a simple built-in marketplace to trade those credits for STX.

Core concepts
- Proofs: Users submit recycling proofs (metadata hash + weight in grams). The contract owner (verifier) reviews and approves proofs.
- Credits (PLX): When a proof is approved, credits are minted to the proof owner at a configurable rate per gram.
- Transfers: Holders can transfer PLX credits to other principals.
- Marketplace: Sellers can list credits for sale at a fixed price in uSTX; buyers fill orders by paying STX, receiving PLX in return.

Design goals
- Single-contract design, no cross-contract calls or traits.
- Simple, minimal, and auditable logic.
- Strict access control for administrative actions.

Key operations
- submit-proof(hash, weight-grams): Register a new proof; pending approval.
- approve-proof(proof-id): Only owner can approve; mints credits based on weight and mint-rate.
- transfer(to, amount): Move PLX credits between users.
- list-order(amount, price-ustx): Lock credits in escrow and open a sell order.
- fill-order(order-id, quantity): Buyer pays STX; receives credits; partial fills allowed.
- cancel-order(order-id): Seller cancels and reclaims escrowed credits if not fully sold.
- set-mint-rate(new-rate): Owner adjusts credits per gram.
- pause()/unpause(): Owner can pause sensitive functions in emergencies.

Token metadata
- name: "Plastix Credits"
- symbol: "PLX"
- decimals: 6 (informational)

Safety notes
- No external traits or cross-contract calls.
- STX flows via built-in stx-transfer? only.
- Basic overflow and parameter checks are included.

Development
- Contract lives in `contracts/plastix.clar`.
- Run `clarinet check` to validate syntax and type-checking.

Testing
- You can extend with Clarinet tests under `tests/` to simulate end-to-end flows.
