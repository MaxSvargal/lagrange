Deferred: a rule covers only steward maintenance drafts, the steward is unbuilt, and RESHER has no rules to write. Build it when the steward drafts maintenance on the base and a product asks for its first rule.

## Why

Under the amended Principle X a person approves every change
(`keep-people-on-the-specs-and-agents-on-the-code`), and the steward
writes maintenance drafts when the loop is idle
(`start-a-loop-when-a-change-is-approved`). RESHER's owner asked on
2026-11-05 why every one: a dependency patch, a test that kills a
surviving mutant, or dead code the tools found has no specification to
judge, and a person approving it one by one reads only a summary. What
the owner wants is to know when to stop approving automatically.

So the open questions are which work may be approved without a person,
who decides that, and what numbers turn it off.

## What Changes

- **A standing approval rule.** A person writes rules in `.gatehouse.exs`
  under `openspec: [approval_rules:]`: which paths a change may touch, its
  size, the checks its diff must pass, a daily cap, and a mode, `shadow`
  or `on`. The runner approves a draft a rule covers, and the approval
  commit's trailers name the rule and the person who last changed it.
  An agent never approves, and `.gatehouse.exs` is read-only to an agent
  (`verification/FR-1003`).
- **Only maintenance drafts.** A rule covers only the maintenance shape of
  `verification/FR-1011`: proposal and tasks, no specs, no contract,
  `contained`. Everything else is a person's, always.
- **The diff is judged again at the finish.** A rule covers a draft before
  any code exists, so before the merge the loop checks the real diff:
  paths, size, no principles, `.gatehouse.exs`, migration or ceiling, and
  the rule's checks (test count, per-module mutation score). This takes
  the place of a spec review, which a maintenance draft does not get. A
  diff that fails waits for a person.
- **A rule earns its mode.** In `shadow` the loop only says it would
  approve, and the person's own approval or close counts as agreement or
  disagreement. The rules report says when a rule has enough agreements
  to turn on; a person turns it on.
- **Numbers stop a rule.** The loop holds a rule on: a red base after a
  change it approved, a revert of such a change, a disagreement in
  shadow, one file changed too often by approved changes, or too many
  rule approvals no person has seen. Only a person resumes it.

## Non-Goals

- Approving a change to a specification, a contract or the principles by
  rule.
- Reverting a red base by itself. The owner's simplification review
  (2026-11-05) cut it; a red base after a rule-approved change holds the
  rule (`coding-loop/FR-029`) and waits for a person.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: modifies `verification/FR-1008`; adds
  `verification/FR-1108` and `verification/FR-1109`.
- `coding-loop`: modifies `coding-loop/FR-018`; adds `coding-loop/FR-028`
  and `coding-loop/FR-029`.

## Impact

- `packages/gatehouse_openspec`: `approval_rules:` in the `openspec:`
  defaults, `approve --by-rule`, `mix gatehouse.openspec.rule check`.
- `packages/gatehouse`: none; the check calls `mix gatehouse.mutate` twice.
- `packages/lagrange_loop`: approval by rule in the watch, the check at
  the finish, the breakers, `rules` and `seen` commands.

## Consumers

- RESHER: starts with no rules, then adds `shadow` rules for dependency
  patches, mutant-killing tests and dead code. Cost: none until a rule
  exists. Escape hatch: delete the rules.
- axonn, Reelsberry. Cost: none until they adopt the loop.

## Evidence

- 2026-11-12: RESHER change 151 stopped on an SCR for accounts and tenancy, both provided by the platform. `grow-a-contract-by-rule` adds a `covers: scr` kind to this rule table, which is the first product request for a rule that the Deferred note above waits for.
