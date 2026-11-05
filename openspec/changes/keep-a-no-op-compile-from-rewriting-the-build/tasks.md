## 1. Cause

- [ ] 1.1 Write `testing/FR-1053/S1` first in `ops/test/noop_compile_test.exs`; it is red on `main` with 38 `Consolidated` lines. Then find the write by design D1 and remove its cause. Verify S1, `mix gatehouse.step boundary.packages` and `mix precommit`. Oracle: `--no-protocol-consolidation` passes the `Consolidated` half of S1 and fails its modification-time half, which is why S1 checks both.
- [ ] 1.2 Measure `MIX_ENV=test mix compile` on a no-op tree three times at a 1-minute load under 10. Target: median wall at or under 3.0 s and user plus system CPU at or under 5.0 s, from 4.74 s and 6.9 s. Record it with `MEASURED <date>` and the load in the design.
  {no-behavior: measurement only}

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate keep-a-no-op-compile-from-rewriting-the-build --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
