## 1. The cheap stage (`testing/FR-1309`)

- [x] 1.1 Write `testing/FR-1309/S1` to `S3` first in `packages/gatehouse/test/gatehouse/gates_cheap_stage_test.exs` over fixture `gate_step` events in a temporary events file; red with no stage reader. Then read the cheap stage from `Gatehouse.Catches` events in `Gatehouse.Gates.main/3` for the gate named `prepush` and print the stage line (design D1, D4). Verify S1 to S3 and `gates_test.exs`. Oracle: a reader that takes the mean instead of the median puts a step with one 900 s outlier among 12 s passes out of the stage in S1's fixture. {tokens: 35000}
  Verified: S1 to S3 red with no stage line, then green; `gates_test.exs` and `first_red_test.exs` green. The reader is `Gatehouse.Catches.cheap/3`; `Gatehouse.Gates.Cheap.stage/3` prints the line from `run_steps/3`, which `main/3` runs inside the heavy seat.
  Fault-injection: packages/gatehouse/lib/gatehouse/catches.ex -- `Catches.cheap/3` compares the mean of the passes instead of their median.
  Caught-by: packages/gatehouse/test/gatehouse/gates_cheap_stage_test.exs -- (S1: `text`, nine 12 s passes and one 900 s, leaves the stage).

## 2. The stop (`testing/FR-1308`)

- [x] 2.1 After 1.1 and the run-wide failed flag of `testing/FR-1123` (`slim-the-docker-tier` 10.1) land, write `testing/FR-1308/S1` to `S4` and `S6` first in `packages/gatehouse/test/gatehouse/gates_cheap_stop_test.exs` with stub steps of fixed durations; S1 and S2 red on the base, where `affected` starts and `boundary.packages` runs on. Then add the stop to `Gatehouse.Gates.run/2` behind the stage option: let started cheap steps finish, end running expensive steps the way `Gatehouse.Capped` does, start none, mark them `not run: cheap red in <step>`, and skip the setting under `--all` or `GATEHOUSE_CHEAP_STOP=0` (design D2, D3). Verify S1 to S4, S6 and `gates_beside_test.exs`. Oracle: a stop that also skips cheap steps already started loses `openspec.check`'s findings in S1. {tokens: 50000}
  Verified: S1 to S3 red on the base (`affected` started, `boundary.packages` ran on), then S1 to S4, S6 and `testing/FR-1309/S2` green, with `gates_test.exs`, `gates_beside_test.exs`, `gates_yield_test.exs` and `gates_cheap_stage_test.exs`. Built without the `testing/FR-1123` flag, which has not landed: the scheduler in `Gatehouse.Gates.run/2` holds every running step, so it stops a whole step, its BEAM processes and the OS processes its ports opened (`Gatehouse.Gates.Yield.processes/1`); the flag stays needed only to stop unit lanes inside one running step, which the stop ends whole.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- the stop also ends the cheap steps already started.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- it leaves the OS processes of a stopped step running.
  Caught-by: packages/gatehouse/test/gatehouse/gates_cheap_stop_test.exs -- (S1 and S3: `text` and `openspec.check` lose their findings; S2: the `sleep` of `boundary.packages` outlives the run). The stubs end when a conductor releases them in the spec's order, so no test waits on a clock; the settings are read through the `:cheap_env` seam of `Gatehouse.Config`, and `gates_cheap_stage_test.exs` moved to it off `System.put_env`.
- [x] 2.2 After 2.1, write `testing/FR-1308/S5` first in the same file, comparing start offsets of a five-step fixture gate with the rule on and off; it is green on 2.1 and guards D2. Verify S5. Oracle: holding expensive steps until the cheap stage ends makes S5 fail by the cheap stage's length. {tokens: 20000}
  Verified: S5 green on 2.1 with the rest of `gates_cheap_stop_test.exs`. It compares, for `compile` and `affected`, the number of landings before each start and the start offset from the first start, rule on against `GATEHOUSE_CHEAP_STOP=0`, within 1000 ms; `compile` starts before any step lands.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- the scheduler in `Gatehouse.Gates.run/2` holds every step outside the cheap stage until each cheap step has landed.
  Caught-by: packages/gatehouse/test/gatehouse/gates_cheap_stop_test.exs -- (S5: `compile started after 3 landings, not 0`). The landing count stands for the cheap stage's length, so the test waits on no clock; the conductor releases held stubs after 5 s of quiet, so a hold fails an assertion, not the test timeout.

## 3. Measure

- [x] 3.1 {no-behavior: measurement} After 2.1 reaches dev1, count over one week the prepush runs whose log shows an `affected` lane line after a cheap step's red, and the seat seconds of runs ended by a cheap red; oracle: 0 such runs, and a red run's tail after its first cheap red under 60 s; `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate stop-a-prepush-at-its-first-cheap-red --strict`. Verify each exits 0. {tokens: 15000}
  Verified: each exits 0 on the tree of 2.2 (`id collisions: 0`, `openspec: clean`, the change valid); 3.1 stays open until 2.1 reaches dev1.
