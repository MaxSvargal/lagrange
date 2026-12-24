## 1. Phases and the two bounds

- [x] 1.1 Write `coding-loop/FR-724/S5` first in `packages/lagrange_loop/test/lagrange/loop/loop_phase_test.exs`, with a stubbed coder and a stubbed check that record the row's phase when called. It is red on the base, which has no `phase`. Then add `phase`, `phase_at` and the `:phase` action to `Lagrange.Loop.Store.Loop` with its migration (`mix ash.codegen`), and the phase writes of design D1 in `Lagrange.Loop.Runner`. Oracle: a runner that writes `turn` before it takes the turn slot puts `turn` in the coder stub's record while a second loop holds the only turn slot. {tokens: 50000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/loop_phase_test.exs` green, and `mix ash.codegen --check` exits 0.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the original runner exposed no phase to the coder or the check.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/loop_phase_test.exs -- coding-loop/FR-724/S5.
- [x] 1.2 After 1.1, write `coding-loop/FR-724/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/phase_room_test.exs`, with the scripted `systemctl` of `in_flight_units_test.exs` (`coding-loop/FR-552`) and loop rows in each phase. S1 is red on the base, which starts none of the 6. Then add `Limits.gate_waits/1` and the phase counts to `Watch.room/1` by design D1, with the wait reason. Oracle: a room that counts `gate` as a turn starts 0 in S1; one that ignores `gate_waits` starts 1 in S2; one that drops the memory bound starts 1 in S3. {after: 1.1} {tokens: 50000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/phase_room_test.exs test/lagrange/loop/limits_memory_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- counting every gate as a turn started no loop in S1 and ignored the independent waiting and memory bounds.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/phase_room_test.exs -- coding-loop/FR-724/S1 to S3.

## 2. The park

- [ ] 2.1 Write `coding-loop/FR-725/S1`, `S2` and `S5` first in `packages/lagrange_loop/test/lagrange/loop/gate_park_test.exs`, with the `:route` and `:remote_command` options of `Lagrange.Loop.Gate` (`coding-loop/FR-723`) and a pool of stub slots. S1 is red on the base, where the remote run is attached and the loop keeps slot 3. Then add the `gating` state with `gate_park` and `wake` to `Lagrange.Loop.Store.TaskRun`, the attributes of design D3 and their migration, the detached start in `Gate.check/4` returning the id, and the park of design D3 in the runner, with the outcome `gating` on `Loop`. Oracle: a park that returns the slot before `Worktree.keep/2` loses the turn's file from the kept ref in S1. {after: 1.2} {tokens: 70000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_park_test.exs test/lagrange/loop/gate_route_test.exs test/lagrange/loop/slot_wait_test.exs` green.
- [ ] 2.2 After 2.1, write `coding-loop/FR-725/S3` and `S4` first in the same file. S3 is red while a local route never parks. Then add rules 3 and 4 of design D2 and the `park` word on the route line. Oracle: a rule that compares the bound with the remote seat's finish, not the local one, keeps the slot in S3. {after: 2.1} {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_park_test.exs` green.

## 3. The wake

- [ ] 3.1 Write `coding-loop/FR-726/S4` and `S5` first in `packages/lagrange_loop/test/lagrange/loop/gate_wake_watch_test.exs`, with a stub `ssh` on the scoped `PATH` that answers `status ID` lines (`deployment/FR-483`). S5 is red on the base, which knows no wake. Then add the status read of design D4 to the watch's tick, in process through `Gatehouse.HeavyRun.Remote.follow/3`, the wake rank, and the start of `mix lagrange.loop wake RUN` as a unit. Oracle: a watch that reads the status through a Mix subprocess records a `mix` call in the stub's log. {after: 2.2} {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_wake_watch_test.exs test/lagrange/loop/watch_share_test.exs` green.
- [ ] 3.2 After 3.1, write `coding-loop/FR-726/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/gate_wake_test.exs`, with a stubbed `mix gatehouse.remote attach` command, a stubbed coder and a pool whose slots carry `<n>.key` files. S1 is red on the base. Then add `Runner.wake/3` and the `wake` subcommand by design D4: the slot order, the restore, the attach, the green close on the recorded verdict and the red resume. Oracle: a slot order that ignores the build key takes slot 6 in S1. {after: 3.1} {tokens: 70000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_wake_test.exs test/lagrange/loop/parked_slot_test.exs` green.
- [ ] 3.3 After 3.2, write `coding-loop/FR-726/S3` first in the same file, with a stub account config directory holding the session's transcript under slot 3's project directory. It is red while the wake copies nothing. Then copy the transcript into the new path's project directory before the resume (design D4). Oracle: a copy into the old path's directory leaves slot 5's project directory empty when the stub coder is called. {after: 3.2} {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_wake_test.exs` green.

## 4. The failure cases

- [ ] 4.1 Write `coding-loop/FR-727/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/gate_lost_test.exs`, with the stub `ssh` of 3.1 and a stubbed clock. S1 is red on the base. Then add the loss rules, the second-loss local run, the unreachable listing and the host rule of design D5. Oracle: a watch that treats a failed status read as a loss wakes the run at the first tick of S3; one that ignores `gate_host` starts a wake in S4. {after: 3.3} {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_lost_test.exs` green.
- [ ] 4.2 After 4.1, write `coding-loop/FR-727/S5` and `S6` first in the same file. S5 is red while a refused resume ends the run as a harness fault. Then route a refused resume to the fresh-session path with the handoff prompt and `session_lost`, keep the attempt count, and fail a run whose kept ref is gone. Oracle: a fresh session that resets the attempt count gives attempt 1 in S5. {after: 4.1} {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_lost_test.exs` green.

## 5. The metric

- [ ] 5.1 Write `coding-loop/FR-728/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/turn_share_test.exs`, with recorded `loop_started`, `wake_started`, `turn` and `loop_ended` events. S1 is red on the base, which prints no `turn share`. Then add the share of design D6 to `Lagrange.Loop.Status.metrics/4`, its printed row and `turn_share` in `--json`, and record `wake_started` at the wake's start. Oracle: a share over the loop's first-to-last event time gives 450 over 4200 s in S2. {after: 3.2} {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/turn_share_test.exs test/lagrange/loop/loop_metrics_test.exs` green.

## 6. Gates

- [ ] 6.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate park-a-loop-while-its-gate-runs --strict`, then a prepush on the check host on the current main. Verify each exits 0. {after: 5.1} {tokens: 15000} {no-behavior: gate runs; no logic} {tier: standard}

## 7. Real hosts

- [ ] 7.1 After 6.1 lands and dev1's loop runs a pin that includes it, read `mix lagrange.loop metrics --days 3` and the phases of the live units on dev1 at a busy hour, and record MEASURED in `docs/agents/measurements.md`: the turn share per product against 35.8 % and 27.7 %, the count of units per phase, and the median wake slot take from the `prepared` events labelled `wake`. Verify the row names the window and the host. {after: 6.1} {no-behavior: a measurement; the logic is graded by 1.1 to 5.1} {tokens: 10000} {tier: standard}
