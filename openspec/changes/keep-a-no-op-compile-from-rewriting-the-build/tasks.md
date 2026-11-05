## 1. Cause

- [ ] 1.1 Write `testing/FR-1053/S1` first in `ops/test/noop_compile_test.exs`; it is red on `main` with 38 `Consolidated` lines. Then find the write by design D1 and remove its cause. Verify S1, `mix gatehouse.step boundary.packages` and `mix precommit`. Oracle: `--no-protocol-consolidation` passes the `Consolidated` half of S1 and fails its modification-time half, which is why S1 checks both.
  Open on SCR-001: S1 passes only with the `compile.boundary_view_v2` exception it proposes; the cause and the fix are in design D3.
  Fault-injection: mix.exs -- the `"deps.loadpaths": &keep_consolidated/1` alias key renamed to `"deps.loadpaths.off"`
  Caught-by: ops/test/noop_compile_test.exs:38 -- a second compile with nothing changed consolidates nothing and writes no build file
- [x] 1.2 Measure `MIX_ENV=test mix compile` on a no-op tree three times at a 1-minute load under 10. Target: median wall at or under 3.0 s and user plus system CPU at or under 5.0 s, from 4.74 s and 6.9 s. Record it with `MEASURED <date>` and the load in the design.
  {no-behavior: measurement only}
  Measured at load 18 to 31, not under 10: median 9.26 s wall and 10.34 s CPU before, 1.71 s and 3.68 s after (design, Measurements).

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate keep-a-no-op-compile-from-rewriting-the-build --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
  `mix precommit` and the validation exit 0. `mix gatehouse.openspec.ids` exits 1 on `testing/FR-1050` and `FR-1051`, claimed by `scan-the-repository-once-per-gate-run` and `schedule-the-debt-before-its-dates`; this change claims neither.
