## Why

What a running loop is doing can be read today only after the fact. `Lagrange.Loop.Gate` writes the check's output to its log once the check has ended (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:195`, `write_log/4`), so during a 20-minute check nothing says which step or test lane it is in. `follow CHANGE` (`coding-loop/FR-1986`) prints the run's events and `coding-loop/FR-236` prints one line per phase, but a check is one event at its start and one at its end. On 217 on 2026-12-05, the 36 run logs `/home/loop/loops/logs/run-CHANGE.log` hold task lines such as `task 2.2 ticked, commit 4cc37586` and, in 18 of them, a final `LOOP-EXIT N` (seven with 75, three each with 1, 10 and 12, one each with 0 and 20); between those lines the orchestrator reads the host's process list and the gate temp files by hand to tell a slow check from a stalled one.

The owner approved this draft in chat on 2026-12-05: "Accept everything. Launch it."

## What Changes

- **`coding-loop/FR-2036`: a live run shows its phase, its task and the last line of its running check.** The check writes its output to its log as it runs, and the runner records the log path in a `check_started` event. `mix lagrange.loop status` shows, for each live run, its phase (`turn`, `check`, `land`, `wait`), its current task id, and while a check runs the newest non-empty line of that log with its age; `status --json` carries the same fields. `follow CHANGE --progress` prints one line whenever the phase or the task changes, and the newest check line at most every 10 seconds while it changes.

## Non-Goals

- The per-phase progress lines of `coding-loop/FR-236` and the event stream of `coding-loop/FR-1986`, which stay as they are.
- Judging a stalled run; `status` shows the age of the newest line and leaves the judgement to the reader or to the check-in command.
- Streaming a coder's turn output.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2036` (added).

## Metric

- Reads of a host's process list or gate temp files by hand per orchestrator check-in, counted from the session transcript. Baseline: at least one per check-in with a check running on 2026-12-05. Target: 0. Falsified by a running check whose `status` line is older than its log's newest line by more than 10 seconds.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/gate.ex`: the log written as the check runs, its path known at start.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: the `check_started` event.
- `packages/lagrange_loop/lib/lagrange/loop/status.ex` and `packages/lagrange_loop/lib/lagrange/loop/follow.ex`: the fields and `--progress`.
- New test `packages/lagrange_loop/test/lagrange/loop/status_progress_test.exs`.

## Consumers

- The orchestrator skill and `check-in-the-orchestrator-in-one-command`.
