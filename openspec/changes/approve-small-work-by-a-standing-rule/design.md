## Context

The loop starts only approved changes, a person approves every change,
and a steward drafts maintenance with no specification. This change lets
a person approve a class of such drafts once, as a rule, and has the
loop stop that rule when its record turns bad.

## Decisions

- **A rule is a person's approval of a class, not an agent's judgment.**
  Principle X's boundary is that an agent never approves. A rule keeps it:
  a person wrote the rule, the status check refuses an agent's diff of
  it, and each approval names it. The loop applies the rule as it applies
  a gate, mechanically.
- **The hard list is not configurable.** Specifications, contracts and
  the principles are what a person owns; `critical` and `coupled` work is
  where a wrong change costs most; `.gatehouse.exs` and ceilings are the
  gates, and a rule that could loosen its own gate would approve
  anything. A product that wants more writes a principle amendment, not a
  rule.
- **Two checks, before and after the code.** A draft says what it
  intends; only the diff says what it did. The finish check uses numbers
  the gates already compute: paths, lines, files, the mutation score of
  touched modules, the test count, the ceilings, the reviewer's findings.
  Any reviewer finding takes the change out of the rule, since "obvious
  and small" means the reviewer had nothing to say.
- **Shadow first.** A new rule cannot have a record. In `shadow` the loop
  writes "would approve under R" in the digest, and the person's own
  decision on that draft is the measurement. `rules` suggests `on` after
  `promote_after` agreements (default 20) and no disagreement; the person
  edits the mode.
- **Breakers, per rule, resumed only by a person.**

  | Signal | Why it stops the rule |
  |---|---|
  | the base gate fails on a merge the rule approved | the gates missed something the rule relied on |
  | a person reverts a change the rule approved | the person disagreed after the fact |
  | a person closes a draft in shadow the rule would approve | the rule is wider than the person |
  | one file changed by more than `churn` (default 3) approved changes in 7 days | two jobs undo each other |
  | approved changes no person marked seen exceed `unseen_max` (default 20) | nobody is watching the record |
  | approvals today reach `per_day` | a cap, not a fault; resets the next day |

  `mix lagrange.loop seen` marks the digest read, so "nobody is watching"
  is a number, not a guess.

## Reuse record

- The approve command and the status check (`verification/FR-1008`,
  `FR-1009`).
- The steward, the spec reviewer and the digest
  (`coding-loop/FR-025`, `FR-027`).
- The finish and its merge lock (`coding-loop/FR-020`).
- Mutation scores from the product's mutation step; ceilings from
  `gatehouse`'s ceiling step.

## Risks / Trade-offs

- **Approved work no person read.** That is the trade, stated as the
  Governance section asks: a rule-approved change reaches the base with
  only the gates and the reviewer on it. The hard list keeps it off
  specifications and off every area where blast radius is above
  `contained`, and the breakers turn it off on the first sign it misses.
- **A rule that is too wide in shadow agrees by luck.** Twenty agreements
  on one kind of draft say nothing about another; the report counts
  agreements per rule, and a rule names its paths.

## Enforcement

The hard list and the finish check are functions over metadata and the
diff, tested per scenario. The status check refuses an agent's diff of
`approval_rules:`. The resume command refuses an agent actor.

## Open Questions

None.
