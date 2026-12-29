## Why

Only a batch the loop itself lands gets a review (`coding-loop/FR-10456`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:1183`). A train pushed to the mirror, `mix lagrange.ship` and `mix gatehouse.hotfix.land` put code on main that no reviewer reads. The owner decided on 2026-12-24 that one reviewer reads every landed train, after it lands and without holding it, and that what it finds is fixed afterwards.

## Evidence

- The first review of such a range, run by hand on 2026-12-24 over 62 files of a consumer (`725480c8..188069288`), read 87 000 tokens in 11 minutes and found 5 high defects, each with the input that gives the wrong amount.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `batch_review/3`: called only from the runner's own landing of a batch.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: a run's blast radius was read from the root checkout, so a change generated on its own branch ran as `coupled` whatever its metadata named.

## What Changes

- `coding-loop/FR-12247`: the watch keeps the last reviewed main of a repository and, when main moved past it, starts one read-only review of the range in a unit of its own (`mix lagrange.loop review --train`, `Lagrange.Loop.TrainReview`). Blocking findings on money, stock, access or tenant isolation go to one fix run of blast radius critical, the other blocking ones to inbox items, and one `train_reviewed` event records the review.
- The reviewer's result takes `severity`, `area` and `input` per finding and `unread`, all optional.
- The reviewer's prompts leave out the files of the `generated:` rows.
- A run reads the blast radius of a change its root checkout does not hold from its worktree.

Apps: `lagrange_loop`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: the watch of every product, whose main gets a review whoever landed on it.
  - Cost: one session, or up to 8 for a large range, on the reviewer entry of the critical radius per moved main, one review at a time, only with room on the host.
  - Escape hatch: `train_review: [start: false]` of `Lagrange.Loop.Watch.tick/2` starts none.
- The orchestrator of a product, which lands trains, ships and hotfixes by hand: its inbox takes the blocking findings no fix run holds.
  - Cost: one item per such finding.
  - Escape hatch: the same option.

## Impact

- `lagrange_loop`: `TrainReview` (new), `Watch`, `MainRepair`, `Finish`, `Turn.Review`, `Runner`, the `review` command.
- Not covered: reviews before a landing, and what lands before the first tick that records the start.
