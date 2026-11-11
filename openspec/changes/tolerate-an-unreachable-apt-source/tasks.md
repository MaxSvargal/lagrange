## 1. Roles

- [x] 1.1 Write `deployment/FR-306/S1` and `S2` first in `packages/lagrange_host/test/apt_refresh_test.exs`; they are red on `main`. Then split each of the six `update_cache: true` apt tasks into a tolerant refresh, a warning and an install without `update_cache`. Verify S1 and S2 with `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/apt_refresh_test.exs`. Oracle: restoring `update_cache: true` on an install task fails S1; dropping `ignore_errors` from a refresh fails S2.
  Fault-injection: restored `update_cache: true` on an install task; dropped `ignore_errors` from a refresh
  Caught-by: deployment/FR-306/S1; deployment/FR-306/S2

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate tolerate-an-unreachable-apt-source --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
