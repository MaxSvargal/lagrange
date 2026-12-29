## 1. Known keys and agent diffs

- [x] 1.1 Write `verification/FR-1271/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/metadata_keys_test.exs` over fixture trees; red on the base, which passes any key. Then add the key list, `metadata_keys` and the value and marker findings to `Gatehouse.OpenSpec.Status` by design D5, and list `hold` and `hold_by` in `docs/agents/conventions.md`, Change metadata. Verify the new test and `status_test.exs`. Oracle: a list that ignores `metadata_keys` fails S3; a check that skips `hold_by` without `hold` fails S2. {tokens: 30000}
  Fault-injection: `packages/gatehouse_openspec/lib/gatehouse/open_spec/status.ex` -- `metadata_keys/1` drops the product's list; S3 finds `owner_team`.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/metadata_keys_test.exs` -- `verification/FR-1271/S3`.
  Fault-injection: `packages/gatehouse_openspec/lib/gatehouse/open_spec/status.ex` -- the `hold_by:` without `hold:` clause is dropped; S2 finds two files.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/metadata_keys_test.exs` -- `verification/FR-1271/S2`.
  Verify: not run in the lane (operator no-check mode). The list also carries `created` and `metric`, which every open change of Lagrange, RESHER and Axonn sets; the watch side of S1 (no run, one inbox item) is task 2.1.
- [x] 1.2 After 1.1, write `verification/FR-1272/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/hold_diff_test.exs` with a base ref and `GATEHOUSE_ACTOR` set per case; red on the base. Then add the rule beside `approval_findings/3` by design D5. Verify the new test and `status_agent_test.exs`. Oracle: a rule that compares only `.openspec.yaml` fails S2. {tokens: 25000}
  Fault-injection: `packages/gatehouse_openspec/lib/gatehouse/open_spec/status.ex` -- `hold_findings/3` compares only `.openspec.yaml`; S2 finds nothing.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/hold_diff_test.exs` -- `verification/FR-1272/S2`.
  Verify: not run in the lane (operator no-check mode). The rule runs in `Status.findings/1` beside `approval_findings/3`.

## 2. The file hold in the watch and the runner

- [x] 2.1 After 1.1, write `coding-loop/FR-427/S1`, `S3`, `S4` and `coding-loop/FR-428/S1`, `S2` first in `packages/lagrange_loop/test/lagrange/loop/file_hold_test.exs` over a fixture repository; red on the base, which starts C. Then read `hold` in `Watch.read/2`, add the mirror and its lift by design D1, the sources in `Status`, the `resume --change` message, and the `run --by orchestrator` refusal. Verify the new test and `priority_hold_test.exs`. Oracle: a `resume --change` that lifts the mirror fails FR-428/S1. {tokens: 40000}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/spend.ex` -- `resume/3` lifts the mirror too; FR-428/S1 starts C after `resume`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/file_hold_test.exs` -- `coding-loop/FR-428/S1`.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/file_hold.ex` -- the mirror is never lifted; FR-427/S3 finds C unstarted.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/file_hold_test.exs` -- `coding-loop/FR-427/S3`.
  Verify: not run in the lane (operator no-check mode). `Lagrange.Loop.FileHold.mirror/4` runs in the watch tick before the start context, so `Spend.held/3` holds the change; a change with a `verification/FR-1271` finding is held the same way with one `metadata:C` item. S4 covers the orchestrator refusal; the person's pass-over print runs a real loop and is left to the runner test of 2.2.
- [x] 2.2 After 2.1, write `coding-loop/FR-427/S2` first in the same file with a fake agent CLI whose turn blocks on a file the test removes; red on the base, where the next turn starts. Then add the runner's turn check by design D2. Verify the test file and `stopped_short_test.exs`. Oracle: a check placed after the turn starts fails S2's turn count. {tokens: 35000}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- `run_task/2` reads only `Spend.check/4`; S2 ends the loop `waiting`, not `stopped`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/file_hold_test.exs` -- `coding-loop/FR-427/S2`.
  Verify: the post-edit hook ran `file_hold_test.exs` (S2 green); `stopped_short_test.exs` not run (operator no-check mode). The fake turn commits the hold and ticks the watch inside its turn (`run:` of the scripted agent) instead of blocking on a file. The check runs before each task and each turn (`run_task/2`, `attempt/4`); a person's `run` passes over the holds it named (`passed_holds`). `run` now takes `--by`, so S4's refusal reaches the hold. The loop's exit code for `stopped` is 14. `Watch.tick/2` scopes `Loop-Run: watch` to the tick (`Git.with_run/2`), so a runner that ticks the watch keeps its own run.

## 3. The commands

- [x] 3.1 After 2.1, write `coding-loop/FR-429/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/file_hold_command_test.exs` with the fixture repository and hooks `priority_test.exs` uses; red on the base, where `hold` is an unknown command. Then add `Lagrange.Loop.FileHold` and `hold`/`unhold` to `mix lagrange.loop` and its usage text by design D3. Verify the new test and `priority_test.exs`. Oracle: an `unhold --by orchestrator` that reads `hold_by` from the working tree instead of the base fails S2 after a local edit. {tokens: 30000}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/file_hold.ex` -- `unhold/3` reads `hold_by` from the working tree; S2's local `hold_by: orchestrator` lets the orchestrator lift the person's hold.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/file_hold_command_test.exs` -- `coding-loop/FR-429/S2`.
  Verify: not run in the lane (operator no-check mode). `FileHold.hold/4` and `unhold/3` commit on the checkout as `Priority.set/4` does, without the `Steer` revision record `priority` adds; `hold` and `unhold` are in `Lagrange.Loop.Commands` and the usage text.

## 4. Task markers

- [x] 4.1 After 1.1, write `coding-loop/FR-430/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/task_marker_test.exs`; red on the base, which runs every task. Then parse the markers in `Gatehouse.OpenSpec.Tasks` and honor them in `Lagrange.Loop.Tasks.pick/2` by design D6. Verify the new test and `skip_test.exs`. Oracle: a picker that reads only the run tree fails S3. {tokens: 30000}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/tasks.ex` -- `pick/3` reads the markers of the run tree only; S3 runs 1.2.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/task_marker_test.exs` -- `coding-loop/FR-430/S3`.
  Verify: not run in the lane (operator no-check mode). The parser already keeps the hold and skip markers in `markers`; `Tasks.pick/3` takes `base:` and the runner passes the ref the watch started it at (`start_at`, else its base). A skipped task holds the change `waiting` through the existing `skip/2`.

## 5. Reference and gates

- [x] 5.1 Name `hold`, `unhold` and the task markers in the orchestrator skill's loop reference, with `pause --change` as the instant path. Verify `mix gatehouse.openspec.check` exits 0. {no-behavior: documentation of the command} {tokens: 10000}
  Verify: not run in the lane (operator no-check mode); the rows are in `references/tools.md` of the orchestrator skill, beside `pause --change`.
- [x] 5.2 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate hold-a-change-from-its-spec-file --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
