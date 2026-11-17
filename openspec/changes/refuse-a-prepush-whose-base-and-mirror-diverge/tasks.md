## 1. The refusal (`testing/FR-1320`)

- [ ] 1.1 Write `testing/FR-1320/S1` to `S6` first in `packages/gatehouse/test/gatehouse/base_mirror_ahead_test.exs` over fixture repositories with local bare remotes; S1 and S2 red on the base, which starts the steps. Then add the ancestry check beside `not_behind/6` in `Gatehouse.Base` and the refusal in `Gatehouse.Gates` (design D1 to D4). Verify S1 to S6 and `base_test.exs`. Oracle: a check that compares only the behind count passes S1's 235-ahead fixture.

## 2. Measure

- [ ] 2.1 {no-behavior: measurement} After 1.1 reaches the Mac seat, run a prepush with a base ahead of its mirror and record the seconds to the refusal; oracle: under 10 s; `MEASURED <date>` in `docs/agents/measurements.md`.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate refuse-a-prepush-whose-base-and-mirror-diverge --strict`. Verify each exits 0.
