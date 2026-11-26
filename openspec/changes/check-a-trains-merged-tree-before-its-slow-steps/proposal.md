## Why

A train's order is: merge, then the rehearsal set, the rehearsal, the approvals, then `mix openspec.check`, then the prepush. So a red that the first check could name in minutes is found after the slow steps. Three trains of the two days before 2026-11-25 paid for it (design.md, Evidence): train23 formed at 19:22Z and its `citations` red came at 21:05Z, after three approvals; train30's `cited ids` red came 53 minutes after its forming; train33's three reds came 2 h 11 min after its forming, with 33 minutes of set computation and an 18 minute rehearsal before them. All three reds named one lane's content, and all the other lanes of those trains (4, 3 and 14) were held with it.

Two requirements hold parts of this. `coding-loop/FR-455` checks each entry alone on the base, which cannot see a lane's file moved from under a citation that another queued change holds (train23), and runs before the batch, not on the merge. The bisection of `coding-loop/FR-456` proves halves on the heavy tier, which a cheap red does not need. Neither says in what order a train's own steps run.

## What Changes

- **A train runs the cheap checks on its merged tree first (`coding-loop/FR-896`).** Right after the merges, before the rehearsal set, the rehearsal and the approvals, the lander runs the product's `cheap:` list of `.gatehouse.exs` (the one `coding-loop/FR-455` reads) on the train's tree, every check to its end. A train with no red goes on.
- **A red names its lane and sends only that lane back (`coding-loop/FR-897`).** For each entry, the lander runs the failed checks again on the train without that entry; an entry whose absence turns them green is returned with the finding, and the rest form the train again. A red that no single absence turns green, or that the base alone has, holds the train.

- **The clone a train forms in has the merge drivers (`coding-loop/FR-915`).** `.gitattributes` names `bookkeeping`, `tasks` and `regenerate` for the generated files (`./.gitattributes:3`), and `mix setup` registers the drivers (`./mix.exs:113`). The bridge clone has none registered, so git merged `api.snapshot`, `test_kit.snapshot` and `INDEX.tsv` as text and two lanes were held for a conflict in nothing but such files. The lander registers them before its first merge and refuses to form a train when it cannot.

## Non-Goals

- The bisection of a heavy red: `coding-loop/FR-456`.
- The bridge `~/orch/trainq.sh`: the orchestrator's script, retired by `keep-one-train-in-flight`. Its order is named in the design's Evidence as the case to fix there first.
- The approvals' own checks: an approved change's files change the tree after this check; `mix openspec.check` at its present place then reruns only what they touch (`key-each-openspec-check-on-the-paths-it-reads`).

## Metric

- Minutes from a train's forming to the first red of a cheap step: 103, 53 and 131 (trains 23, 30 and 33). Target under 10, falsified by a train over 10 in the week after landing.
- Lanes held with a train because of another lane's cheap red: 21 (4, 3 and 14). Target 0.
- Conflict holds whose only paths carry a merge driver: 2 of 9 (`lane/derive1-1125` in train32, `lane/speedtails-1125` in train33). Target 0.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `coding-loop/FR-896`, `coding-loop/FR-897` and `coding-loop/FR-915` added.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex` and its train steps; `land/steps.ex`.
