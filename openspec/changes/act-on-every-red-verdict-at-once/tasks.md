## 1. The verdict stream

- [ ] 1.1 Write `deployment/FR-359/S1` to `S5` first in `packages/lagrange_host/test/loop_host_verdicts_test.exs`, driving the role's `lagrange-verdict` and `lagrange-verdicts` scripts and a stubbed `lagrange-prepush` in a temp directory; S1 is red on the base, where the run ends in an exit file only. Then add the writer, the reader with `--follow --after ID`, the boot unit and the `started` row of design D1 to D3, and call the writer from `lagrange-prepush`, `lagrange-green` (each tier) and `lagrange-serve`. Verify S1 to S5 and the existing `loop_host_prepush_test.exs`, `loop_host_green_proof_test.exs` and `lagrange_serve_script_test.exs`. Oracle: a writer that writes in two `printf` calls interleaves under S3; a reader that keys by commit alone drops the second run of S3; a boot unit that writes `lost` for every `started` row fails S4.
- [ ] 1.2 After 1.1, install the scripts, the group directory, the path unit and the boot unit in the `loop_host` role behind `lagrange_verdicts: true`, with its Molecule scenario asserting the units and the append-only file. Verify the scenario and `mix host.converge --check` on staging. {no-behavior: role configuration graded by its scenario}

## 2. Classify and act

- [ ] 2.1 After 1.1, write `coding-loop/FR-354/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/verdict_class_test.exs` from fixture rows and failures files; S1 is red on the base, where no classifier exists. Then add the classifier of design D5 and D6. Verify S1 to S4. Oracle: dropping the first-run condition passes S1 and fails S3; dropping the load bound passes S4 only by luck of the fixture, so S4 keeps load 2 with timeouts present in another step.
- [ ] 2.2 After 2.1, write `coding-loop/FR-355/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/verdict_react_test.exs` with a fake heavy queue and a fake lane starter; S1 is red on the base. Then add `lagrange-react` (`mix lagrange.loop react`) with its cursor, the rules and the flake-ledger write. Verify S1 to S5. Oracle: moving the cursor before the action is recorded fails S5; keying the fix lane by commit alone starts two lanes for two gates and is caught by S4's item count.

## 3. The alarm

- [ ] 3.1 After 2.2, write `coding-loop/FR-356/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/idle_red_alarm_test.exs` with an injected clock and a recording sender; S1 is red on the base. Then add the idle check, the hourly repeat, the clear and the dead-man ping of design D8. Verify S1 to S4. Oracle: an idle check that ignores queued runs fails S2; a repeat keyed by repository instead of row sends twice in S1.
- [ ] 3.2 After 3.1, install the alerting send and one healthchecks check per loop host in the `loop_host` role. Verify the role's Molecule scenario and one test alert on staging recorded under this task. {no-behavior: role configuration and one delivery check}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate act-on-every-red-verdict-at-once --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
