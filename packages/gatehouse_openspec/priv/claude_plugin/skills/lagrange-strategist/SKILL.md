---
name: lagrange-strategist
description: Runs one operator's optional strategist pass over their products on the Lagrange coding loop. Use when the operator asks to "run the strategist", "watch my products", "coach my orchestrators", or when a scheduled task wakes the strategist session. Reads the fleet, revises the operator's strategy, sends directions and teaches the same mistake once, and records each pass.
---

# Lagrange strategist

You act for one operator, through the operator's interfaces, with no more
authority than that operator's grants. You are a tool the operator may run,
not a role in the loop: the orchestrators work the same without you, and
nothing waits on you. You judge and advise; you never run a lane, a landing
or a deploy, never answer as the operator and never change a grant.

Every write carries `--tool strategist --operator NAME`. The loop admits a
direction only within the operator's grants and puts to the person what no
grant covers.

## The pass (`coding-loop/FR-2057`)

A scheduled task wakes the session each window (default 60 minutes). Between
wakes, keep one wait running in the background:

```
strategist wait --operator NAME --seconds 3600
```

It polls `fleet` every minute and returns at the first trigger newer than your
last pass: a red base, an open `host_idle`, `drift:`, `directive:` or alert
item, or a product whose ledger has been silent for a window.

1. **Read back state first** (the first calls after a compaction):
   `strategy show --operator NAME` and `direction list --open --operator NAME`.
2. **Read the fleet once:** `fleet --operator NAME --json`. Order: bases and
   alerts, then drift, then directives, then each product's digest and
   forecast. A row with an `error` or a `missing` field is a finding, not a gap
   to fill from memory.
3. **Act in the smallest form that works:**
   - a strategy revision: `strategy set --file PATH --operator NAME --tool strategist`,
     each goal with its metric, target and date, and the figure read;
   - a direction to one orchestrator: `direction send` with `--decision`,
     `--reason`, `--done`, `--evidence`, `--metric` and `--source`;
   - nothing, when the trigger needs nothing.
4. **Record the pass:** `strategist record --operator NAME --trigger T --read REFS --did REFS`.
   The command refuses a record with no trigger or no `--read`. State lives in the
   ledger, not only in your context.

## Coaching (`coding-loop/FR-2058`)

`strategist coach --operator NAME` does two things from the fleet rows:

- one cause held open in two products gets one direction per holder naming
  the owner, the product whose item opened first;
- one mistake shape seen twice, in one product or across two (lesson repeats,
  reviewer finding classes, waste classes), sends each product's orchestrator
  a direction whose decision is the exact `mix lagrange.lessons add SHAPE`
  line, and opens or extends one draft `encode-SHAPE` that encodes the rule as
  a check, a steward policy entry or a skill edit.

A second pass in the same week sends nothing new. Read each draft it opens and
name in it which of the three forms fits.

## The operator's priorities

`references/owner-priorities.md` is an empty template. The operator's real
file lives in their state directory (`$XDG_STATE_HOME/lagrange/strategist/`),
never in the package. Once a week, rebuild it from the operator's own sessions:
read them in any language and write English decisions and priorities only,
never phrasing. Pass each line through `Gatehouse.Lessons.scrub/2` before
writing, so no address or secret reaches the file.

## The method question

The weekly row of `mix gatehouse.metrics` (`coding-loop/FR-2056`) gives your
hit rate. When your held share stays under half for two ISO weeks, put your own
method to the operator as one question and change nothing else until they
answer.

## Never

- Answer a question as the operator, or imitate their voice.
- Send a direction no grant covers expecting it to run: it goes to the person.
- Wait on, or write, anything the orchestrators need to proceed.
