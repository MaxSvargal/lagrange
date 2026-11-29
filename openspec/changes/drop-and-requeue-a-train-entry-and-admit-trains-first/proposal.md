## Why

The owner ordered on 2026-11-27 (translated): "keep optimizing and speeding up the processes". Three gaps of the train queue (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:892` reads the load a train does not read)
slow every lane behind a train (lane brief of gapdrafts-1127, item D):

- **Verbs.** An entry that must leave the queue (a lane withdrawn, a tree replaced) or a run that must stop and start again
  has no verb. Today the operator edits the queue by hand: a run stopped by hand reads as a red and the entry is held with
  `HELD-RED`, or the entry is added again and the queue holds two entries for one branch.
- **Order on the check host.** Lane precommits and a train's prepush wait in the same admission; a train that holds every
  entry behind it can wait behind lane precommits of branches that are not yet queued.
- **The load wait.** The train waits for a quiet host with its own load rule while the lane gate admits by CPU pressure and
  free memory (`deployment/FR-1586`, `openspec/changes/admit-a-gate-run-by-cpu-pressure-and-free-memory`). The two rules
  disagree, so a train starts into a host the gate would refuse or waits on a host the gate would admit.

## What Changes

- **`coding-loop/FR-1591`: `drop` and `requeue` verbs.** `drop ENTRY` removes an entry and stops its run when it has one,
  without a red line and without a hold. `requeue ENTRY` stops the entry's run as a stop (not a red) and puts the entry back
  at its old place once, never twice.
- **`coding-loop/FR-1592`: a train is admitted on the check host before lane precommits.** In the admission order of
  `deployment/FR-1586` a train's prepush takes the next free seat ahead of waiting lane precommits; a run already running is never stopped for it.
- **`coding-loop/FR-1593`: the train's load wait reads the host facts the lane gate reads.** Its wait ends when the gate's admission
  (`deployment/FR-1586`) would admit the run, from the same `/proc/pressure` and free-memory reading, not from its own load number.

## Non-Goals

- The admission rule itself (`deployment/FR-1586`, `deployment/FR-1587`).
- Pipelining a second train (`pipeline-the-next-train-behind-the-one-in-flight`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1591`, `coding-loop/FR-1592`, `coding-loop/FR-1593` (added).

## Metric

- False `HELD-RED` lines and duplicate queue entries after a hand stop: 0 in the verdict and queue records, each stop recorded as `stopped`. Today no count exists; the first measurement is task 1.1's.

## Impact

- The train queue (dev2's `~/orch/trainq`, outside the repository), `packages/lagrange_loop` queue records, and the admission order in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`.
