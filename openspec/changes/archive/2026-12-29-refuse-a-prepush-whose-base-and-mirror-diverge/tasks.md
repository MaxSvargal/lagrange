## 1. The refusal (`testing/FR-1320`)

- [x] 1.1 Write `testing/FR-1320/S1` to `S6` first in `packages/gatehouse/test/gatehouse/base_mirror_ahead_test.exs` over fixture repositories with local bare remotes; S1 and S2 red on the base, which starts the steps. Then add the ancestry check beside `not_behind/6` in `Gatehouse.Base` and the refusal in `Gatehouse.Gates` (design D1 to D4). Verify S1 to S6 and `base_test.exs`. Oracle: a check that compares only the behind count passes S1's 235-ahead fixture.
  Verified: `mix test` of `base_mirror_ahead_test.exs` and `base_mirror_test.exs`, 15 passed. The refusal rides the existing `{:error, text}` of `Gatehouse.Base.mirror/2`, which `Gatehouse.Gates` already refuses before any step.
  Fault-injection: packages/gatehouse/lib/gatehouse/base.ex -- the ahead clause became `true -> :ok`, so an ahead or diverged base passed
  Caught-by: packages/gatehouse/test/gatehouse/base_mirror_ahead_test.exs -- S1, S2 and S4 (4 of 7 tests red)

## 2. Measure

- [x] 2.1 {no-behavior: measurement} After 1.1 reaches the Mac seat, run a prepush with a base ahead of its mirror and record the seconds to the refusal; oracle: under 10 s; `MEASURED <date>` in `docs/agents/measurements.md`. {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate refuse-a-prepush-whose-base-and-mirror-diverge --strict`. Verify each exits 0.
  Verified: `mix precommit` exit 0, `openspec validate --strict` valid, `mix gatehouse.openspec.ids` 0 collisions, `mix gatehouse.openspec.check` clean, `mix gatehouse.handback` finished with no red and left the heavy tiers to dev1.
