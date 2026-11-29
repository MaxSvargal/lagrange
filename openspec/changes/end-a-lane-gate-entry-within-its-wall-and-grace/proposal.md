## Why

MEASURED 2026-11-24 by the orchestrator on the check host 178.172.172.255
(design.md, Evidence): a `lagrange-lane-gate resher precommit` entry for a
RESHER lane bundle started at 03:14:20 +03 (pid 3671385, a child 3671546
looping `sleep 5`, standard output a pipe). Its run log ended at 04:19 +03
with two `SIGTERM received - shutting down` lines, after the run's wall time
of 3600 s, and no `ran over its wall time` line and no exit were written.
The client `ssh gate@178 lagrange-lane-gate ... < bundle` on 130.17.17.61
waited 2 h 18 min with no output until the orchestrator killed it (exit 255).
The server process was still alive at 06:46 +03, 30 min later. The run had
already rerun its failed tests alone.

The entry's end is not bounded and dies on a second signal:

- `cleanup` first resets HUP, INT and TERM to their default
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:469`),
  then blocks in `systemctl --user stop "$unit"` and `wait "$child"`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:477`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:479`)
  while the unit's BEAMs shut down. Only after that does it write the wall
  time line, the exit and stop the copier
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:482`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:484`).
  A TERM that lands in that window ends the entry at once: no verdict line,
  no exit, a lock left behind, and a copier that never ends. It holds the
  SSH session's output open, so the client waits forever.
- A claim of another bundle sends exactly that TERM. `stale` counts the
  holder's age from `started`, written when the seat is taken
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:581`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:222`),
  but the run's deadline counts from the unit's start, after the fetch and
  checkout (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:748`).
  So `free_holder` signals the holder
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:233`)
  while the holder is still stopping inside its own grace.
- The copier's `tail -c +N | head -c M`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:266`)
  runs under the script's `pipefail` with SIGPIPE ignored
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:58`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:144`).
  When the log grows between `wc -c` and `tail`, `tail` fails on the pipe
  `head` closed. The copier then reads that as a failed write to the client,
  marks the client gone and exits, and the client hears nothing more.

Searched first (`wall time`, `lane-gate`, `copier`, `outlive` over
`openspec/changes` and `openspec/specs` on main and every `origin/draft/*`
and `origin/land/*`):

- `end-a-lane-gate-copier-with-its-entry` (approved, unbuilt,
  `deployment/FR-562`, `deployment/FR-563`) ends a copier whose entry was
  SIGKILLed and sweeps what such an entry left. It still leaves the run with
  no verdict, and it does not stop an entry from dying in its own cleanup.
  This change keeps the entry alive until its end is complete. It is not
  edited.
- `judge-a-gate-stopped-at-its-wall-time-by-its-stop` (approved,
  `coding-loop/FR-803`) reads the wall time line on the loop side; this
  change makes sure that line is always written.
- `bound-every-gate-wait` (approved, `testing/FR-1398`) ends a quiet remote
  stream on the client; this change ends the server side that held it.

## What Changes

- **An entry ends within its wall time plus the grace, with a verdict**
  (`deployment/FR-575`). At the wall time the entry first writes
  `lane-gate: seat N of REPO ran over its wall time of S s; stopped` and the
  exit 124 to the run log and the lock, then stops the unit. The stop is
  bounded: `systemctl --user stop` for at most half the grace, then
  `systemctl --user kill --signal=KILL`. A HUP, INT or TERM that arrives
  while the entry ends is recorded and does not cut the end short. The
  copier and the watchdog are reaped before the entry exits, and no helper's
  `sleep` holds the client's output, so the SSH session reaches end of file
  and the seat's lock is gone.
- **A stale claim and the copier judge by the run's own clocks**
  (`deployment/FR-576`). The run writes its deadline to the lock, and
  `stale` counts the wall time plus the grace from that deadline. A copier
  ends as gone only when its write to the client fails, not when `tail`
  fails on a log that grew.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-575` and `deployment/FR-576` (added). They
  complete the wall time of `deployment/FR-448` and the client handling of
  `deployment/FR-446` (`end-a-lane-gate-run-when-its-client-hangs-up`).

## Non-Goals

- Why the RESHER run took its whole hour: `judge-a-gate-stopped-at-its-wall-time-by-its-stop`
  and the RESHER suite's own changes own that.
- A SIGKILLed entry: `deployment/FR-562` and `deployment/FR-563`.
- The client's own bound on dev1: `testing/FR-1398`.

## Metric

- Lane-gate entries on a check host that run past their wall time plus
  `LANE_GATE_GRACE_S`: one for at least 2 h 32 min on 2026-11-24; target 0.
  Falsified by a `lane-gate-REPO-N.last.log` with no `ran over its wall
  time` or exit line whose run started more than the wall time plus the
  grace ago, or by `ps` showing a `lagrange-lane-gate` process older than
  the heavy wall time plus the grace.

## Impact

- lagrange_host: `roles/loop_host/files/lagrange-lane-gate` (`cleanup`,
  `stale`, `copy_log`, `watch_client`, the run's start); a new test
  `packages/lagrange_host/test/loop_host_lane_gate_wall_test.exs`.
- docs: the lane-gate part of `docs/agents/testing-runs.md`;
  `packages/lagrange_host/CHANGELOG.md`.

## Consumers

- The RESHER and Lagrange loops and lanes on dev1 and dev2, whose
  precommits and prepushes route to check-178.
  Cost: one more file in the seat lock; at most one `systemctl --user kill`
  per stopped run.
  Escape hatch: `LANE_GATE_GRACE_S` sets the grace, as today.
