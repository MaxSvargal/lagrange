## 1. The identity

- [ ] 1.1 Write `coding-loop/FR-310/S1` first in `packages/lagrange_loop/test/lagrange/loop/code_identity_test.exs`: compile a fixture module into a temporary code path, load it, record the identity, compile the module again on disk with another body, check; red on `main` while `Lagrange.Loop.CodeIdentity` does not exist. Then add `CodeIdentity.record/0` and `check/1` by design D1. Verify S1. Oracle: the check before the recompile returns `:same`, the one after returns `{:changed, %{modified: [mod]}}` with the fixture module and equal lock digests; touching the beam with identical bytes keeps `:same`, so a check by file mtime fails that assertion. {tier: standard}
  Fault-injection: `check/1` compares only the lock digest, and then it scans only modules not loaded yet.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/code_identity_test.exs`.

## 2. The watch

- [ ] 2.1 Write `coding-loop/FR-310/S2` and `S5` first in `packages/lagrange_loop/test/lagrange/loop/watch_restart_test.exs` over the fixture repository of `watch_unit_test.exs`, with an `:identity` seam that answers per call and the `:start` seam recording each start; S2 red on `main`, where the tick starts the change. Then record the identity in the `watch` and `run` commands and check it in `watch_ticks/3` before `Watch.tick/2` by design D2. Verify S2, S5 and `watch_unit_test.exs`. Oracle: in S2 the `:start` seam is never called, no `Loop` row and no `watch_started` event exist, and the fixture checkout has no `FETCH_HEAD`; in S5 ten `:same` answers give ten ticks and no exit. {tier: standard}
  Fault-injection: the identity check is removed from `watch_ticks/3`, and then the check runs after `Watch.tick/2` instead of before it, so a new start is allowed after the change was seen.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/watch_restart_test.exs`.
- [ ] 2.2 Write `coding-loop/FR-310/S3` and `S4` first in the same file; red while the watch never exits on a change. Then add the stable-change exit and the 30-minute cap by design D2, with the clock seam the health items use. Verify S3 and S4. Oracle: `catch_exit/1` returns `{:shutdown, 75}` after the second equal `{:changed, ...}` answer and not after the first; the change line appears once in the captured output; with answers A, B, B the exit comes on the third check, and with a live task the exit waits for it or for the clock to pass 30 minutes. {tier: standard}
  Fault-injection: the watch exits with `{:shutdown, 0}` in place of 75, and then it exits on the first changed check without waiting for a second equal one.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/watch_restart_test.exs`.
- [ ] 2.3 Write `coding-loop/FR-310/S6` first in `packages/lagrange_loop/test/service_unit_test.exs`; red while the systemd unit has no `RestartForceExitStatus`. Then add the line to `ServiceUnit`'s systemd render by design D5. Verify S6 and the file's existing tests. Oracle: the systemd body holds both `Restart=on-failure` and `RestartForceExitStatus=75`, the launchd body `SuccessfulExit` with `<false/>`. {tier: standard}
  Fault-injection: the line is written as `RestartForceExitStatus=0`.
  Caught-by: `packages/lagrange_loop/test/service_unit_test.exs`.

## 3. The runs

- [ ] 3.1 Write `coding-loop/FR-311/S1` and `S4` first in `packages/lagrange_loop/test/lagrange/loop/code_changed_run_test.exs` with the recorded agent turns of the runner tests and the `:identity` seam turning to `{:changed, ...}` after the first turn; red on `main`, where the second turn runs. Then add the safe-point check to `Runner` and `PlanRun` and the `coding-loop/FR-281` exemption by design D3 and D4. Verify S1, S4 and the runner and plan suites. Oracle: one `code_changed` event with `at: "turn"`, the first task's commit on the branch, no second turn in the transcript log, `catch_exit/1` is `{:shutdown, 75}` and the loop row's outcome is `nil`; in S4 the next tick starts a plan run of the change. {tier: standard}
  Fault-injection: the run records `code_changed` and goes on to the next turn, and then it finishes the loop `failed` before exiting.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/code_changed_run_test.exs`.
- [ ] 3.2 Write `coding-loop/FR-311/S2` and `S3` first in the same file through `Watch.run_started/3` and the task path, with a runner that raises `UndefinedFunctionError` for `Lagrange.Loop.Git.start_point/3`; S2 red on `main`, where the loop ends `failed`. Then classify the crash in `Watch.guarded/5` by design D4. Verify S2 and S3. Oracle: S2 has a `code_changed` event of kind `environment` holding `start_point/3`, no `crashed` event, no failed task run and exit 75; S3, with `:same`, has a `crashed` event and outcome `failed`. {tier: standard}
  Fault-injection: every `UndefinedFunctionError` is classified `code_changed` without the identity check, and then the classification records the event but still ends the loop `failed`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/code_changed_run_test.exs`.
- [ ] 3.3 Write `coding-loop/FR-311/S5` first in `packages/lagrange_loop/test/lagrange/loop/watch_orphan_test.exs`; red on `main`, where the fourth orphaning exhausts the change. Then exempt `code_changed` orphanings from the count in `Watch.ran/3` by design D4. Verify S5 and the file's `coding-loop/FR-015` scenarios. Oracle: the tick starts the change with `resumed` naming the newest loop's branch and writes no exhausted inbox item; a fifth plain orphaning leaves the change startable, and two more exhaust it. {tier: standard}
  Fault-injection: the exemption is removed, and then it exempts every orphaning so a plain orphan never exhausts.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/watch_orphan_test.exs`.

## 4. The host

- [ ] 4.1 {person: person/001-after-the-change-lands-and-the.md} After the change lands and the loop host is converged, bump the RESHER pin on the dev server and compile while the watch runs. Record in the design's Measurements, as `MEASURED <date>`, the time from the compile's end to the watch's exit 75, the restart's wall, and that each running loop resumed from its branch with no `crashed` event. Verify one change line and one exit in the unit's journal. {no-behavior: a recorded run on the real host; the logic is graded by 2.1 to 3.3} {tier: standard}

## 5. Gates

- [ ] 5.1 Run `mix gatehouse.openspec.id_next coding-loop --peek` and confirm `coding-loop/FR-310` and `FR-311` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate restart-the-watch-on-new-code --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
