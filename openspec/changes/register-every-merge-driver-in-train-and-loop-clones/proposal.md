## Why

On 2026-11-27 at 02:02Z train69 went red on add/add conflicts in 12 `openspec/changes/*/rehearsal.txt` files, which `.gitattributes` marks `merge=record`. The train's base clone had only the `tasks` and `bookkeeping` drivers registered, so git merged the records as text. The record driver was registered by hand at 02:10Z (platform ask A2 of lane asks-1127; evidence from the trainq events log on the lander host, outside this repository).

`openspec/changes/check-a-trains-merged-tree-before-its-slow-steps/specs/landing/spec.md:36` (`coding-loop/FR-915`, approved) makes a train register the drivers `bookkeeping`, `tasks` and `regenerate`; it names a fixed list, and `record` is not in it. `openspec/changes/merge-rehearsal-records-by-the-merged-tree/proposal.md` (draft, `coding-loop/FR-961`) adds the `record` row to `Gatehouse.MergeDrivers.config/1` (`packages/gatehouse/lib/gatehouse/merge_drivers.ex:30`) but lists "registering the driver on hosts" as a non-goal. This draft is that host-side step.

## Evidence

- 2026-11-27, train69: see Why.
- Measured by the orchestrator on 2026-12-06, steward on loop host 130, 24 hours: 19 Lagrange `base_conflict` answers and 32 escalations "rule base_conflict answered run X 2 times", the conflicts on `tasks.md` recurring as main moved. `.gitattributes` marks `openspec/changes/*/tasks.md merge=tasks`, whose driver keeps a tick from either side (`packages/gatehouse/lib/gatehouse/merge_drivers.ex:6`); a tick-only conflict reaches the loop only from a clone where that driver is not registered, which `coding-loop/FR-1574` closes.

## What Changes

- **A clone registers the whole config on each fetch (`coding-loop/FR-1574`).** Every train clone and every loop clone of a repository SHALL register each row of `Gatehouse.MergeDrivers.config/1` after each fetch, not a named list.
- **A check names a missing driver before the merge.** Before the first merge of a train or a loop's merge of main, the clone's `merge.NAME.driver` is compared with the config, and a missing or different row refuses the merge naming the driver.

## Non-Goals

- The `record` driver itself: `coding-loop/FR-961`.
- The list shape of `coding-loop/FR-915`: this change widens its set to the config; an SCR of `check-a-trains-merged-tree-before-its-slow-steps` is the orchestrator's to write.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `coding-loop/FR-1574` (added); it extends `coding-loop/FR-915`.

## Metric

- Trains red on a conflict a registered driver resolves: 1 on 2026-11-27 (train69, 12 files). Target 0.

## Impact

- `gatehouse`: a `check/1` beside `register/2` in `packages/gatehouse/lib/gatehouse/merge_drivers.ex`. The trainq bridge and the loop host's clone setup call it (outside this repository for trainq).
