# AgroAI – Verified Yield Forecasting (Clarity)

AgroAI is a simple, on-chain registry and verification system for crop yield forecasts. Farmers register farms; verifiers submit seasonal yield forecasts; farmers later submit the actual yield. The contract aggregates forecasts, tracks verifier accuracy, and exposes read-only views for transparency.

Core features:
- Farm registry owned by registering principal
- Seasonal forecasts from any registered verifier (no cross-contract calls, no traits)
- Farmer-submitted actual yields for verification
- Aggregation helpers (mean/median-like via trimmed mean)
- Verifier accuracy scoring (absolute error and error rate)

How it works:
1. A farmer registers a farm with region, crop, and area (hectares).
2. Approved verifiers register and submit (farm, season) forecasts with confidence and a model hash.
3. The farmer submits the actual yield for the season when known.
4. The contract computes aggregate forecasts and verifies closeness to actuals; verifier stats update accordingly.

Assumptions and limitations:
- No token economics or staking; all accounting is internal points only.
- No cross-contract calls; data is self-contained.
- List operations are bounded; data schemas are kept simple for chain limits.

Development:
- Built with Clarinet.
- Single contract: agroai-core.clar
