## Context

`Gatehouse.OpenSpec.Land` drains the queue one entry at a time today (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:150`), and the train of `keep-one-train-in-flight` (a draft on a branch, not on main) adds forming. The step functions live in `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:1`.

## Evidence

MEASURED 2026-11-25 on 130.17.17.61, read only (`/home/dev2/orch/trainq/events.log`, the logs `trainN-check.log` and `trainN.out` beside it). UTC.

| train | lanes | formed | first openspec.check red | minutes | red step | lane |
|---|---|---|---|---|---|---|
| train23-1124 | 5 | 19:22:03 | 21:05:03 | 103 | `citations` | `lane/lggq-1124` (`~/lanes/t23fix-1125.md:4`) |
| train30-1125 | 4 | 03:34:54 | 04:28:08 | 53 | `cited ids` | `lane/derive2-1125` (`~/lanes/citefix-1125.md:4`) |
| train33-1125 | 15 | 09:01:42 | 11:12:57 | 131 | `docs.rules`, `bookkeeping.attributes`, `bookkeeping.debt` | `lane/derive1-1125` |

train33's order, by the events: FORMED 09:01:42, the rehearsal set ended 09:34:50, REHEARSED 09:52:51, then approvals, then openspec.check red at 11:12:57 with a check log of 344.7 s (`train33-1125-check.log`). Its check took under 6 minutes: at forming, the red would have been known by about 09:08.

The bridge runs the check after the approvals (`/home/dev2/orch/lgtrain.sh`, the line `mix openspec.check`, after the approve loop) and the rehearsal before the train starts (`/home/dev2/orch/trainq.sh`, `start_rehset`, then `start_rehearse`). Those are the two places a bridge edit would move.

READ 2026-11-25, read only: `git config --get-regexp .^merge.` in the clone the bridge merges in (`/home/dev2/orch/warm-node-1122`) prints nothing. The nine CONFLICT events of 2026-11-25 in `events.log`: `lane/derive1-1125` in train32 (`packages/lagrange_test_kit/api.snapshot` alone) and `lane/speedtails-1125` in train33 (`openspec/changes/archive/INDEX.tsv` alone) have only files with a driver; `derive1b`, `derive2b` and `kitclose` mix such files with hand-written ones; `mega`, `autoloop`, `slotown` and `advwatch2` are code conflicts. Whether a registered driver would have merged the two was not run.

## Decisions

### D1. The check sits after the merges

The train tree needs no approvals to be checked, because drafts are drafts in both. A check that an approval changes (`openspec.status.check`, `ticked without a contract`) runs again after the approvals, only for the changes approved, through the content keys of the process checks.

### D2. Naming a lane by absence

The train with N entries and a red on checks R: for each entry, oldest last, the lander builds the train without it (a merge, no push) and runs R. The first absence that is green names the lane; the rest of the train goes on and is not checked again for R. N extra runs of cheap checks cost minutes; the train that stops for the red costs hours. Two lanes that make one red together have no single absence that turns it green, and the train is held with both named by the paths of the finding when the finding names a file.

### D3. A base red

The lander runs R on the base first. A red the base has too holds no lane: the event names the base and the train goes on only if the red is not a blocking one (`testing/FR-1249` already makes a base finding a note for baseline steps).

### D4. The drivers

The lander calls the registration that `mix setup` does (`Gatehouse.MergeDrivers`) on the clone before the first merge, so the forming does not depend on who cloned it. Once `install-git-hooks-from-gatehouse-only` lands, it calls `mix gatehouse.githooks`.

## Risks / Trade-offs

- [Cheap checks on the merged tree are 3 to 6 minutes on a loaded host] -> still shorter than a rehearsal, and cheaper than the red it finds.
- [The tree after the approvals differs] -> D1.
