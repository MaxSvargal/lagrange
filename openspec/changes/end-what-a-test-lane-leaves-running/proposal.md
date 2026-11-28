## Why

MEASURED 2026-11-24 on 130.17.17.61 with `ps` and `/proc` (design.md,
Evidence): two `sh -c while :; do echo tick; sleep 0.2; done` processes
still run. One is pid 328620 (dev1, parent 1, started Sat Nov 21 05:42:32,
alive 3 days), run through
`/home/dev1/loops/_loop/worktrees/lagrange/2f2a041c/_build/dash-sh/sh`.
The other is pid 3514241 (uid 1001, alive 3 d 21 h, parent dev1's
`systemd --user`). The second one's working directory is a deleted tmp
directory of `Gatehouse.HeavyHoldBoundTest`, test
`testing/FR-1416/S3 a talking holder under the bound holds on`.

The test that starts them is
`packages/gatehouse/test/gatehouse/heavy_hold_bound_test.exs:210` (and
`packages/gatehouse/test/gatehouse/heavy_hold_bound_test.exs:144`). Its
holder is a separate `elixir` VM opened as a port
(`packages/gatehouse/test/gatehouse/heavy_hold_bound_test.exs:53`), which
runs the loop through `System.cmd("sh", ...)`
(`packages/gatehouse/test/gatehouse/heavy_hold_bound_test.exs:36`). A port's
program starts in a session of its own, so the test's `on_exit` kill of the
holder's pid (`packages/gatehouse/test/gatehouse/heavy_hold_bound_test.exs:64`)
leaves the `sh` running, reparented. Commit `6c56182f12` (2026-11-21
16:33 +03) made this one test write the `sh`'s pid and kill its process
group on exit. Both processes above started before that commit. The fix
holds only for this test, and only while the test VM lives to run its
`on_exit`: a lane killed at its RSS cap or by a stopped gate runs no
`on_exit`.

Nothing in the gate sees a leftover. `Gatehouse.Tests.Watch.cmd/3`
(`packages/gatehouse/lib/gatehouse/tests/watch.ex:33`) waits for the lane
VM's exit status only (`packages/gatehouse/lib/gatehouse/tests/watch.ex:78`),
and its tree is walked by parent pid
(`packages/gatehouse/lib/gatehouse/tests/watch.ex:116`), so a reparented
process drops out of it. The lanes' unclean report
(`packages/gatehouse/lib/gatehouse/tests/lanes.ex:863`,
`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1443`) checks files and
links, not processes. So the next test that opens a port the same way
leaks again, silently, on every host that runs the suite.

Searched first (`outlive`, `process group`, `left running`, `leftover`,
`echo tick` over `openspec/changes` and `openspec/specs` on main and every
`origin/draft/*` and `origin/land/*`):

- `bound-every-gate-wait` (approved, `testing/FR-1397`) runs each child a
  gate starts in a process group of its own and ends the group. A test's
  port child that calls `setsid` leaves that group, so it is not covered.
- `end-what-the-session-start-test-leaves-running` and `6c56182f12` fixed
  single tests. `reap-a-cancelled-runs-process-group` reaps a cancelled
  run's group in the runtime, not in the gate.
- `read-the-process-table-once-a-second-per-gate` (approved) moves Watch's
  sampling onto one shared table. This change reads whichever table Watch
  samples, so it lands before or after that one.

## What Changes

- **A test lane ends every process it started** (`testing/FR-1522`). Each
  lane's VM runs with `GATEHOUSE_LANE_RUN=<id>`. After the VM exits,
  `Watch.cmd/3` ends every process of the account that carries that marker,
  or that it saw in the lane's tree at a sample (pid plus start time), by
  its process group through `Gatehouse.Signal.group/2` (TERM, 2 s, KILL),
  then by pid.
- **A lane that leaves a process running fails** (`testing/FR-1523`). The
  processes that step found are reported with the lanes' unclean report,
  each with its pid, its command and its working directory, and fail the
  test step even when every test passed.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-isolation`: `testing/FR-1522` and `testing/FR-1523` (added), beside
  `testing/FR-905` (a test run leaves the checkout as it found it).

## Non-Goals

- Killing the two processes named above: they are named in the evidence
  for a person to end. The first lane run after this change cannot see
  them, since they carry no marker of its run.
- Processes a gate step other than the test lanes starts: `testing/FR-1397`.

## Metric

- `sh -c while :; do echo tick ...` or other processes under a test tmp
  directory older than one hour on 130.17.17.61 and 178.172.172.255: 2 on
  2026-11-24 (52 before `6c56182f12`); target 0. Falsified by `ps` showing a
  process whose working directory is under a package's `tmp/` test
  directory and whose start is more than one hour old.

## Impact

- gatehouse: `lib/gatehouse/tests/watch.ex` (`cmd/3`, the end sweep),
  `lib/gatehouse/tests/lanes.ex` (the marker in the lane env, the unclean
  report); a new test
  `packages/gatehouse/test/gatehouse/tests/watch_leftover_test.exs`.
- docs: the test lanes part of `docs/agents/testing.md`;
  `packages/gatehouse/CHANGELOG.md`.

## Consumers

- Every repository whose gate runs gatehouse's test lanes: Lagrange and
  RESHER on 130.17.17.61 and check-178.
  Cost: one process table read and up to one `/proc/PID/environ` read per
  process of the account when a lane ends.
  Escape hatch: none needed; a lane that ends what it starts sees no change.
