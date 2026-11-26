## Why

A remote gate run has no cancel. Stopping its unit leaves the heavy run alive:
the command runs under the guard (`packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex:105`)
outside the unit's processes, so it keeps the seat. And `gatehouse.remote
attach` gives up on a dropped connection
(`packages/gatehouse/lib/mix/tasks/gatehouse.remote.ex:106`), so a caller that
waits for the attach to end takes a lost connection for a finished run.

## Evidence

- 2026-11-23, host 217: an Axonn prepush's attach lost its connection after
  an hour and exited 255. The script waiting on it started the next prepush,
  which queued behind the first; both ran a tree without the fixes.
- Stopping both run units with `systemctl --user stop` left the first run's
  guard and the second run's `mix prepush` (pid 2285058, re-parented) holding
  the seat for 13 more minutes, until their process trees were killed by hand.
  The hotfix prepush waited behind them.

## What Changes

- **`mix gatehouse.remote cancel ID` (`testing/FR-1502`).** It stops the run
  and every process of its heavy run, removes its ticket and frees its seat;
  `status` no longer lists it.
- **An attach survives a dropped connection.** `attach` reconnects with
  backoff for up to ten minutes and exits only with the run's own exit code,
  or a distinct code when the run is lost.

## Non-Goals

- No change to admission order or to a run that ends on its own.

## Capabilities

### New Capabilities

- `testing/FR-1502`: a remote run can be cancelled with its heavy run, and an
  attach outlives a dropped connection.

## Impact

`packages/gatehouse` (remote, heavy run queue and runner) and the loop host's
`lagrange-lane-gate`.

## Metric

Minutes a cancelled run keeps its seat: 13 on 2026-11-23; target 0.
