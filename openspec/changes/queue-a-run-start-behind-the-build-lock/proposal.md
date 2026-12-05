## Why

Every `mix lagrange.loop` command runs inside `Lagrange.Loop.BuildLock.report/3` (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`, the call before `configure/0`), so a `run` or `resume` started while another command compiles the checkout blocks its caller and prints `waiting for the build lock of KEY, held by process PID: CMD` until the holder ends. The orchestrator and the loop host work around this by hand: on 217, `/home/loop/loops/` holds four hand scripts (`start-when-free.sh`, `start-when-light.sh`, `start-run.sh`, `start-orphans.sh`), and `start-when-free.sh` polls `/proc/loadavg` under 20 and fewer than six `mix lagrange.loop run` processes every 120 s, then sleeps 300 s between starts. An orchestrator that starts a run in the foreground loses its turn to the wait; one that starts it in the background has no record of what is queued.

`coding-loop/FR-509` (`end-and-repair-parked-runs`) lets read commands run without the lock; it does not cover `run` or `resume`, which must build.

The owner approved this draft in chat on 2026-12-05: "Accept everything. Launch it."

## What Changes

- **`coding-loop/FR-2035`: `run` and `resume` queue their start behind a held build lock and return.** When the checkout's build lock is held by another live process, `mix lagrange.loop run CHANGE` and `resume TARGET` append one entry (command, arguments, time) to the checkout's start queue under the git directory, print `queued: position N, build lock held by PID CMD`, make sure one detached drainer runs for the checkout, and exit 0. The drainer takes the lock and starts the entries in queue order, one at a time, each as its command would have started it, recording a `start_dequeued` event with the wait; it exits when the queue is empty. A second entry for a change already queued or running is refused with a line naming the existing one. `--wait` keeps the blocking behaviour. `status` and `status --json` list the queued starts with position, age and the lock holder.

## Non-Goals

- Read commands and the lock (`coding-loop/FR-509`).
- Load admission: the drainer starts entries as the command would, so the watch's and the heavy room's admission apply unchanged (`admit-coders-and-agents-by-measured-load`).
- Removing the hand scripts on 217; they are retired by the operator once the queue is live.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2035` (added).

## Metric

- Run or resume starts that blocked their caller on the build lock, per day, read from the `waiting for the build lock` lines of the run logs. Baseline: four hand start scripts on 217 on 2026-12-05, written to avoid this wait. Target: 0 blocked callers. Falsified by a `run` without `--wait` that prints the waiting line.

## Impact

- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: the queue check before `BuildLock.report/3` for `run` and `resume`.
- `packages/lagrange_loop/lib/lagrange/loop/build_lock.ex` (holder read, unchanged) and a new start queue module beside it.
- `packages/lagrange_loop/lib/lagrange/loop/status.ex`: the queued starts.
- New test `packages/lagrange_loop/test/lagrange/loop/start_queue_test.exs`.

## Consumers

- The orchestrator skill and the hand scripts of `/home/loop/loops/` on 217.
