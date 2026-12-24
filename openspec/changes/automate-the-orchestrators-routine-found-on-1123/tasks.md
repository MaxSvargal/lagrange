## 1. Routed gates compile on the check host (target: 0 loop host compiles per routed gate while over the floor)

- [x] 1.1 Write `coding-loop/FR-764/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/gate_route_compile_test.exs`, with a stubbed load reader, a `mix` stub that records each call, and `ssh` stubbed to a local lane-gate script that reads the bundle. S1 and S3 are red on the base, which runs `mix gatehouse.remote` in the worktree. Then add the `route_floor` profile key and the no-Mix route client over `Gatehouse.GateSlot.Offload` (design D1). Verify S1 to S3. Oracle: a client that runs any `mix` in the worktree fails S1. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_route_compile_test.exs test/lagrange/loop/gate_route_test.exs` green.
  Fault-injection: the over-floor route runs the ready check (`mix deps.loadpaths`) or `mix gatehouse.remote` in the worktree, so the loop host still compiles
  Caught-by: `coding-loop/FR-764/S1`
- [x] 1.2 Write `coding-loop/FR-764/S4` first in `packages/lagrange_loop/test/lagrange/loop/gate_route_compile_test.exs`, with the remote command a link named `mix` to a recording stub named `lagrange-mix`. S4 is red on the base, which runs `mix gatehouse.remote` under the floor. Then take the bundle route in `Lagrange.Loop.Gate.check/4` whenever the remote command resolves to `lagrange-mix`. Oracle: a check that reads only `GATEHOUSE_LOCAL_ONLY` from its own environment fails S4. {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_route_compile_test.exs test/lagrange/loop/gate_route_test.exs test/lagrange/loop/gate_remote_test.exs` green (29 tests); S4 red on the base (the shim stub recorded `gatehouse.remote prepush --seat check-178`).
  Fault-injection: the shim route taken only while the loop's own environment has `GATEHOUSE_LOCAL_ONLY=1`, so a loop VM without it nests `mix gatehouse.remote` through the shim
  Caught-by: `coding-loop/FR-764/S4`
- [x] 1.3 Write `coding-loop/FR-764/S5` first in the same file, with a remote command that prints the seat's line and `gatehouse.remote: no remote seat check-178` and exits 2. S5 is red on the base, which reads that run as the seat's red. Then read that line as the harness's fault and run the gate here. Oracle: a guard that matches the line only without a seat line fails S5. {tokens: 15000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_route_compile_test.exs test/lagrange/loop/gate_route_test.exs test/lagrange/loop/gate_remote_test.exs test/lagrange/loop/gate_seat_output_test.exs test/lagrange/loop/gate_environment_test.exs` green (43 tests); S5 red on the base (no local `gatehouse.run prepush`).
  Fault-injection: the no-seat guard matches only an output with no seat line, so the shim's seat line makes the exit 2 the seat's red again
  Caught-by: `coding-loop/FR-764/S5`

## 2. Base conflicts resolved by a session (target: base-moved asks only for failed resolutions, from 20 open)

- [ ] 2.1 Write `coding-loop/FR-765/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/base_conflict_session_test.exs`, with a fixture repository whose base and branch both change `lib/a.ex` and a scripted coder session. S1 is red on the base, which opens the ask. Then make the FR-470 resolution the default and start it as its own session (design D2). Verify S1 to S3. Oracle: a resolution run inside the task's session fails S1's own-session check. {tokens: 40000} {tier: standard}

## 3. Waits that are not asks (target: 0 open asks that are waits, from 29)

- [ ] 3.1 Write `coding-loop/FR-766/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/self_wait_test.exs`, with two fixture runs of one change and a stubbed seat report. S1 to S3 are red on the base, which asks or exits 75. Then add the `after:` and `gate:` holds and their lift checks (design D3). Verify S1 to S3. Oracle: a hold that lifts on convergence alone, not on the branch holding the commit, fails S1. {tokens: 40000} {tier: standard}

## 4. Disk watermark (target: 0 hand clean-ups; every gc reported)

- [ ] 4.1 Write `coding-loop/FR-767/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/disk_watermark_test.exs`, with a stubbed free-share reader and fixture worktrees, one finished and one parked. S1 and S3 are red on the base, which starts the run. Then add the pre-start check, the build removal and the `disk_gc` event (design D4). Verify S1 to S3. Oracle: a gc that removes the `_build` of the parked run fails S2, and a watch that starts the run while still under the floor fails S3. {tokens: 30000} {tier: standard}

## 5. Delegation (target: 0 orchestrator polls per delegated brief)

- [ ] 5.1 Write `coding-loop/FR-768/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/delegate_brief_test.exs`, with a stub agent CLI and `systemd-run` stubbed to a local process. All are red on the base, which has no command. Then add `mix lagrange.loop delegate` and the exit-driven inbox item (design D5). Verify S1 to S3. Oracle: a command that reads the log's last line to decide the end fails S1. {tokens: 40000} {tier: standard}

## 6. Approved text stays approved (target: 0 approved changes edited by a pushed draft, from 2)

- [x] 6.1 Write `verification/FR-1429/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approved_edit_guard_test.exs`, with a bare remote, the shipped pre-push hook and `GATEHOUSE_ACTOR` unset. S1 and S2 are red on the base. Then add the check to `mix openspec.check` for `draft/*` pushes (design D6). Verify S1 to S3. Oracle: a check that reads the status from the branch passes a branch that flips the status, and fails a variant of S1 that does. {tokens: 30000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/approved_edit_guard_test.exs` green; the push runs the shipped hook with a `mix` stub that records what it hands `mix openspec.check`, and the check runs on that hand-over; S1 and S2 red on the base hook, which hands over no draft head.
  Fault-injection: packages/gatehouse/priv/githooks/pre-push -- the hook handed `mix openspec.check` an empty `GATEHOUSE_PUSH_DRAFT`, as the base does
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approved_edit_guard_test.exs:88 -- "a draft branch that edits an approved proposal is refused"; also :109 and :138
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approved_edits.ex -- the status was read from the pushed branch (`HEAD:`) instead of the remote's main
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approved_edit_guard_test.exs:138 -- "a branch that flips the status to draft is still refused"

## 7. Load-driven turn limit (target: one recorded step per change of limit; seats under their floor at the limit)

- [ ] 7.1 Write `coding-loop/FR-769/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/turn_limit_step_test.exs`, with a stubbed load reader per seat and a fake clock. All are red on the base, which never changes the limit. Then add the step to the watch tick, the `turn_limit_step` event and its rows in `metrics` (design D7). Verify S1 to S4. Oracle: a step that raises with free slots fails S1's precondition variant; one that ignores `turn_max` fails S3. {tokens: 30000} {tier: standard}
