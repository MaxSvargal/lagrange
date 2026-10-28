## 1. Deltas

- [x] 1.1 Carry the product's archived `let-sandboxes-outlive-a-deploy` deployment delta: add `deployment/FR-091`, modify `deployment/FR-015`. Verify: `openspec validate take-the-sandbox-gateway-lifecycle` passes. {no-behavior: spec text only}
  Decision 2026-10-29: the scenarios stay keyed by the product's promoted `gateway_lifecycle_test.exs`, which reads this repository's `confinement` role and `release.sh` and the product's `deploy.sh`; they take rows in `ops/baselines/unlinked_scenarios.baseline` here.

## 2. Pin

- [x] 2.1 Take ex_sandbox `d7776fe36c15e6b5e781ec3e77c948e5213f27db` in `lagrange_browser`, `lagrange_model_access` and `mix.lock`. Verify: `mix deps.get` resolves it and both packages compile with warnings as errors.
