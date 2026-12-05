## Why

Each product has its own orchestrator: Lagrange, RESHER, Axonn and Reelsberry. Nothing sits above them except the person, so the person does the cross-project work: comparing, prioritising, diagnosing and teaching. In the person's messages to orchestrators from 2026-12-03 to 2026-12-05:

- **Assessment.** "How efficiently have the loops worked lately?" (12-04 04:48), "How efficient is the work, can we speed up?" (14:07), "How is the steward, how effective is it?" (12-05 04:33). Each orchestrator answers for its own product. None compares the four.
- **Strategy.** "When can we deploy a green release to production?" (12-04 06:05). "Split the checks into parts, approve in chunks, I can't wait any longer" (12-05 09:37). Priorities across products are set ad hoc in chat and gone at the next compaction (3119 compactions across the person's sessions).
- **Coordination of research.** "The other orchestrator is researching too" (12-04 05:20). Two orchestrators studied the same slow checks at the same time.
- **Diagnosing another orchestrator.** "The slavques orchestrator has trouble deploying to staging, what does it or do we need?" (12-05 04:44).
- **Teaching.** On 2026-12-03 the person had to order every orchestrator to "teach orchestrators the rules at once" after a Codex orchestrator ran checks on a hotfix and stalled. The rule exists only as text in `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/peers.md:8`, which each orchestrator applies to its own peers when it remembers to.

The parts a strategist needs already exist per product:
- the fleet file (`deployment/FR-478`);
- the forecast per change (`coding-loop/FR-934`);
- the health pass (`coding-loop/FR-1616`);
- the nightly waste report (`coding-loop/FR-1667`);
- the weekly cost, speed and quality report (`verification/FR-1130`);
- the person's open decisions (`list-the-persons-decisions-from-the-repository`);
- the orchestrators' lessons (`teach-orchestrators-the-platform-lessons`);
- the per-orchestrator digest (`take-the-person-off-the-orchestrators-routine`).

Nothing reads them together, keeps a strategy across products, or acts on what they show.

## What Changes

The roles, from rules to judgement:
- the **steward** answers by written rule, with no model;
- the **orchestrator** drives one product's loops, lanes and plan;
- the **strategist** analyses the whole fleet, keeps the strategy, directs and coaches the orchestrators, and proposes;
- the **person** decides what no grant covers.

The strategist is a professional analyst and judge. It is not an imitation of the person: its knowledge of the person is their decisions, grants and priorities, not their style.

- **`coding-loop/FR-2044`: it wakes on a clock and on its own monitor.** A pass runs each window (default 60 minutes) and on any trigger:
  - a red base;
  - a host idle behind asks (`coding-loop/FR-431`);
  - a wait past its median;
  - a repeated directive (`coding-loop/FR-2042`);
  - a health alert;
  - an orchestrator silent for a window.

  Each pass appends one `strategy_pass` entry naming its trigger, what it read and what it did. It works in a session with automatic compaction. Its state lives in the strategy record and the ledger, never only in its context, and after a compaction its first call reads them back.
- **`coding-loop/FR-2045`: one fleet read.** `mix lagrange.loop fleet --json` gathers, for each product on each loop host of the fleet file:
  - the digest;
  - the forecast;
  - the health items;
  - the last waste and weekly figures;
  - the person's open decisions.

  A host that does not answer is a row saying so, not a failure of the read.
- **`coding-loop/FR-2046`: a strategy record.** A `strategy` entry holds:
  - the goals, each with its metric, target and date;
  - the priority order of streams across products;
  - the current bets, each with its expected effect and a kill criterion.

  The strategist revises it at most daily, and each revision cites the figures it read. A goal off target for two windows forces a revision or a question to the person.
- **`coding-loop/FR-2047`: directions to orchestrators.** The strategist addresses an orchestrator through an inbox item of kind `direction`. Each direction carries:
  - a decision;
  - one line of reason;
  - a done criterion;
  - the evidence to return;
  - the metric it expects to move.

  The orchestrator answers with that evidence, or refuses with a reason. A direction left unanswered for a window is a health item. Two orchestrators about to work on the same cause get one direction that names the owner.
- **`coding-loop/FR-2048`: coaching.** When the same mistake shows twice, in one orchestrator or across two, the strategist writes a lesson row in each product it touches and a draft that encodes the rule as a check, a policy entry or a skill edit. Sources are lesson repeats, reviewer findings, the person's corrections and waste classes. A lesson learned in one product reaches the other products' operations docs in the same pass.
- **`coding-loop/FR-2043`: it answers only within the grants.** The strategist answers an orchestrator's ask only under a standing grant, quoting it in a `decision` entry by `strategist`. It never grants, never loosens a guard, and never acts on the not-granted list. Every message it sends names it as the author. What no grant covers goes to the person in one batch, with its recommendation.
- **`coding-loop/FR-2049`: its own scorecard.** Each direction and each strategy bet records its predicted effect. The weekly report shows, per week:
  - how often the predicted effect held;
  - directions the person reverted;
  - the person's routine messages to orchestrators per day.

  A strategist whose hit rate falls below half for two weeks puts its own method to the person.
- **The `lagrange-strategist` skill** carries the pass, the reading order, the forms of a direction and a strategy revision, and a reference `owner-priorities.md`. That reference is built from the person's sessions in Russian and English, written in English, scrubbed of addresses and secrets, and refreshed weekly. It holds decisions and priorities only, never phrasing.

## Non-Goals

- Imitating the person's voice or answering as the person.
- Any decision outside a standing grant, or a change to the grants.
- Replacing the orchestrators or the steward. The strategist directs them and never runs a lane, a landing or a deploy itself.
- Relaying messages between orchestrators, which already works.
- Production, credentials, and hosts outside the fleet file.

## Assumptions

Within the clarification budget of 3:

1. The strategist runs as one Claude Code session on the person's Mac, woken by a scheduled task for the window and by a background `fleet` wait for triggers, reaching loop hosts as the orchestrators do (MCP entry or SSH `mix lagrange.loop`).
2. The strategy record lives in the ledger of the Lagrange loop host, with one entry per revision. Product hosts read it through `fleet`.
3. The window is 60 minutes, the same as the orchestrator's (`coding-loop/FR-2039`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2043` to `coding-loop/FR-2049` (added).

## Metric

- The person's routine messages to orchestrators per day (assessment, strategy, coordination, diagnosis, teaching), as in `take-the-person-off-the-orchestrators-routine`. Baseline: about 6 a day from 2026-12-03 to 2026-12-05. Target: 1 or fewer. Falsified by a 7-day window after landing with more than 2 a day.
- The strategist's hit rate: the share of directions and bets whose predicted effect held. Target: half or more.

## Impact

- `packages/lagrange_loop`: the `fleet` command, the `strategy`, `strategy_pass` and `direction` ledger kinds, the direction inbox item and its health item, and the scorecard rows in the weekly report.
- A new skill `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-strategist/`, with `references/owner-priorities.md` and the script that rebuilds it.
- `lagrange-orchestrator` SKILL.md: answering a direction.

## Consumers

- The Lagrange, RESHER, Axonn and Reelsberry orchestrators, which the strategist directs at once.
