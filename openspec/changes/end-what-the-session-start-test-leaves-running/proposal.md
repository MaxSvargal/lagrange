## Why

`testing/FR-1003/S4` in `packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs` ends the `SessionStart` hook while its background preparation still runs, by design. When the test's bounded read of the stamp pipe gives up or the test dies before that read, the preparation subshell blocks forever opening `_build/gatehouse_prepared`, a FIFO with no reader. It is reparented to pid 1 and outlives the suite. On 2026-11-06 the landing lane found 16 such idle `bash .../session-start.sh` processes across 8 worktrees under `lagrange-wt/`, the oldest 15 hours old, and killed them by hand.

The read gave up because of a lost wakeup. The test sent `go` to the hold FIFO by opening it, writing and closing. A pipe drops its data once its last open end closes, so when the `mix` stub had not yet opened the FIFO (a loaded host, load average 37 to 66 that day), `go` was lost, the stub waited out its 30 second `read -t 30`, and the test's own 30 second read of the stamp ended first. S4 failed this way in two `mix prepush` runs of the landing and passed on the gate's retry.

## What Changes

Both parts landed with this draft (the landing lane, 2026-11-06):

- The test holds the hold FIFO open for its whole run through a port (`hold_open!/1`) and sends `go` with `Port.command/2`, so a line sent before the stub opens the FIFO waits in it.
- The test's `mix` stub appends its process group id to `<tmp_dir>/pgids`. The hook runs under a port, which gives it its own process group, and its `( ... ) &` subshell stays in that group. S4 registers an `on_exit` that sends `TERM` to each recorded group, skipping the BEAM's own group, so the suite ends what it spawns whatever the test's outcome.

## Non-Goals

- Changing `session-start.sh`. A real session's preparation should outlive the hook; only the test's FIFO stamp makes it block.
- Replacing the FIFOs with polling. The pipes keep the test free of sleeps.
- Raising the 30 second bound of `receive_line/1` or of the stub's read.
- A general orphan reaper for the suite.

## Impact

- `packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs` only.
- S4 stops failing on a loaded host, and lane worktrees stop collecting idle `bash` processes after loaded `mix prepush` runs.
