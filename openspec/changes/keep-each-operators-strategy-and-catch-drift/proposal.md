## Why

The orchestrator is the operator's permanent window into a product: the operator sets work through it, and it manages the autonomous loop. The skill says so in passing; the specs do not. The coding-loop purpose describes the loop and the orchestrator skill, not whose window the orchestrator is, and nothing keeps the operator's strategy or shows when the work drifts from it. So the operator does that by hand, across every product they run. In the operator's messages to the Lagrange, RESHER, Axonn and Reelsberry orchestrators from 2026-12-03 to 2026-12-05:

- **Assessment.** "How efficiently have the loops worked lately?" (12-04 04:48), "How efficient is the work, can we speed up?" (14:07), "How is the steward, how effective is it?" (12-05 04:33). Each orchestrator answers for its own product. None compares them.
- **Strategy.** "When can we deploy a green release to production?" (12-04 06:05). "Split the checks into parts, approve in chunks, I can't wait any longer" (12-05 09:37). Priorities are set ad hoc in chat and gone at the next compaction (3119 compactions across the operator's sessions).
- **Drift caught late.** "Tenth time I ask: make the checks fully asynchronous to development" (12-04 14:14). The orchestrator kept working on other things, and nothing showed the operator that the work had moved away from their goal until they noticed it themselves.
- **Coordination.** "The other orchestrator is researching too" (12-04 05:20). Two orchestrators studied the same slow checks at the same time.
- **Diagnosing another orchestrator.** "The slavques orchestrator has trouble deploying to staging, what does it or do we need?" (12-05 04:44).

The parts already exist per product:
- the fleet file (`deployment/FR-478`);
- the forecast per change (`coding-loop/FR-934`);
- the health pass (`coding-loop/FR-1616`);
- the nightly waste report (`coding-loop/FR-1667`);
- the weekly cost, speed and quality report (`verification/FR-1130`);
- the person's open decisions (`list-the-persons-decisions-from-the-repository`);
- the per-orchestrator digest and vitals (`take-the-person-off-the-orchestrators-routine`).

Nothing holds the operator's strategy, carries a strategic task to an orchestrator with a done criterion, or compares the work with the strategy. The orchestrator skill calls the orchestrator the agent in the operator's chat (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md:8`) and has it ask the operator product questions (`lagrange@b8fd69c85e:packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md:190`), but gives it no goals of the operator to judge drift against.

## What Changes

The roles:
- the **operator** owns a set of products, sets their strategy and gives the grants;
- the **orchestrator** is the operator's permanent window into one product and manages its autonomous loop;
- the **loop** and the **steward** do the work and answer by rule;
- an **operator's tool**, such as the optional strategist (`offer-operators-an-optional-strategist`), acts for one operator through the same interfaces the operator uses, with no more authority than that operator's grants.

Everything below works for every operator, with or without a tool.

- **`coding-loop/FR-2051`: the orchestrator is the operator's window and needs no tool.** Operator tasks reach the loop through the orchestrator. The orchestrator's cycle, digest, drift check and fleet read run the same with no tool configured. A tool's message names the tool and the operator it acts for, and is answered only within that operator's grants; what no grant covers goes to the operator.
- **`coding-loop/FR-2052`: a strategy per operator.** A `strategy` ledger entry, written by the operator through the orchestrator (`mix lagrange.loop strategy set`) or by their tool, holds:
  - the goals, each with its metric, target and date;
  - the priority order of the operator's products and streams;
  - the current bets, each with its expected effect and a kill criterion.

  Each revision cites the figures it read. Two operators keep two strategies; a conflict between them goes to the products' owner.
- **`coding-loop/FR-2053`: strategic tasks are directions.** The operator or their tool sends an orchestrator an inbox item of kind `direction`:
  - a decision;
  - one line of reason;
  - a done criterion;
  - the evidence to return;
  - the metric it expects to move.

  The orchestrator closes it with that evidence or refuses it with a reason. A direction left unanswered for a window is a health item.
- **`coding-loop/FR-2054`: the loop checks drift.** Each window the watch compares the work with the strategy, with no model call:
  - the share of started and runnable changes linked to no goal;
  - goals whose metric moves away from its target;
  - plan items past due.

  The result is in the digest, so the operator sees drift without asking. Past a threshold it opens an orchestrator item. The orchestrator first corrects its own plan; if the drift stays another window, it asks the operator. It holds drifting work only when the operator's grants allow a hold. The operator or their tool may send a direction at any step.
- **`coding-loop/FR-2055`: one read of an operator's products.** `mix lagrange.loop fleet [--json]` returns one row per product of the operator on each loop host of the fleet file: the digest, the forecast, the health items, the drift figures, the last waste and weekly figures, and the operator's open decisions. A host that does not answer is a row saying so.
- **`coding-loop/FR-2056`: predictions are scored.** Each direction and each bet records its predicted effect on a named metric. The weekly report shows, per author (the operator or a named tool), how often the predicted effect held and which directions the operator reverted.

## Non-Goals

- Renaming the orchestrator. The name is in the skills, the specs, the CLI (`--for orchestrator`) and the ledger's authors; this change writes down its role instead.
- The strategist itself, which is `offer-operators-an-optional-strategist`.
- Any decision outside a standing grant, or a change to the grants.
- Relaying messages between orchestrators, which already works.
- Production, credentials, and hosts outside the fleet file.

## Assumptions

Within the clarification budget of 3:

1. The strategy record lives in the ledger of each product's loop host, one entry per revision, keyed by operator. `fleet` reads them together.
2. The drift threshold is a third of started and runnable changes linked to no goal, or one goal off target for two windows.
3. The window is 60 minutes, the same as the vitals entry's (`coding-loop/FR-2039`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2051` to `coding-loop/FR-2056` (added).

## Metric

- The operator's routine messages to orchestrators per day (assessment, strategy, drift, coordination, diagnosis), as in `take-the-person-off-the-orchestrators-routine`. Baseline: about 6 a day from 2026-12-03 to 2026-12-05. Target: 1 or fewer. Falsified by a 7-day window after landing with more than 2 a day.
- Guard metric: the share of landed changes linked to a goal must not fall below its value in the week before landing.

## Impact

- `packages/lagrange_loop`: the `strategy` command and ledger kind, the `direction` inbox item and its health item, the drift figures in the watch and the digest, the `fleet` command, the scorecard rows in the weekly report.
- `lagrange-orchestrator` SKILL.md: whose window the orchestrator is, answering a direction, acting on a drift item.

## Consumers

- Every operator of a Lagrange product, and the Lagrange, RESHER, Axonn and Reelsberry orchestrators.
