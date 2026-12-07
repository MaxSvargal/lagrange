## Why

`mix lagrange.loop answer RUN TEXT` (`answer/4` in `Mix.Tasks.Lagrange.Loop`) calls `Lagrange.Loop.Decide.decide/4` with a `:runner` option, and the decision's effect is `Lagrange.Loop.Runner.answer/4`. That effect restores the run's worktree, resumes the coder's session and drives the run, inline in the caller's process, until the run converges, parks again or fails.

MEASURED 2026-11-15 on the loop host:

- One answer holds the caller's shell for about 10 minutes.
- The beams of an inline answer run in the caller's ssh session scope. They are outside `lagrange-runs.slice` (`Lagrange.Loop.Limits.slice/0`, which the watch gives every loop unit it starts) and outside the loop's turns limit (`Lagrange.Loop.TurnSlots`), so neither the memory ceiling nor the limit of loops at once sees them.
- Answering 28 parked runs one after another pushed the gate host's load to about 100 on 16 cores while two prepushes ran. One of those prepushes failed a 60 s database timeout.

The person who answers 28 asks did nothing wrong, and the prepush that failed was not theirs. The platform let an answer take more of the machine than the machine's own limits allow, and a person's answer should never cost another person's proof.

The inline answer path is `answer/4` at `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:966`.

## What Changes

- **`answer` records and returns (`coding-loop/FR-461`).** The decision, its text, person and time are written as today, under the item's lock. The run stays `waiting` with the decision on its ask. The command prints `run ID: answer recorded; the watch resumes it` and exits 0 at once. The chat's answer tool and `decide ID ANSWER` on a run's ask do the same, since they share `Decide.decide/4`.
- **The watch resumes the run (`coding-loop/FR-462`).** A tick finds each waiting run whose ask carries a decision and delivers it in a transient user unit in `Lagrange.Loop.Limits.slice/0`, as it starts a loop's unit (`coding-loop/FR-262`). A delivery counts as a live loop against the limit of loops and takes a turn slot, so deliveries start in order of decision time as room allows. A delivery that fails the way `coding-loop/FR-250` names leaves the run waiting with the answer kept; the watch delivers it again up to the orphan limit and then clears the decision and reopens the ask as an item that names the fault.
- **Several runs, one text (`coding-loop/FR-463`).** `mix lagrange.loop answer --runs ID,ID,... TEXT` records the decision of each run and returns; a run that cannot be answered (not waiting, decided by another) is named and does not stop the others. `answer --cause ID TEXT` of `notice-a-loop-host-idle-behind-asks` records through the same path.
- **A hung delivery ends (`coding-loop/FR-1976`).** A delivery whose command has not begun within `loop: [delivery_begin_minutes:]` (default 15) of its start, or that runs past `loop: [delivery_wall_minutes:]` (default 180, also the unit's `RuntimeMaxSec`), is ended by the watch: its unit is stopped, the failure is recorded, its answer is due again, its slot is free in the same tick, and the orchestrator is alerted.

## Evidence

- 2026-12-01, loop host dev1 (observed by the orchestrator): 8 transient units `lagrange-answer-<run8>` (6 RESHER, 2 Lagrange) were active since 2026-11-29 between 05:23 and 17:47 MSK, more than 2 days, each with a live sleeping main process. Their journals end with Mix's "Waiting for lock on the build directory (held by process N)" for `/home/dev1/loops/<repo>/_build/dev`, or after "==> muontrap"; no process N existed any more.
- The host profile's answer slots were all taken (`Watch.answers_waiting/3`, `coding-loop/FR-733`), so 77 recorded answers waited, and the RESHER watch tick printed `started [], planning [], waiting 100` for days.
- The orchestrator stopped the 8 units by hand; within a minute 4 new deliveries started and runs began on the free account. Nothing in the platform would have ended them.
- Journal of `lagrange-answer-9db0bae7` (read 2026-12-01): its `mix lagrange.loop deliver` waited at 05:23:54 on the build lock of `/home/dev1/loops/lagrange/_build/dev` held by process 1153515, a `deliver` of unit `lagrange-answer-f893bc41` then compiling `muontrap`; that unit ended at 05:24:10. The waiter printed Mix's line once and never another line until it was stopped on 2026-12-01 17:35, after 1 h 18 min of CPU, about what the 1-second holder poll of `Lagrange.Loop.BuildLock.report/3` costs over two days, so it never left `configure/0`. Its restart then failed on a `mix.lock` mismatch of `rustler_precompiled`, `mdex_native` and `mdex`: the checkout's deps lagged its lock, so every delivery compiled deps under the lock.

## Non-Goals

- The `--cause` form itself (`notice-a-loop-host-idle-behind-asks`, `coding-loop/FR-433`). This change gives it a recording-only effect when both land.
- Changing what an answer does to a run: the worktree restore, the base merge and the rewrite handling of `Runner.answer/4` stay as they are; only who runs them and when changes.
- A flag that keeps the inline form. The measured harm is the inline form; a test calls `Runner.answer/4` directly.
- Raising the limit of loops or the memory of the slice.

## Metric

- Load average on a gate host while N parked runs are answered: about 100 on 16 cores for N = 28 inline (MEASURED 2026-11-15); target at most the limit of loops over the cores, falsified by one answer batch that takes the host past it (`coding-loop/FR-462/S1`).
- Beams of loop work outside `lagrange-runs.slice` (from `systemd-cgls`): at least 1 per inline answer; target 0.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-461` to `coding-loop/FR-463` and `coding-loop/FR-1976`.

## Impact

- `packages/lagrange_loop`: `Mix.Tasks.Lagrange.Loop` (`answer/4`, `decide/4`, usage text), `Lagrange.Loop.Decide` (a recording-only default effect for a run), `Lagrange.Loop.Watch` (the delivery pass of a tick and its unit), `Lagrange.Loop.Runner.answer/4` (reads the recorded text), the MCP answer tool.
- Skills: `lagrange-orchestrator` states that `answer` returns at once and that `log RUN` shows the outcome.
- Callers that read `answer`'s exit code as the run's outcome (`Runner.exit_code/1`) now read `status` or `log RUN`.

