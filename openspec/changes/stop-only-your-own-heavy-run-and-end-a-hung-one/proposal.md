## Why

Three runs on a shared seat were lost to another session's mistake or to a hang, and the queue could not say why (design.md, Evidence):

- On 2026-11-17 at 11:09 UTC a session ran `pkill -f "mix prepush"` on the Mac to stop its own prepush and killed a train prepush that had run for an hour. The queue logged only `SIGTERM`, and a BEAM that gets `SIGTERM` shuts down with exit 0, so a killed run can even read green. A session has no other way to stop its own running run: `mix gatehouse.heavy cancel` refuses a run that is not queued.
- On 2026-11-16 a heavy holder hung for 5 hours with no output and no CPU and blocked every heavy run behind it. Nothing ends a holder that does nothing.
- `mix gatehouse.reach.replay` killed mid-run left its injected fault in a source file. Its write-back is an `after` block, which a killed process never runs.

## What Changes

- **Cancel your own running run by its id** (`testing/FR-1354`). `mix gatehouse.heavy cancel ID [--note TEXT]` stops a running run too: its command and every process it started end, the run exits 130, and its log and `wait` name the cancel's pid, command line, directory and note. The next queued run takes the seat.
- **A signalled run ends red and names the sender** (`testing/FR-1355`). The runner starts the command under a guard that carries the command's words, so a kill by pattern reaches the guard too. The guard records the signal and its sender's pid, command line and directory, passes the signal to the command's processes, and the run ends with 128 plus the signal's number even when the command exits 0. A BEAM that printed its `SIGTERM received` notice and exited 0 ends the same way, its sender unknown.
- **The queue ends a hung run** (`testing/FR-1356`). A running run that printed nothing and used no CPU for `heavy_run: [hang_minutes: N]` minutes (30 by default, 0 turns it off) is stopped, ends `hung` with exit 124, and leaves a `heavy_end` event. The next queued run takes the seat.
- **A replay leaves no fault behind** (`testing/FR-1357`). `mix gatehouse.reach.replay` refuses to start on a tree with changes git reports, and a guard process writes each injected file back however the replay's process ends, `SIGKILL` included.
- **The agent guidance says to cancel by id.** The lane protocol skill, the orchestrator's tool table and `docs/agents/testing-runs.md` say: stop your own heavy run with `mix gatehouse.heavy cancel ID`, never with `pkill` or `killall` by name.

## Non-Goals

- A run that holds a seat in its own process through `Gatehouse.HeavyRun.hold/3`, not through the queue (a bare `mix prepush`). It has no runner beside it to watch it; the shared seats enqueue their prepush runs. Assumption: the 2026-11-16 holder was a queue run.
- A hook that refuses `pkill` or `killall` in an agent's Bash call. The guidance and the sender record come first; a refusal is a follow-up once the friction report shows a kill by name after this lands.
- A checkout or owner guard on `cancel`. The id `enqueue` printed is the owner's handle, the host's prepush script cancels from `$HOME`, and a person may stop a stuck run from another shell; the cancel's record names who did it.
- Other kills of the runner itself: a dead runner still ends its run `lost` (`testing/FR-1241`).
- Ordering, seat counts and the timeout of `testing/FR-1239` and `testing/FR-1240`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1354`, `testing/FR-1355`, `testing/FR-1356` and `testing/FR-1357` (added; they extend `testing/FR-1239` to `testing/FR-1241` of `queue-heavy-runs-and-wait-on-them-by-id` and `testing/FR-1298` of `select-tests-by-the-functions-they-reach`).

## Metric

- Heavy runs killed by another session's kill by name: 1 on 2026-11-17 (the train prepush); target 0 after the guidance lands. Each signalled run now names its sender in its log, so a count of `signalled by` lines in the queue logs per week falsifies it (`testing/FR-1355/S1`).
- Hours a heavy seat was held by a run with no output and no CPU: 5 on 2026-11-16; target at most `hang_minutes` (30 minutes) per hang, falsified by a `heavy_end` event with `end: hung` whose run held the seat longer than that past its last output (`testing/FR-1356/S1`).
- Source files left with an injected fault by a replay: 1 known; target 0, falsified by a tree that holds `gatehouse.reach.replay: injected fault` after a replay's process ended (`testing/FR-1357/S2`).

## Impact

- gatehouse: `Gatehouse.HeavyRun.Queue` (`cancel/2` of a running run, the hang and signal endings in `wait`), `Gatehouse.HeavyRun.Queue.Runner` (the guard, the stop path, the hang watch), `Mix.Tasks.Gatehouse.Heavy` (usage text), a new `priv/heavy_guard.pl`, `Gatehouse.Tests.ReachReplay` and `Mix.Tasks.Gatehouse.Reach.Replay` (the clean-tree refusal and the fault guard).
- gatehouse_openspec: the `lagrange-lane-protocol` skill and the orchestrator's `references/tools.md`.
- docs: `docs/agents/testing-runs.md`.
- No host role changes: the guard needs `perl`, present on macOS and Essential on Debian and Ubuntu; without it a run starts as today and only the BEAM notice check applies.
- `deployment/FR-393`: a `--supersede` of a running queue run, whose `cancel` the prepush script sends today and the queue refuses, now stops that run.
