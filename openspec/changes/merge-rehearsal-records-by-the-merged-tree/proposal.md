## Why

On 2026-11-26 at 10:12Z train46-1126 of trainq on dev2, the lane `lane/livefix8-1126` alone, went red only because its merge onto the new main conflicted in `openspec/changes/free-the-loop-from-idle-waits/rehearsal.txt` and `openspec/changes/notice-a-loop-host-idle-behind-asks/rehearsal.txt`: train45 had landed a fresh rehearsal of the same two changes (main commit `91445a416`). A content conflict in a generated record costs a whole train, about 70 minutes, and a hand requeue.

A rehearsal record is generated: `Lagrange.Loop.Rehearsal` writes it whole, with a `tree:` line naming the tree of `packages/lagrange_loop/lib` it was rehearsed on (`packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex:328`), and it is judged by that hash alone against the working tree (`packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex:67`, `lagrange@c5bd47342e:ops/lib/loop_rehearsal.ex:277`). Yet `.gitattributes` gives it no driver (`.gitattributes:16`), so git merges it as text, and two records of one change always differ on their `tree:` and `status:` lines.

## What Changes

- **A `record` merge driver (`coding-loop/FR-961`).** `Gatehouse.MergeDrivers.Record`, run through `packages/gatehouse/priv/record_merge.exs`, never leaves a conflict. Of two rewritten records it keeps the side whose `tree:` line names the tree of the path the `record-tree` attribute gives, as the merge gives it. Otherwise it keeps the record of `HEAD`, which names another tree, so `loop.rehearsal` and the train's rehearsal set judge it stale and rehearse it. It never writes a `tree:` line, so a stale record never passes silently.
- **The rule.** `.gitattributes` declares `merge=record record-tree=packages/lagrange_loop/lib` for open and archived `rehearsal.txt` files.
- **Installed with the other drivers.** `Gatehouse.MergeDrivers.config/1` (`packages/gatehouse/lib/gatehouse/merge_drivers.ex:30`), which `mix gatehouse.merge_driver` registers, and the root `mix setup` (`./mix.exs:133`) register `merge.record`. So trainq's checkout and every lane clone get it from the command they already run.

## Non-Goals

- Rewriting the record after the merge from a rehearsal: the train's rehearsal set does that already, on the merged tree.
- Changing the record's format or the stale check.
- Registering the driver on hosts: the orchestrator runs the install command once in each clone after landing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-961`.

## Metric

- Trains red on a `rehearsal.txt` conflict: 1 on 2026-11-26 (train46-1126, MEASURED from the trainq events log, see the design's Evidence). Target 0 after landing and installing the driver.

## Impact

- `gatehouse`: the new `Gatehouse.MergeDrivers.Record`, `priv/record_merge.exs` and two more rows of `Gatehouse.MergeDrivers.config/1`. It names no product: the path it compares is the attribute's value.
- `lagrange_ops`: a test of `Ops.LoopRehearsal` over a merge with the repository's own rule.
- The root `mix.exs` and `.gitattributes`.
