## Why

Axonn's journey test "capture keeps scripts" failed with `the browser
stopped: exit 137: ` and nothing after the colon, on Axonn `main`
2e15f0fe8 and on the main before it. The run ended at 258 s against a
600 s limit, so it was not the wall clock. The Docker VM's kernel log
holds no OOM kill in the failure window. A single focused run of the
same test passed in 309.4 s (MEASURED 2026-11-06, low load). The
failures came while a Lagrange prepush ran beside it.

The message cannot say who sent the SIGKILL. `LagrangeBrowser.BrowserSandbox.exec/3`
returns `{command, status, stderr}`, and stderr was empty. Before that,
`ex_sandbox` asks the container's cgroup for `oom_kill` with a `docker
exec`; when the container has stopped, that read fails and the kill
arrives as a plain exit 137. A stopped container, an OOM kill of the
container's init and a host-side `kill -9` of the `docker` client all
look the same.

The next failure should name its cause. Three facts settle most of it:
whether the container still exists and in what state, Docker's own
`State.OOMKilled`, and how loaded the host was.

## What Changes

- On exit status 137, `BrowserSandbox.exec` reads the container's
  state and `State.OOMKilled` with `docker inspect`, and the host's load
  average, and appends one line with them to the error's stderr text.
- The error keeps its shape, `{command, status, text}`, so every caller
  prints the line without a change. Axonn's "the browser stopped" message
  carries it once Axonn's pin does.
- `exec/4` takes `:run`, the `System.cmd/3` stand-in the report uses,
  as `open/2` already does for the image check.

## Non-Goals

- Fixing the kill. This change only names it. The fix follows from what
  the next report says.
- `ex_sandbox`'s `oom_killed?` falling back to `State.OOMKilled` when
  its `docker exec` fails. That is the library's repository, not this
  one; this change records the fact the library drops.
- Retrying a killed run.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `sandbox/FR-306`.

## Impact

- `lagrange_browser`: `LagrangeBrowser.BrowserSandbox.exec/4` and one
  private report function.

## Consumers

- Axonn: no edit. Its capture comparison, template recorder and render
  failures name the cause after `mix lagrange.upgrade`. Cost: one `docker
  inspect` and one load read per exit 137, none on other statuses.
- Reelsberry, RESHER: the same through their pins, if they run the
  browser sandbox.
