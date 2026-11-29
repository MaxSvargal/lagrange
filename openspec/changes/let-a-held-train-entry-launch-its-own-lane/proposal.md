## Why

A train entry held on a conflict, or on a red that fails alone, waits for a person or the orchestrator. On the night of 2026-11-29 `lane/lgwastereport-1128` sat held on CONFLICT from 01:17Z to 03:54Z, unseen (`~/orch/trainq/events.log:2821`, the CONFLICT row of train176-1129). Every fix was the same hand-written brief. For conflicts: lgmerge177, lgmergewaste and lgmergetq ("merge origin/main, keep both sides, compile, affected on 178"). For a red that failed alone: lgapisnap, lgtaskfix and lgidxfix ("read the failed steps block, fix the cause, affected on 178"). Each then needed a hand supersede and requeue (the SUPERSEDED-HAND row at `~/orch/trainq/events.log:3037` is one of them). The lander holds the entry with text only and nothing follows (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:141`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex:148`).

Draft `merge-main-into-a-conflicted-queue-entry-and-requeue-it` (`coding-loop/FR-1623`, `FR-1624`) covers drivers and one resolver lane per group of conflicts. It has no fix lane for a red that fails alone, no alert, and no age bound on a held entry. This change adds one launch rule for both kinds from a fixed template.

## What Changes

- **`coding-loop/FR-1888`: a held train entry launches its own lane.** On a conflict the drivers leave, or on a red that fails alone, the queue starts one agent lane from a fixed template of kind merge or fix. The brief holds the conflict list or the failed-steps block, the entry's branch and head and the base. The lane runs at the model the setting `land: [held_lane_model:]` names. When the lane ends DONE the queue requeues the entry with its approvals and options. When the lane fails, or an entry stays held over 30 minutes, the queue opens an alert. At most one lane runs per entry, and the account window of `coding-loop/FR-904` applies.

## Non-Goals

- Merge drivers and grouping of entries by shared path: `coding-loop/FR-1623` and `FR-1624`. Where both are built, FR-1888 starts its merge lane through the FR-1624 grouping.
- A red that fails in a train with other entries: the bisect still decides which entry is red.
- Approving anything: the requeue carries the approvals the entry already had.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1888`.

## Metric

- `held_train_entries_requeued_by_hand`: held entries a hand supersede and requeue moved on. Night of 2026-11-29: at least 6 lanes (lgmerge177, lgmergewaste, lgmergetq, lgapisnap, lgtaskfix, lgidxfix). Target 0.

## Impact

- Package `gatehouse_openspec`: `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex`, a new `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/held_lane.ex`, tests in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_held_lane_test.exs`.

## Consumers

- The land queues of Lagrange and RESHER: `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex` holds entries and leaves them.
- The orchestrator: reads `held:` items instead of writing a brief per held entry.

Cost: about 1 task in `gatehouse_openspec`, one lane session per held entry (sonnet by default).
Escape hatch: `land: [held_lane_model: nil]` starts no lane and the entry stays held as today.
