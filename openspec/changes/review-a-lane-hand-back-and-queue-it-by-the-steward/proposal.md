## Why

The owner asked on 2026-11-25 for proposals to move the orchestrator's routine into the platform and hand it to the steward. When a lane agent writes its `-DONE` line, the orchestrator's waiter wakes it (`~/orch/stewardize-in/wait4.sh`), and the orchestrator reviews the hand-back by the `lagrange-reviewer` skill in lane mode, then queues the branch for landing or sends findings back. On 2026-11-25 alone, to 11:22 UTC, the orchestrator logged 21 review rows ("CIROUTE-DONE reviewed: six drafts, 178 gate green, red only on base deps.audit; requeue"), and since 2026-11-22 it logged 18 queueing rows; its own count since 2026-11-22 is 21 reviews and 41 queueings (lane stewardize-1125, `~/orch/stewardize-1125.md`). MEASURED over 8 reviews of 2026-11-25 with a report on this host: 1 to 7 minutes from the report's `-DONE` line to the review row, median 4, while the orchestrator session was awake; nothing happens while it is not.

The reviewer skill already splits the review into checks a command decides and a judgement (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/SKILL.md:23`, `:63`), and its routes are a table (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/SKILL.md:93`). The loop runs the judgement as a read-only session for its own changes (`packages/lagrange_loop/lib/lagrange/loop/turn/review.ex:70`), but a lane hand-back is reviewed only "by the orchestrator, or a review sub-agent it started" (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/SKILL.md:17`). The landing intake already takes a branch pushed under its prefix (`packages/lagrange_loop/lib/lagrange/loop/config.ex:48`, approved `coding-loop/FR-599`); nothing between a lane's done marker and that intake runs without the orchestrator.

## What Changes

- **`coding-loop/FR-908`: the steward reviews a lane that reports done and routes it by the reviewer's table.** On a lane record (`coding-loop/FR-831`) whose lane exited 0 with a `-DONE` marker and a pushed branch, under a grant of kind `lane_review` (`coding-loop/FR-904`), the steward runs the command-decided checks of the reviewer skill on the pushed tip (committed, trial merge and whole-tree checks by `mix gatehouse.handback`, verdict record, protected paths, task records, named apps, ids), then the read-only reviewer session on the lane's diff. Routes: all green and `pass` queues the tip under the intake prefix (kind `queue`); a red check or `block` opens one item for the orchestrator with the numbered findings; an escalation finding opens a person item; a second `unknown` opens an orchestrator item. A branch whose landing needs an approval or a person step is never queued by the steward: it opens the person item and stops.
- **`coding-loop/FR-909`: each lane review is one record with its timings.** One row per review: lane, branch, tip, each check and its result, the reviewer verdict, the route, the queue ref or the item key, the grant, and the minutes from the done marker to the route. A tip that moved after the review is reviewed again before it is queued. `mix lagrange.loop steward --reviews` lists the rows and the median minutes from done to queue.

## Non-Goals

- Sending a lane back by resuming its agent: the item names the findings; a fix lane starts by the lane-start draft of this lane or by hand.
- Approving a draft the lane wrote, or running its accept script: the person-step queue of this lane's draft `queue-each-person-step-for-the-person-or-a-granted-session`.
- Reviewing loop changes: the runner's reviewer keeps them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-908` and `coding-loop/FR-909`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/steward/lane_review.ex` (new): the trigger, the checks, the session and the routes.
- `packages/lagrange_loop/lib/lagrange/loop/steward.ex`: the review pass.
- `packages/lagrange_loop/lib/lagrange/loop/reviewer.ex`: a lane prompt beside the change prompt.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: `steward --reviews`.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/SKILL.md`: a third session, the steward's lane review.
- Tests: `packages/lagrange_loop/test/lagrange/loop/steward_lane_review_test.exs` (new).

The app touched is `lagrange_loop`; the modules are `LaneReview`, `Steward` and `Reviewer`.

## Consumers

- The steward on the loop host, through `packages/lagrange_loop/lib/lagrange/loop/steward.ex`.
  Cost: one trial merge and one reviewer session per lane done; tokens count against the steward's daily cap.
  Escape hatch: without a `lane_review` grant no lane is reviewed and the orchestrator reviews by hand.
- The orchestrator session, through `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/SKILL.md`.
  Cost: it reads items for lanes that failed review instead of every hand-back.
  Escape hatch: lane mode of the skill stays for a lane it reviews itself.

## Metric

| Item | Baseline (MEASURED 2026-11-25) | Target |
|---|---|---|
| Lane review and queueing rows the orchestrator logs per day | 21 reviews on 2026-11-25 to 11:22 UTC; 18 queueing rows since 11-22 | items for failed reviews only |
| Minutes from a lane's done marker to its queue line | median 4 (n 8) while the orchestrator is awake; unbounded otherwise | 10 at any hour |
