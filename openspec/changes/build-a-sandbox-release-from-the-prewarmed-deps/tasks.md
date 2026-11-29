## 1. Prebuilt prod dependencies (target: a sandbox release compiles only the app)

- [ ] 1.1 Write `sandbox/FR-1557/S1` first in `packages/lagrange_hosting/test/lagrange/hosting/sandbox_prewarm_build_test.exs`, red on the base. Then add `MIX_ENV=prod mix deps.compile` to `prewarm-build.sh` and keep `_build/prod` in its staged set (drop `_build/prod/lib/lagrange_sandbox_prewarm` as for dev and test); the prewarm copy in `Lagrange.Hosting.Schema` already takes every `_build/*/lib/*`. Verify S1 and the existing prewarm tests. Oracle: a script that compiles prod but drops `_build/prod` from the stage fails S1. {tokens: 40000}

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate build-a-sandbox-release-from-the-prewarmed-deps --strict`. Verify each exits 0. {tokens: 10000}
