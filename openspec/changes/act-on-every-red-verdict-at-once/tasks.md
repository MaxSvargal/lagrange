## 1. The verdict stream

- [x] 1.1 Write `deployment/FR-359/S1` to `S5` first in `packages/lagrange_host/test/loop_host_verdicts_test.exs`, driving the role's `lagrange-verdict` and `lagrange-verdicts` scripts and a stubbed `lagrange-prepush` in a temp directory; S1 is red on the base, where the run ends in an exit file only. Then add the writer, the reader with `--follow --after ID`, the boot unit and the `started` row of design D1 to D3, and call the writer from `lagrange-prepush`, `lagrange-green` (each tier) and `lagrange-serve`. Verify S1 to S5 and the existing `loop_host_prepush_test.exs`, `loop_host_green_proof_test.exs` and `lagrange_serve_script_test.exs`. Oracle: a writer that writes in two `printf` calls interleaves under S3; a reader that keys by commit alone drops the second run of S3; a boot unit that writes `lost` for every `started` row fails S4.
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_verdicts_test.exs test/loop_host_prepush_test.exs test/loop_host_green_proof_test.exs test/lagrange_serve_script_test.exs`; `mix test ops/test/land_test.exs` (a rehearsal with nothing to record no longer fails the landing on an empty commit).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-verdict -- `append` wrote the row in two writes (head, then tail)
  Caught-by: packages/lagrange_host/test/loop_host_verdicts_test.exs:253 -- "two writers ending in the same second write whole rows, and a retried row is read once"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush -- the launcher wrote the end row with exit 0 when it queued the unit, as the wrapper of land-1113e did
  Caught-by: packages/lagrange_host/test/loop_host_verdicts_test.exs:155 -- "a red prepush is one row with its failed steps, written by the run as it ends, not by the start"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-verdicts -- rows keyed by commit instead of row id
  Caught-by: packages/lagrange_host/test/loop_host_verdicts_test.exs:253 -- the second run of each commit was dropped
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-verdict -- `boot` wrote `lost` for every `started` row
  Caught-by: packages/lagrange_host/test/loop_host_verdicts_test.exs:291 -- "a run the earlier boot left unfinished is lost, naming the boot; ended and current runs are not"
  Fault-injection: ops/lib/land.ex -- the rehearse step committed its record even when it was unchanged
  Caught-by: ops/test/land_test.exs:303 -- "a rehearsal that leaves its record unchanged commits nothing and lands on"
- [ ] 1.2 After 1.1, install the scripts, the group directory, the path unit and the boot unit in the `loop_host` role behind `lagrange_verdicts: true`, with its Molecule scenario asserting the units and the append-only file. Verify the scenario and `mix host.converge --check` on staging. {no-behavior: role configuration graded by its scenario} {tier: standard}

## 2. Classify and act

- [x] 2.1 After 1.1, write `coding-loop/FR-354/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/verdict_class_test.exs` from fixture rows and failures files; S1 is red on the base, where no classifier exists. Then add the classifier of design D5 and D6. Verify S1 to S4. Oracle: dropping the first-run condition passes S1 and fails S3; dropping the load bound passes S4 only by luck of the fixture, so S4 keeps load 2 with timeouts present in another step.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/verdict_class_test.exs` (7 tests, S1 to S4 green).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/verdict_class.ex -- the first-run condition dropped, so a rerun red with the same timeouts is load again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/verdict_class_test.exs:105 -- "the rerun of a load red that is red again with the same timeouts is code" (and :121)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/verdict_class.ex -- the load bound dropped, so timeouts at load 2 are load
  Caught-by: packages/lagrange_loop/test/lagrange/loop/verdict_class_test.exs:165 -- "timeouts alone at load 2 are code: the load bound holds"
- [x] 2.2 After 2.1, write `coding-loop/FR-355/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/verdict_react_test.exs` with a fake heavy queue and a fake lane starter; S1 is red on the base. Then add `lagrange-react` (`mix lagrange.loop react`) with its cursor, the rules and the flake-ledger write. Verify S1 to S5. Oracle: moving the cursor before the action is recorded fails S5; keying the fix lane by commit alone starts two lanes for two gates and is caught by S4's item count.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/verdict_react_test.exs` (7 tests, S1 to S5 green).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/verdict_react.ex -- the acted key saved before the action ran, so a failed queue is never retried
  Caught-by: packages/lagrange_loop/test/lagrange/loop/verdict_react_test.exs:221 -- "a load rerun that could not be queued is queued by the next pass, once" (and :231)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/verdict_react.ex -- the fix lane keyed by commit alone
  Caught-by: packages/lagrange_loop/test/lagrange/loop/verdict_react_test.exs:208 -- "code reds of one commit in two gates open an item and a fix lane each"

## 3. The alarm

- [x] 3.1 After 2.2, write `coding-loop/FR-356/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/idle_red_alarm_test.exs` with an injected clock and a recording sender; S1 is red on the base. Then add the idle check, the hourly repeat, the clear and the dead-man ping of design D8. Verify S1 to S4. Oracle: an idle check that ignores queued runs fails S2; a repeat keyed by repository instead of row sends twice in S1.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/idle_red_alarm_test.exs` (6 tests, S1 to S4 green).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/idle_red_alarm.ex -- the idle check ignored queued reruns
  Caught-by: packages/lagrange_loop/test/lagrange/loop/idle_red_alarm_test.exs:113 -- "a load red whose rerun is queued is not idle"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/idle_red_alarm.ex -- the inbox item of a red row alarmed apart from its row, and no hourly spacing
  Caught-by: packages/lagrange_loop/test/lagrange/loop/idle_red_alarm_test.exs:91 -- "a code red standing idle from 03:00 alerts once at 03:15 and not again before 04:15"
- [ ] 3.2 After 3.1, install the alerting send and one healthchecks check per loop host in the `loop_host` role. Verify the role's Molecule scenario and one test alert on staging recorded under this task. {no-behavior: role configuration and one delivery check} {tier: standard}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate act-on-every-red-verdict-at-once --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
