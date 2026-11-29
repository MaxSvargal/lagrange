## Context

A gate's test step runs each lane as `Gatehouse.Tests.Watch.cmd/3`, a port
around `/bin/sh -c 'exec "$@" > log'` that execs the lane's `mix test`
VM. Watch samples the lane's process tree every second, by parent pid from
`ps -A`, for the RSS cap (`testing/FR-904`) and the CPU record
(`testing/FR-1242`). When the VM exits, Watch returns its status. Anything
the VM started that still runs is no longer anyone's.

## Evidence

MEASURED 2026-11-24 06:50 +03 on 130.17.17.61 as dev2, read only (`ps`,
`/proc/PID/status`, `/proc/PID/cgroup`, `/proc/PID/cwd`):

| What | 328620 | 3514241 |
|---|---|---|
| Command | `/home/dev1/loops/_loop/worktrees/lagrange/2f2a041c/_build/dash-sh/sh -c while :; do echo tick; sleep 0.2; done` | `/usr/bin/sh -c while :; do echo tick; sleep 0.2; done` |
| Uid | 1000 (dev1) | 1001 |
| Parent | 1 | 1701798, dev1's `systemd --user` |
| Session, group | 328620, 328620 | 3514241, 3514241 |
| Started | Sat Nov 21 05:42:32 2026, 3 d 1 h | Fri Nov 20 09:29:19 2026, 3 d 21 h |
| Cgroup | `user-1000.slice/session-56665.scope` | `user@1000.service/lagrange.slice/lagrange-runs.slice/lagrange-loop-f7b87c9b.service` |
| Working directory | not readable as dev2 | `/home/dev1/loops/_loop/slots/lagrange-8671cc63/3/packages/gatehouse/tmp/Gatehouse.HeavyHoldBoundTest/test-testing-FR-1416-S3-a-talking-holder-under-the-bound-holds-on-5db4bcda/run-3496468 (deleted)` |
| fd 1, 2 | not readable as dev2 | a pipe |

- Both commands are the `holder/3` command of
  `packages/gatehouse/test/gatehouse/heavy_hold_bound_test.exs:210` with no
  `echo $$ > ...pid;` in front. That prefix came with `6c56182f12`
  (2026-11-21 20:33 +07, 16:33 +03), after both started. That commit's
  message records 52 such processes on dev1 and the check host, up to 2
  days old.
- Each process is its own session and group leader: the port that ran it
  set up a new session, so killing the holder VM's pid
  (`packages/gatehouse/test/gatehouse/heavy_hold_bound_test.exs:64`) did
  not reach it.
- 3514241 still lives in a loop unit's cgroup whose loop is long over: the
  user manager, the unit's subreaper, became its parent.
- Neither process was signalled for this change.

## Decisions

### D1. A marker and the samples, not the parent chain

A leftover has been reparented by the time the lane ends, so the parent
chain cannot find it. Two signs can:

- The lane's env gets `GATEHOUSE_LANE_RUN=<lane name>-<unique integer>`.
  Every process the VM starts inherits it unless the process clears its
  environment. On Linux it is read from `/proc/PID/environ`; on macOS from
  `ps -E -o pid=,command=`.
- Every pid Watch sees in the tree at a sample is kept with its start time
  (`ps -o lstart=`, or `/proc/PID/stat` field 22). After the exit, a pid
  that still runs with the same start time is the same process.

Their union is the lane's leftovers. Pid reuse cannot add a process: a
reused pid has a new start time and no marker of this run.

### D2. The group first, then the pid

Each leftover's process group is ended through `Gatehouse.Signal.group/2`
(TERM, then KILL after 2 s), which refuses the caller's own group and
groups below 2. Then any leftover that is not its group's leader is sent
KILL by pid. Doing the group first ends what a leftover started itself,
such as the `sleep` under the `echo tick` loop.

### D3. The leftover fails the lane, by name

`Watch.cmd/3` returns its leftovers beside the status. `Lanes` adds one
line per leftover to the unclean report that `left_behind/3` builds:
`LANE: left pid P running: COMMAND (in CWD)`. A leftover makes the step red
as a stray file does (`testing/FR-905`). The working directory names the
test's tmp directory, so the test that leaked can be found without a
rerun.

Rejected: a cgroup per lane (needs `systemd-run --user --scope` on every
host and none on macOS); a subreaper VM (`PR_SET_CHILD_SUBREAPER` is not
reachable from the BEAM); fixing tests one by one (that was `6c56182f12`,
and the next test leaks again).

## Risks

- A test that starts a daemon meant to outlive the lane now fails. Accepted:
  nothing a gate step starts may outlive it (`bound-every-gate-wait`, Risks).
- Reading every process's environment costs one read per process of the
  account at each lane's end, about 900 processes on 130.17.17.61. The read
  is done once per lane, not per sample.
