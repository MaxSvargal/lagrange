## Why

On 2026-11-27 seat 1 of `lagrange` on the check host 178 was held for about 7 h by a live holder whose run had ended
(design.md, `## Evidence`). The lock named gate `precommit-step:affected`, started 1795782493 (12:28:14Z). Its run log
ended at 13:33:14Z with `SIGTERM received - shutting down` and `Writer crashed (:epipe)`, 3900 s after the start: the
precommit wall time of 3600 s plus the grace of 300 s, the unit's `RuntimeMaxSec`. It had no `ran over its wall time`
line. The holder was a bash with parent pid 1, in a session scope rather than a unit. It kept one child in a sleep loop,
and its lock still held a `client` file. Every lagrange train after that got exit 75 (`detached runs are queued for a
seat before this one: seat 1 ... since 12:28:14Z`), until the orchestrator ended the holder at 19:50Z.

The deployed script (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`, 178 at main
1f27df0aa) has two faults:

- **No claim judged the holder while another seat was free.** `stale` would have freed it from 13:33Z: for a
  `precommit-step:*` gate `max_of` gives the precommit wall time, not 0
  (`lagrange@1f27df0aa:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:331`). But the
  refusal calls `stale` only when no seat is free
  (`lagrange@1f27df0aa:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:926`), and so does
  the claim (`lagrange@1f27df0aa:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1032`).
  With seat 2 free, seat 1 was never judged. It still counted as held, for the queue line and for `other_held`, which
  holds precommits back behind an aged heavy run. Also, the no-client test of `stale`
  (`lagrange@1f27df0aa:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:327`) asks for a lock
  with no `client` file. Every holder of this script writes one at its claim
  (`lagrange@1f27df0aa:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:831`) and removes it
  only with the lock (`lagrange@1f27df0aa:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:737`).
  So that test never fires for a holder whose session is gone and whose watchdog no longer marks it orphaned.
- **The holder's end waited on the unit without a bound.** `cleanup` kills the watchdog first
  (`lagrange@1f27df0aa:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:699`). It then blocks
  in `systemctl --user stop` and `wait "$child"`
  (`lagrange@1f27df0aa:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:704`,
  `lagrange@1f27df0aa:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:706`) before it stops
  the copier (`lagrange@1f27df0aa:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:722`) and
  removes the lock. The copier (`lagrange@1f27df0aa:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:367`)
  sleeps each poll until USR1 or a failed write, and it writes only when the log grows. A `systemd-run` that does not
  return leaves exactly what 178 showed: a live entry with parent 1, a sleeping child, and the lock with its `client`
  file. The main `wait "$child"`
  (`lagrange@1f27df0aa:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1137`) is likewise the
  only way a run's end reaches the entry. A unit whose command wrote its exit but whose `systemd-run` never returns
  holds the seat until a claim frees it.

Searched first (`stale`, `holder`, `wall`, `copier`, `outlive` over `openspec/changes`):

- `end-a-lane-gate-entry-within-its-wall-and-grace` (approved, unbuilt, `deployment/FR-575`, `deployment/FR-576`)
  records the same signature on 2026-11-24. It bounds the end after the wall time (verdict first, recorded signals, a
  `systemctl --user kill`, reaped helpers) and adds a `deadline` file for `stale`. This change does not replace it and
  does not edit it. Only the bounded wait for `systemd-run` in `cleanup` (its D3) is built here, because the hotfix
  needs it. Its other tasks stay open.
- `end-a-lane-gate-copier-with-its-entry` (approved, unbuilt, `deployment/FR-562`, `deployment/FR-563`) ends a copier
  whose entry was killed. Here a claim's `free_holder` may now KILL a stuck holder, so the copier's `kill -0` of its
  entry (the first half of its task 1.1) is built too. Its parent check and its sweep stay open.

## What Changes

- **`deployment/FR-1605`: each claim frees every stale holder, with a free seat beside it or not.** Right after it
  takes the claim lock, and on every retry of a queued run, the entry judges every held seat with `stale` and frees the
  stale ones. A holder whose recorded session is gone, with parent pid 1 and no live attached client, gets the orphan
  mark its watchdog would write, so it is freed once the orphan time has passed. A holder is judged by the bound it
  recorded in its lock (`bound`: its wall time, plus the longest heavy queue wait for a `--wait` run), else by its
  gate's wall time.
- **`deployment/FR-1606`: a holder whose run ended exits within the grace.** When the unit's command has written its
  exit to the lock and the entry is still there `LANE_GATE_GRACE_S` later, the watchdog sends it TERM. The entry ends
  with that exit and the line `lane-gate: seat N of REPO ended after its run exited C`. In `cleanup`, the unit's stop
  (through `timeout` where installed) and the wait for `systemd-run` are bounded by the grace, then `systemd-run` gets
  KILL. The copier and the watchdog end once their entry is gone.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1605` and `deployment/FR-1606`. They complete the stale claim of
  `deployment/FR-446` and `deployment/FR-448` (`end-a-lane-gate-run-when-its-client-hangs-up`).

## Non-Goals

- The verdict-first end, the recorded signals and the `systemctl --user kill` of `deployment/FR-575`, the `deadline`
  file and the copier's read status of `deployment/FR-576`, the copier's parent check and the sweep of
  `deployment/FR-563`. Those stay with their approved changes.
- Why `systemd-run` or `systemctl --user stop` did not return on 178. The holder's process tree was not kept, so this
  change bounds every wait instead of naming one cause.
- The `Writer crashed (:epipe)` line of the run: it is the gate's own output inside the unit.

## Metric

- Hours a lane-gate seat of a check host stays held after its holder's run ended: about 7 h on 2026-11-27 (12:28Z to
  19:50Z), target at most the gate's wall time plus twice `LANE_GATE_GRACE_S` after its start. Falsified by a
  `lane-gate-REPO-N.lock` whose `started` lies further back than that while a claim of REPO ran.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`: `stale`, a new `attached_in` and
  `free_stale`, the claim and the queue retry, `watch_client`, `copy_log`, `cleanup`, the TERM trap and the run's start
  (the `bound` file).
- `packages/lagrange_host/test/loop_host_lane_gate_hangup_test.exs` (`:local_play`): five scenarios and a `stuck`
  mode of its `systemd-run` stub.
- Package `lagrange_host`. No app, resource or Elixir module changes.

## Consumers

- The Lagrange and RESHER trains, lanes and loops whose gates route to the 178 lane gate.
  Cost: one `stale` pass over the seats per claim and per queued retry (a few `ps` and `kill -0` calls), one more file in
  each seat lock.
  Escape hatch: `LANE_GATE_GRACE_S` sets the grace; `LANE_GATE_MAX_S_PRECOMMIT=0` and `LANE_GATE_MAX_S_HEAVY=0` keep a
  gate without a wall time, as today.
