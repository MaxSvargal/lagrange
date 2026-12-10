## Why

On 2026-12-02 at 22:04Z a detached `files:` run of `resher` on the check host 178 ended with exit 1 and ran no test.
Its `entry.log` held two lines: `lane-gate: run 20261202T220454Z-1260784 of resher queued 1` and
`lagrange-lane-gate: line 932: /home/gate/loops/logs/lane-gate-resher-claim.lock/pid: No such file or directory`. The
landing script read the 1 as a red verdict, and that false red blocked a hotfix of RESHER main.

Line 932 is the write of the claimer's pid into the claim lock of `deployment/FR-447`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:932` on the base f600848d99, `take_claim`; see Evidence below). The claim lock is a
directory taken with `mkdir`; a waiter that reads a dead pid in it removes it with `rm -rf` and claims again. Queued
detached runs take and release the claim lock every poll, so several waiters see one dead holder at once. One of them
removes the stale lock and takes it with `mkdir`; another, which read the same dead pid a moment before, then removes
that fresh lock. The new holder's pid write fails, and under `set -e` the entry dies with exit 1. The same removal can
also land after the new holder wrote its pid, so two entries hold the claim at once.

## Evidence

- The 178 run log, `entry.log` of run `20261202T220454Z-1260784` of `resher` on 2026-12-02 at 22:04Z, held only
  `lane-gate: run 20261202T220454Z-1260784 of resher queued 1` and
  `/usr/local/bin/lagrange-lane-gate: line 932: /home/gate/loops/logs/lane-gate-resher-claim.lock/pid: No such file or directory`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:932` on the base f600848d99 is the
  unguarded pid write `echo "$$" > "$claim_lock/pid"` in `take_claim`, after `rm -rf "$claim_lock"` of a stale lock at
  line 922.
- Reproduced on 2026-12-03 on the base by
  `packages/lagrange_host/test/loop_host_lane_gate_claim_lock_test.exs`: `deployment/FR-1939/S1` ends with exit 1 and
  `lagrange-lane-gate: line 932: .../logs/lane-gate-demo-claim.lock/pid: No such file or directory`, and
  `deployment/FR-1939/S2` finds the lock of a live claimer removed.

## What Changes

- **`deployment/FR-1939`: the claim lock never removes a lock taken after its holder was judged dead, and its
  failures never read as red.** A waiter removes a stale claim lock only under a second lock that serialises removals,
  and only after reading the holder again under it and finding the same dead pid, or still no pid in a lock older than
  a minute. A claimer whose pid write fails, or whose lock names another pid after the write, claims again. A release
  removes the lock only when it names the releaser. A claim that cannot be taken within its bound ends with the busy
  exit 75, never with 1.

## Non-Goals

- Replacing the claim lock with `flock`: the tests run the entry on macOS as well, which has no `flock(1)`.
- The seat locks, the queue and the heavy run's slot: they keep their own staleness rules.
- How the landing script reads an exit of a detached run.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1939`.

## Metric

- Lane-gate entries that end with exit 1 and no gate run, from the `entry.log` files of detached runs on 178 (was at
  least 1 on 2026-12-02, which blocked a hotfix).

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`: `take_claim` and `release_claim`.
- `packages/lagrange_host/test/loop_host_lane_gate_claim_lock_test.exs` (new, runs the entry over stub seats as
  `packages/lagrange_host/test/loop_host_lane_gate_files_test.exs` does).
- Package `lagrange_host`. No app, resource or Elixir module changes.
