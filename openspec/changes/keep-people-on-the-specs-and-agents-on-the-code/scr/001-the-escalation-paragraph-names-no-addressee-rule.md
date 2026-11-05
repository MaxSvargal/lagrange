# SCR-001: the escalation paragraph names no addressee rule and no staging boundary

Recommended: accept the proposed replacement: six roles, each with the rule that addresses it.

Status: decided
Decision: accepted as proposed (owner, 2026-11-05); see `## Decision`.

## Trigger

Signature: contradiction
Criterion: design.md, decision "Three roles: agents, an orchestrator, a person"; `coding-loop/FR-054` in `drive-a-loop-from-a-chat-within-limits`
Iterations affected: none (found by the 2026-11-05 debt review, item 68)
Cost to date on this criterion: $0.00

## Current text

> The person decides only the escalation list: a change to the
> principles or the product's OpenSpec configuration; an unresolved
> spec-reviewer finding or a contradiction between specs; a contract
> that widens the blast radius beyond the proposal or touches tenant
> isolation, money or quantity semantics, security, or data deletion; a
> production deploy or a push; spending over the budget. The
> orchestrator asks each as one question with options A, B and C and a
> recommendation.

## Why the loop cannot satisfy it

The paragraph names three roles and a list, but not who computes which
item goes where. `drive-a-loop-from-a-chat-within-limits` defines that
routing in `coding-loop/FR-054`: the runner computes each item's
addressee from the item alone, items for the person go out through
`on_wait`, and the orchestrator can only widen the person's share with
`escalate`. It also uses six roles (person, orchestrator, runner,
planner, coder, reviewer), where this paragraph has three, and it
treats a staging deploy, its failure and a staging pause as the
orchestrator's, which this paragraph does not say. A reader of this
approved change could read "the orchestrator asks each" as the
orchestrator choosing the addressee, which FR-054 forbids, and could
read "a production deploy" as covering staging. FR-054 now carries the
production deploy, the push and the budget items, so the two lists
match; only this paragraph's wording is behind.

## Fault layer

Spec

The approved design paragraph is the text that is behind; the code it
describes (`approve --by orchestrator` and its refusals) is unchanged.

## Proposed replacement

> Roles follow the table of `drive-a-loop-from-a-chat-within-limits`:
> the person; the orchestrator (the chat session that drives the loop
> through `mix lagrange.loop mcp` or the commands run outside
> `GATEHOUSE_ACTOR=agent`); the runner (deterministic code); and the
> planner, coder and reviewer agents, which never approve and never
> write `contract.yaml`. The orchestrator approves on its own what needs
> no person. The person decides only the escalation list: a change to
> the principles or the product's OpenSpec configuration; an unresolved
> spec-reviewer finding or a contradiction between specs; a contract
> that widens the blast radius beyond the proposal or touches tenant
> isolation, money or quantity semantics, security, or data deletion; a
> production deploy or a push to a remote; spending over the weekly
> budget or lifting a budget hold. A staging deploy, its failure and a
> staging pause are not on the list; they are the orchestrator's. The
> runner, not the orchestrator, computes each item's addressee from the
> item alone (`coding-loop/FR-054`): items on the list go to the person
> through `on_wait`, every other item queues for the orchestrator, and
> the orchestrator may re-address one to the person with `escalate` but
> may not keep a listed item from the person. The orchestrator puts each
> question it raises with the person as one question with options A, B
> and C and a recommendation.

The rest of the decision (what the approve command enforces, the gap it
records, `contract.yaml` arriving only through the approve command's
move) stays as written.

## Behavior change?

**NO**

The approve command's refusals (`verification/FR-1008/S6`), its actors
and its trailers are the same under both wording. The list of items the
person decides is the same, with "a push" read as a push to a remote and
"spending over the budget" read as both a start over the weekly budget
and lifting the machine's budget hold, which is how
`pace-the-loop-to-a-weekly-budget-and-tune-it-live` already treats them
(`resume --budget` refuses an agent actor). The addressee rule and the
staging boundary are behavior of `coding-loop/FR-054`, a draft, not of
this change; this replacement only names them so the two texts read
the same.

## Blast radius

contained
Capabilities affected: verification (design text only); coding-loop is
referenced, not changed

## Downstream regeneration required

- [ ] contract.yaml (no change)
- [ ] specs/verification/spec.md (no change)
- [ ] tasks.md (no change)
- [ ] tests for none

Only `design.md`'s "Three roles" decision is replaced, by the person or
the orchestrator applying this SCR.

## Alternatives considered

- Edit the approved design in place from the drafting lane. Rejected:
  the change is approved, and an approved change's text changes only
  through an SCR.
- Leave the paragraph and let `coding-loop/FR-054` be the only routing
  text. Rejected: a reader of the approved change gets three roles and
  no staging boundary, and the two lists drift again at the next edit
  of either.
- Move the whole escalation list into `coding-loop/FR-054` and delete
  it here. Rejected: the approve command's refusals live in this change
  and cite the list; deleting it would leave `verification/FR-1008/S6`
  without its reason.

## Decision

Decided 2026-11-05: accepted as proposed (owner, 2026-11-05): six roles,
the runner computes each item's addressee per `coding-loop/FR-054`, a
staging deploy is the orchestrator's, and a production deploy and a
push are the person's. Applied to `design.md`: the decision "Three
roles" is now "Six roles" and holds the proposed replacement word for
word; the rest of that decision stays as written. No spec, contract or
task changes.
