## 1. Baseline

- [x] 1.1 Record the oracle before any edit: `mix gatehouse.step package_surface --format json` on the tree this change starts from, kept as a file, and its wall and CPU at a 1-minute load under 10.
  {no-behavior: measurement only}
  Recorded at load 11 to 15, not under 10: `{"status":"passed","step":"package_surface","findings":[]}`, 16.42 s median wall (design, Measurements).

## 2. Cache

- [x] 2.1 Write `testing/FR-1052/S1` and `S2` first in `packages/gatehouse/test/gatehouse/package_surface_cache_test.exs`; S1 is red on `main`, where every run parses every file. Then fold the walks and cache the facts by design D1. Verify S1, S2 and the existing `package_surface` tests. Oracle: the JSON of task 1.1 equals the JSON after the change, byte for byte; a cache keyed by path alone passes S1 and fails S2.
  Oracle held: `mix gatehouse.step package_surface --format json` printed `{"status":"passed","step":"package_surface","findings":[]}` before and after. A finer oracle compared `render`, `problems`, `stale`, `exports`, `options`, `logic_as_data`, `env_reads`, `os_env_reads`, `dsl_errors`, `classes` and the calls and names its consumers use, for every package, old module and new on one tree: 887 lines, 0 differ once map iteration order is normalized.
  Fault-injection: packages/gatehouse/lib/gatehouse/package_surface.ex -- `facts/1` keyed by path alone in `:persistent_term`, bypassing `SourceCache.fetch/4`
  Caught-by: packages/gatehouse/test/gatehouse/package_surface_cache_test.exs:113 -- an edited consumer is the only file read again, and the export it dropped is reported
  Fault-injection: packages/gatehouse/lib/gatehouse/package_surface.ex -- `facts/1` scans the file on every call, no cache
  Caught-by: packages/gatehouse/test/gatehouse/package_surface_cache_test.exs:100 -- a second run with nothing changed parses no file and reports the same
- [x] 2.2 Measure as in task 1.1 with a warm cache. Target: wall at or under 3 s and VM CPU at or under 4 s at a 1-minute load under 10, from 14.8 s and 20.2 s. Record it with `MEASURED <date>` and the load in the design.
  {no-behavior: measurement only}
  Warm run at load 17.5 to 20.4, not under 10: 2.92 s wall and 3.57 s VM CPU, median of 3, from 12.77 s and 17.64 s (design, Measurements).

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate cache-the-package-surface-scan-by-content --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
  `mix precommit` and the validation exit 0. `mix gatehouse.openspec.ids` exits 1 on `testing/FR-1050` and `FR-1051`, claimed by `scan-the-repository-once-per-gate-run` and `schedule-the-debt-before-its-dates`; this change claims neither.
