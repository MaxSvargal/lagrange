## 1. One stop path and the guard (`testing/FR-1355`)

- [x] 1.1 Write `testing/FR-1355/S1` to `S3` first in `packages/gatehouse/test/gatehouse/heavy_signal_test.exs` over the fixture of `test/support/heavy_queue_fixture.exs`, the sender a `/bin/sh` port kept alive by the test in its own directory; S1 and S3 are red on the base, where the run ends 143 or 0 with no sender. Then add `packages/gatehouse/priv/heavy_guard.pl`, start the command under it from `Gatehouse.HeavyRun.Queue.Runner.execute/2`, read its `ID.signal` record into the ticket and the ending, treat the BEAM notice as TERM, and route the timeout through the one stop of design D2 to D4. Verify S1 to S3, `heavy_wait_test.exs` (the timeout) and `heavy_queue_test.exs`. Oracle: a guard that takes the command's exit status instead of 128 plus the signal makes S2 exit 0. {tokens: 60000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/heavy_signal_test.exs test/gatehouse/heavy_wait_test.exs test/gatehouse/heavy_queue_test.exs` (13 passed; S1 and S3 failed on the base, the ending `exit 143` with no sender and `exit 0`)
  Fault-injection: packages/gatehouse/priv/heavy_guard.pl -- the guard exited with its command's status instead of 128 plus the first signal's number
  Caught-by: packages/gatehouse/test/gatehouse/heavy_signal_test.exs:46 -- "a command that exits 0 on TERM sent to its guard alone ends 143" (wait exited 0)

## 2. Cancel a running run (`testing/FR-1354`)

- [x] 2.1 After 1.1, write `testing/FR-1354/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_cancel_test.exs`; S1 is red on the base, where `cancel` refuses a running run. Then write the cancel request into a running ticket in `Gatehouse.HeavyRun.Queue.cancel/2`, have the runner check its ticket each second and stop the run through the stop of 1.1, and wait in `cancel` for the final state (design D1). Rewrite the existing test that asserts a running ticket is refused (trailer `Test-Rewrite:`), keeping the ended and lost cases. Verify S1, S2, `deployment/FR-393/S6` in the same file, and `heavy_reboot_test.exs`. Oracle: a stop that signals the guard alone, without its group, leaves S1's child alive. {tokens: 45000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/heavy_cancel_test.exs test/gatehouse/heavy_reboot_test.exs test/gatehouse/heavy_signal_test.exs test/gatehouse/heavy_wait_test.exs test/gatehouse/heavy_queue_test.exs test/gatehouse/heavy_order_test.exs` (22 passed; S1 failed on the base, `cancel` exited 2 with "is running, only a queued run can be cancelled")
  Fault-injection: packages/gatehouse/priv/heavy_guard.pl -- the guard passed TERM and its KILL to the command's pid alone, not its process group
  Caught-by: packages/gatehouse/test/gatehouse/heavy_cancel_test.exs:48 -- "a running run cancelled by its id ends 130 naming the cancel, its child gone, B next" (the child kept the run's output open, so `cancel` exited 2, the run still running 50 s on)

## 3. End a hung run (`testing/FR-1356`)

- [x] 3.1 After 1.1, write `testing/FR-1356/S1` to `S3` first in `packages/gatehouse/test/gatehouse/heavy_hang_test.exs` with `hang_minutes` written into the fixture's `.gatehouse.exs` before each enqueue; S1 is red on the base, where A runs on. Then read `hang_minutes` at enqueue into the ticket's `hang_ms`, sample the guard's process tree in the runner, stop a quiet run through the stop of 1.1 with exit 124, `hung` and a `heavy_end` event (design D5). Verify S1 to S3 and `heavy_wait_test.exs`. Oracle: a watch that reads output alone and ignores CPU stops S2's busy run A. {tokens: 50000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/heavy_hang_test.exs test/gatehouse/heavy_wait_test.exs test/gatehouse/heavy_run_disk_test.exs` (16 passed; on the base no ticket holds `hang_ms` and nothing stops a quiet run, so S1's `wait A` does not return)
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/queue/watch.ex -- a span counted as active on output alone, ignoring the tree's CPU time and pid set
  Caught-by: packages/gatehouse/test/gatehouse/heavy_hang_test.exs:50 -- "a busy run and a talking run are left alone while an idle one ends hung" (busy run A ended)

## 4. A replay leaves no fault (`testing/FR-1357`)

- [x] 4.1 Write `testing/FR-1357/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/reach_replay_test.exs`, S2 running the replay in an `elixir` process with the `:mix_test` stand-in blocking under the fault; both are red on the base. Then add the clean-tree refusal to `Gatehouse.Tests.ReachReplay.run/4` and the fault guard of design D6 and D7. Verify S1, S2 and the file's `testing/FR-1298` scenarios. Oracle: a guard that is an Erlang process of the replay instead of an OS process dies with it under `SIGKILL`, and S2 finds the fault. {tokens: 40000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/reach_replay_test.exs` (8 passed; on the base S1 raised nothing and ran the tests, and S2's `lib/fx/a.ex` kept the fault after the `SIGKILL`)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach_replay.ex -- the fault guard was an Erlang process of the replay that wrote the original back on its monitor's `DOWN`, not a `/bin/sh` port
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_replay_test.exs:389 -- "a replay killed with SIGKILL under its fault leaves the committed tree" (the file kept the fault)

## 5. Guidance

- [x] 5.1 {no-behavior: agent guidance text} After 2.1, say in `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`, the `cancel` row of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/tools.md`, `docs/agents/testing-runs.md` and the moduledoc of `Mix.Tasks.Gatehouse.Heavy` that a session stops its own heavy run with `mix gatehouse.heavy cancel ID` and never with `pkill` or `killall` by name (design D8). Verify the skill tests in `packages/gatehouse_openspec/test/claude_plugin/` and the plugin's skill budget step of `mix precommit`. {tokens: 15000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/claude_plugin/` (26 passed); the skill budget step runs in the `mix precommit` of 6.1. The same line went into `packages/gatehouse/usage-rules.md`.

## 6. Gates

- [x] 6.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate stop-only-your-own-heavy-run-and-end-a-hung-one --strict`. Verify each exits 0. {tokens: 15000}
  Verify: `mix precommit` (green, tree 9a18292b9864; the first run was red at `package_surface`, where the hang watch's `every:` key ended the `lagrange_engine` row `option every`, so the key is now `span_ms:`), `mix gatehouse.openspec.ids` (0 collisions), `mix gatehouse.openspec.check` (clean) and `openspec validate stop-only-your-own-heavy-run-and-end-a-hung-one --strict` (valid), each exit 0. In the same commit `cancel/2` and `ReachReplay.run/4` came back under the complexity step's 40 lines.
