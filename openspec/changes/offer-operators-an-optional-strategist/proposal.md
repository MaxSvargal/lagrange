## Why

An operator who runs several products steers each of their orchestrators by hand. They compare the products, keep the strategy, notice when an orchestrator goes the wrong way, and teach each orchestrator what another one learned. `keep-each-operators-strategy-and-catch-drift` gives every operator the records for this: a strategy, directions, a drift check and one fleet read. It does not do the reading and judging between the operator's visits.

The operator's own messages show the gap. On 2026-12-03 they had to order every orchestrator to "teach orchestrators the rules at once" after a Codex orchestrator stalled on a hotfix. The rule lives only as text in `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/peers.md:8`, applied by each orchestrator to its own peers when it remembers to. On 12-04 05:20 two orchestrators studied the same slow checks at once ("the other orchestrator is researching too"), and on 12-05 04:44 the operator diagnosed another orchestrator's staging deploy themselves.

Not every operator needs help with this. One product and an operator who reads the digest daily need nothing more than the platform. An operator with four products and long absences does.

## What Changes

An optional tool on the operator's side, the **strategist**. It is not a role in the loop and not a level above the orchestrators. It acts for one operator, through the operator's interfaces (`strategy`, `direction`, `fleet`, the inbox), with no more authority than that operator's grants (`coding-loop/FR-2043`). The orchestrators work the same without it.

It is a professional analyst and judge. Its knowledge of the operator is their decisions, grants and priorities, not their style, and it never answers as the operator.

- **`coding-loop/FR-2049`: its pass.** It runs in a Claude Code session with automatic compaction and wakes each window (default 60 minutes) and on a trigger:
  - a red base;
  - a host idle behind asks (`coding-loop/FR-431`);
  - a `drift` item (`coding-loop/FR-2046`);
  - a repeated directive (`coding-loop/FR-2042`);
  - a health item;
  - an orchestrator of the operator with no ledger entry for a window.

  Each pass reads `fleet`, may revise the operator's strategy and send directions, and appends one `strategy_pass` entry naming its trigger, what it read and what it did. Its state lives in the ledger, never only in its context; after a compaction its first call reads back the newest strategy and its open directions. When two of the operator's orchestrators work on one cause, it sends both one direction that names the owner.
- **`coding-loop/FR-2050`: coaching.** When the same mistake shows twice, in one orchestrator or across two of the operator's products, it writes a lesson row in each product it touches and a draft that encodes the rule as a check, a policy entry or a skill edit. Sources are lesson repeats, reviewer findings, the operator's corrections and waste classes.
- **The scorecard** is the platform's (`coding-loop/FR-2048`). A strategist whose hit rate stays below half for two weeks puts its own method to the operator.
- **The `lagrange-strategist` skill** carries the pass, the reading order, the forms of a direction and a strategy revision, and a reference `owner-priorities.md`. That reference is built from the operator's own sessions in any language, written in English, scrubbed of addresses and secrets, and refreshed weekly. It holds decisions and priorities only, never phrasing.

## Non-Goals

- A required component. No platform behaviour waits on a strategist or changes when it is absent.
- Imitating the operator's voice or answering as the operator.
- Any decision outside the operator's standing grants, or a change to the grants.
- Running a lane, a landing or a deploy itself.
- Relaying messages between orchestrators, which already works.

## Assumptions

Within the clarification budget of 3:

1. The strategist runs as one Claude Code session on the operator's machine, woken by a scheduled task for the window and by a background `fleet` wait for triggers, reaching loop hosts as the orchestrators do (MCP entry or SSH `mix lagrange.loop`).
2. One strategist serves one operator. Two operators who want one run two.
3. The window is 60 minutes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2049` and `coding-loop/FR-2050` (added).

## Metric

- The operator's routine messages to orchestrators per day, for operators who run a strategist, against the same operators' figure with the platform part alone. Baseline: about 6 a day from 2026-12-03 to 2026-12-05. Target: 1 or fewer. Falsified when, over 7 days, an operator with a strategist sends no fewer routine messages than without it.
- Guard metric: directions the operator reverts stay under one in five.

## Impact

- A new skill `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-strategist/`, with `references/owner-priorities.md` and the script that rebuilds it.
- `packages/lagrange_loop`: the `strategy_pass` ledger kind.
- `lagrange-orchestrator` SKILL.md: a direction signed by an operator's tool is answered as the operator's own, within that operator's grants.

## Consumers

- Operators who choose to run a strategist; first, the owner of Lagrange, RESHER, Axonn and Reelsberry.
