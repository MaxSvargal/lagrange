## Why

MEASURED 2026-11-23 on the check host 178.172.172.255: two processes
`bash /usr/local/bin/lagrange-lane-gate resher precommit` (pids 1316673 and
1794228) had run for 23 h, each with one child `sleep 5`, parent pid 1,
standard input `/dev/null` and standard output a pipe to an SSH session.
Their dev1 clients, an orchestrator answer unit and a `mix
gatehouse.remote precommit --seat check-178` of a RESHER slot, waited on
that SSH session until the orchestrator stopped them at about 09:05 MSK.
The processes still ran after that (design.md, Evidence).

They are copiers, not entries. An entry names its incoming bundle by its
own pid (`incoming=...-incoming-$$.bundle`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:567`),
and the two bundles left on 178 are `lane-gate-resher-incoming-1316486.bundle`
and `-1794067.bundle`: the entries were 1316486 and 1794067, both gone.
The entry's `cleanup` removes that bundle and stops the copier on every
exit it traps (`lagrange-lane-gate:460-495`, `stop_copier` at line 481), so
both entries ended without their trap, by a signal that cannot be trapped.
The client watchdog `watch_client` (`lagrange-lane-gate:392-412`) cannot be
the survivor: it exits at the wall time or the orphan time. The copier
`copy_log` (`lagrange-lane-gate:250-268`) can: it ends only on USR1 from its
entry or on a failed write, and it writes only when its log grows. The log
it follows (`$lock/run.log` or a joined seat's) had been moved or removed
when the run ended, so it never wrote again, never failed a write, and
kept the session's output pipe open. sshd closes a channel only after its
output pipe reaches end of file, so the client on dev1 waited with it.

The wall time of `deployment/FR-448` does not reach this: its watchdog
signals the entry, which was already gone.

## What Changes

- **A copier ends with its entry** (`deployment/FR-562`). Every poll the
  copier checks that its entry still lives and is still its parent; when
  either fails it exits at once without writing, closing its copy of the
  client's output. A copier whose log is gone after its entry wrote the
  run's exit drains nothing and exits. No copier outlives its entry by more
  than one `LANE_GATE_POLL_S`.
- **A new entry sweeps the leftovers of a killed one** (`deployment/FR-563`).
  Before it claims, an entry of a repository ends each process of its own
  account whose command is `lagrange-lane-gate REPO ...`, whose parent is
  pid 1 or the user manager and whose entry, the pid in an
  `incoming-PID.bundle` of that repository, no longer lives; it removes
  those bundles and prints one line per process it ended.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-562` and `deployment/FR-563` (added).
  Both complete the hangup handling of `deployment/FR-446` and the joined
  run of `deployment/FR-447` (`end-a-lane-gate-run-when-its-client-hangs-up`).

## Non-Goals

- The client side on dev1: approved `bound-every-gate-wait`
  (`testing/FR-1398`, branch `land/drafts-1123`) ends the remote seat's
  stream (`Gatehouse.HeavyRun.Remote.lane_gate/4`, `stream/4`, `listen/5`)
  after the quiet bound, so a client stops waiting on a channel that
  prints nothing. This change ends the process that held the channel.
- Who killed the two entries: no OOM record on 178 for those hours. Any
  untrappable end leaves the same leftovers, so the copier guards itself.
- A wall time for an attached entry: an attached entry ends when its run
  ends (`deployment/FR-447`), and the run has the wall time of
  `deployment/FR-448`.

## Metric

- Lane-gate processes on a check host whose entry is gone: 2 for 23 h on
  2026-11-23; target 0 after one poll. Falsified by `ps` on the check host
  showing a `lagrange-lane-gate` process with parent 1 and no live entry
  for longer than `LANE_GATE_POLL_S` plus one second.

## Impact

- lagrange_host: `roles/loop_host/files/lagrange-lane-gate` (`copy_log`, a
  sweep before `take_claim`), a new test
  `packages/lagrange_host/test/loop_host_lane_gate_copier_test.exs`.
- docs: the lane-gate part of `docs/agents/testing-runs.md`; `packages/lagrange_host/CHANGELOG.md`.

## Consumers

- RESHER and Lagrange loops on dev1, whose precommits route to check-178.
  Cost: one `kill -0` and one `ps -o ppid=` per copier poll; one `ps` scan
  per entry start.
  Escape hatch: none needed; the sweep touches only the account's own
  lane-gate processes whose entry is gone.
