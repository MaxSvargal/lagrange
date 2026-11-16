# ADR 0015: Agents develop end to end and improve the platform by its metrics

- **Status:** accepted
- **Date:** 2026-11-16
- **Decided by:** the owner, by person, in chat on 2026-11-16: "write into
  Lagrange the goal of full automation of agentic development with
  self-learning and self-improvement based on metrics"
- **Applies to:** `packages/lagrange_loop`, `packages/gatehouse`,
  `packages/gatehouse_openspec`, `packages/lagrange_gen`, the roadmap and
  every change proposed to Lagrange or to a product built on it
- **Amends:** nothing. It states the goal that the open loop, metrics and
  lesson changes serve.

## Context

The platform already runs agents through a coding loop, records what they
do and promotes recurring failures to lessons. The pieces were proposed one
incident at a time, and none of them says what they add up to. Without a
stated goal, a change is ranked by who asked last, and an improvement is
judged by how it reads, not by what it moved.

## Decision

1. **The goal.** Lagrange develops products end to end with agents: from an
   approved spec to a landed, deployed change. No person stands in that
   path except to approve specs and to take the decisions that are theirs:
   credentials, production, money and loosening a guard. The platform
   learns from its own run metrics and improves its own prompts, skills,
   schedules and gates.

2. **Measured means these figures.** Progress toward the goal is read only
   from figures the platform computes. Some exist in code, some are
   specified in open changes, some are still to be specified:

   | Group | Figure | Where it is |
   |---|---|---|
   | Autonomy | Interventions, parked changes, failed units per day | `mix lagrange.loop metrics` (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:373`), from `Lagrange.Loop.Status.health_metrics/3` (`packages/lagrange_loop/lib/lagrange/loop/status.ex:82`) |
   | Autonomy | Asks per day and their age, red idle minutes, untouched share of runs, orchestrator wakes per day and tokens per wake | `coding-loop/FR-369` in `steward-the-loop-host-by-a-written-policy`; the red idle alarm is in code (`packages/lagrange_loop/lib/lagrange/loop/idle_red_alarm.ex:3`) |
   | Autonomy | Asks per closed task | to be specified |
   | Flow | Idle hours with work, red base hours | `health_metrics/3` (`packages/lagrange_loop/lib/lagrange/loop/status.ex:74`) |
   | Flow | Lane lead time, first commit to merge | `verification/FR-1130`, `mix gatehouse.metrics` (`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.metrics.ex:3`) |
   | Flow | Lead time from spec approved to landed, share of approved changes blocked by a dependency, longest dependency chain | to be specified; `keep-the-inbox-to-decisions` already names a blocked change by its root (`coding-loop/FR-422`) |
   | Quality | First-pass gate share per attempt (red prepush share), reverts, escaped defects per 10 landings | `verification/FR-1130`, `FR-1131`, `FR-1134` |
   | Quality | Flakes per 100 test runs | `verification/FR-1134`, from `keep-one-flake-ledger-and-owned-quarantines` |
   | Cost | Tokens and list-price USD per accepted landed task, per change and task class | `verification/FR-1132`; per class in `coding-loop/FR-166`; per account and week in `coding-loop/FR-060` to `FR-069` |
   | Cost | Waste signals per agent (whole reads, rereads, polls, slow foreground) | `coding-loop/FR-204` in `learn-agent-practices-from-run-metrics` |
   | Cost | Wait share of a coder turn, prepush minutes per landing | the draft `stop-waiting-inside-a-coder-turn` (`coding-loop/FR-480`, on `lane/turn-waits`) measured turn waits by hand; prepush minutes per landing is to be specified |

   The weekly report's targets are ratchets kept in a targets file
   (`packages/gatehouse_openspec/lib/gatehouse/open_spec.ex:44`) that
   `--write` only tightens.

3. **Self-improvement is one loop.**
   metrics -> findings -> lessons -> a platform draft that names a metric
   and a ratchet -> approval -> landing -> the metric moves, or the change
   is reverted.
   - Failures and waste reach the lesson journal; `mix lagrange.lessons`
     promotes a recurring or costly signature to `openspec/lessons.tsv`
     (`packages/gatehouse/lib/gatehouse/lessons.ex:15`) and prints a draft
     (`packages/lagrange_gen/lib/mix/tasks/lagrange.lessons.ex:4`).
   - Routing and pacing learn from the same figures: the class table and
     the measured table (`coding-loop/FR-164` to `FR-174`, `FR-200` to
     `FR-203`) and the live controller with its revert of a step that made
     things worse (`coding-loop/FR-065` to `FR-068`).
   - **Every improvement names the metric it moves and is judged by it.**
     A practice or rule that did not move its signal is flagged and
     replaced by a check (`verification/FR-1144`), not by more prose.

4. **Constraints that do not move.**
   - The loop never loosens a guard by itself. A guard listed in
     `openspec/guards.txt`, a gate's configuration, a ceiling or a
     ratchet is loosened only by a person.
   - Containment stays: own identities per actor, no self-approval, no
     production credential on the loop host, budgets and kill switches
     (`coding-loop/FR-366`, `FR-367`). The fixed escalation list of
     `coding-loop/FR-368` stays out of any policy's reach.
   - A self-change to a gate, a prompt, a skill or a schedule is proven by
     the same gates as any other change, and by the metric it names.

## Consequences

- A new change states, in its proposal, the metric it moves, the
  direction and its expected size. A change that moves none says so and
  why.
- The roadmap is ranked by expected metric gain per cost, not by order of
  arrival.
- A figure marked "to be specified" above becomes its own change before
  the goal can be read from it.
- A landed change whose metric did not move within its window is a
  finding: it is reverted or its draft is rewritten as a check.
