## Why

`testing/FR-1003/S4` in `packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs` ends the `SessionStart` hook while its background preparation still runs, by design. When the test's bounded read of the stamp pipe gives up (load) or the test dies before that read, the preparation subshell blocks forever opening `_build/gatehouse_prepared`, a FIFO with no reader. It is reparented to pid 1 and outlives the suite. On 2026-11-06 the landing lane found 16 such idle `bash .../session-start.sh` processes across 8 worktrees under `lagrange-wt/`, the oldest 15 hours old, and killed them by hand. The landing's own `mix prepush` left one more: S4 failed once under a load average near 37 (`receive_line/1` returned `{"", 1}` after its 30 second read) and passed on the rerun.

## What Changes

- Landed with this draft (the landing lane, 2026-11-06): the test's `mix` stub appends its process group id to `<tmp_dir>/pgids`. The hook runs under a port, which gives it its own process group, and its `( ... ) &` subshell stays in that group, so the group names everything the hook left running.
- Landed with this draft: S4 registers an `on_exit` that sends `TERM` to each recorded group, skipping the BEAM's own group, so the suite ends what it spawns whatever the test's outcome.
- An open task finds why the held step took more than 30 seconds to reach the stamp under load, so S4 stops failing on a loaded host.

## Non-Goals

- Changing `session-start.sh`. A real session's preparation should outlive the hook; only the test's FIFO stamp makes it block.
- Replacing the FIFO stamp with polling. The pipe keeps the test free of sleeps.
- Raising the 30 second bound of `receive_line/1`.
- A general orphan reaper for the suite.

## Impact

- `packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs` only.
- Lane worktrees stop collecting idle `bash` processes after loaded `mix prepush` runs.
