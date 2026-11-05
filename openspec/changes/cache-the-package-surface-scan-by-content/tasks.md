## 1. Baseline

- [ ] 1.1 Record the oracle before any edit: `mix gatehouse.step package_surface --format json` on the tree this change starts from, kept as a file, and its wall and CPU at a 1-minute load under 10.
  {no-behavior: measurement only}

## 2. Cache

- [ ] 2.1 Write `testing/FR-1052/S1` and `S2` first in `packages/gatehouse/test/gatehouse/package_surface_cache_test.exs`; S1 is red on `main`, where every run parses every file. Then fold the walks and cache the facts by design D1. Verify S1, S2 and the existing `package_surface` tests. Oracle: the JSON of task 1.1 equals the JSON after the change, byte for byte; a cache keyed by path alone passes S1 and fails S2.
- [ ] 2.2 Measure as in task 1.1 with a warm cache. Target: wall at or under 3 s and VM CPU at or under 4 s at a 1-minute load under 10, from 14.8 s and 20.2 s. Record it with `MEASURED <date>` and the load in the design.
  {no-behavior: measurement only}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate cache-the-package-surface-scan-by-content --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
