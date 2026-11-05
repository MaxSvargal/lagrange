## Context

The loop starts only approved changes, a person approves every change,
and a steward drafts maintenance with no specification. This change lets
a person approve a class of such drafts once, as a rule, and has the
loop stop that rule when its record turns bad.

## Decisions

- **A rule is a person's approval of a class, not an agent's judgment.**
  Principle X's boundary is that an agent never approves. A rule keeps it:
  a person wrote the rule, `.gatehouse.exs` is read-only to an agent, and
  each approval commit names the rule and its author. The runner applies
  the rule as it applies a gate, mechanically, and only it may approve by
  rule; `--by-rule` is the one approval the command lets the runner make.
- **The hard list is not configurable.** Only the maintenance shape is
  coverable: specifications and contracts are what a person owns, and
  `critical` and `coupled` work is where a wrong change costs most. At
  the finish the diff may not touch the principles, `.gatehouse.exs` or a
  migration, and may not raise a ceiling: those are the gates, and a rule
  that could loosen its own gate would approve anything. Lowering a
  ceiling tightens a gate, so a rule may lower one; no standing rule may
  raise one. A product that wants more
  writes a principle amendment, not a rule.
- **Two checks, before and after the code.** A draft says what it
  intends; only the diff says what it did. The finish check uses numbers
  the gates already compute, plus the rule's checks. Any reviewer finding
  takes the change out of the rule, since "obvious and small" means the
  reviewer had nothing to say.
- **Mutation decides here, and only here.** `Gatehouse.Mutation` is not a
  gate step, and keeps no per-module score for the base. The rule check
  runs `mix gatehouse.mutate` on a scratch worktree of the base and on the
  diff, groups each run's mutants by module, and compares. A diff of
  tests alone touches no module, so its modules are those the changed
  tests reach (`Gatehouse.Tests.Closure`). The gates stay without
  mutation; a rule is the place a person chose to pay for it.
- **Shadow first.** A new rule cannot have a record. In `shadow` the loop
  sends "would approve under R", and the person's own decision on that
  draft is the measurement. `rules` suggests `on` after `promote_after`
  agreements (default 20) and no disagreement; the person edits the mode.
- **Breakers, per rule, lifted only by a person.** Each is a hold
  (`coding-loop/FR-011`) on the rule, lifted by `resume --rule NAME`.

  | Signal | Why it stops the rule |
  |---|---|
  | the base check fails on a head a merge the rule approved produced | the gates missed something the rule relied on |
  | a change the rule approved is reverted, by a person or the loop | the work was wrong after the fact |
  | a person closes a draft in shadow the rule would approve | the rule is wider than the person |
  | one file changed by more than `churn` (default 3) approved changes in 7 days | two jobs undo each other |
  | rule approvals and verdicts no person has seen exceed `unseen_max` (default 20) | nobody is watching the record |
  | approvals today reach `per_day` | a cap, not a fault; resets the next day |

  Each approval and verdict goes out through `on_wait` when it happens,
  not only in the idle digest, and `seen` marks everything up to its run,
  so "nobody is watching" is a number a person can clear.

- **The plan rule reuses this audit shape, and is built first.** The
  owner's decision of 2026-11-05 made `loop: [plan_approval: :auto]` a
  standing rule a person writes once (`coding-loop/FR-027` in
  `start-a-loop-when-a-change-is-approved`): a plan lands with the
  person's approval of the proposal and specs when the reviewer finds
  nothing. Its landing commit names the rule, the commit that last
  changed `.gatehouse.exs` and its author, the same trailers this draft
  defines for a rule's approval commit. So the trailers and their reader
  are built with FR-027, and this draft, when it is built, reuses them
  instead of defining its own. The plan rule needs no breakers of its
  own: it never approves a proposal or specs, and every plan it lands
  is reviewed again as code (`coding-loop/FR-019`) and as a result
  (`coding-loop/FR-043`).

## Reuse record

- The approve command, the actors and "maintenance draft"
  (`verification/FR-1008`, `FR-1009`, `FR-1011`).
- `.gatehouse.exs` read-only to an agent (`verification/FR-1003`).
- The steward and the digest (`coding-loop/FR-025`).
- The finish and its merge lock (`coding-loop/FR-020`, `FR-032`); the base check
  (`coding-loop/FR-021`).
- `mix gatehouse.mutate --base`, `Gatehouse.Tests.Closure`, the ceiling
  step.

## Risks / Trade-offs

- **Approved work no person read.** That is the trade, stated as the
  Governance section asks: a rule-approved change reaches the base with
  only the gates and the reviewer on it. The hard list keeps it off
  specifications and off every area above `contained`, and the breakers
  turn it off on the first sign it misses.
- **A rule that is too wide in shadow agrees by luck.** Twenty agreements
  on one kind of draft say nothing about another; the report counts
  agreements per rule, and a rule names its paths.
- **Two mutation runs cost time.** Only rules that ask for `mutation` pay
  it, and only for touched modules.

## Enforcement

The cover rule and the finish check are functions over metadata and the
diff, tested per scenario. The approve command refuses a runner without
`--by-rule`; `resume` refuses an agent actor (`coding-loop/FR-011`).

## Deferred

The whole draft, by the owner's simplification review (2026-11-05). A
rule covers only the steward's maintenance drafts (`verification/FR-1011`
shape), the steward is not built, and RESHER, the first consumer, starts
with no rules. Build it when the steward writes maintenance drafts on the
base and a product names its first rule. The urgent part, work that
should not wait on a person, is covered meanwhile by the reviewer
deciding a change request within limits (`coding-loop/FR-035` in
`review-and-land-a-finished-change`).

## Open Questions

None.
