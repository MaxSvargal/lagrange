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
  under `approval_rules:`: which paths a change may touch, its size, the
  checks its diff must pass, a daily cap, and a mode, `shadow` or `on`.
  The loop approves a draft a rule covers, and the approval commit names
  the rule and the commit that last changed it, so every approval traces
  to a person.
- **What no rule covers, whatever it says.** A draft with a `specs/`
  folder or a contract, any radius other than `contained`, and a diff
  touching the principles, `.gatehouse.exs`, migrations, or raising a
  ceiling. These are a person's, always.
- **The diff is judged again at the finish.** A rule covers a draft before
  any code exists, so before the merge the loop checks the real diff
  against the rule: paths, size, mutation score and test count not lower,
  ceilings not raised, no reviewer finding. A diff that fails waits for a
  person's approval.
- **A rule earns its mode.** In `shadow` the loop only says it would
  approve, and the person's own approval or close counts as agreement or
  disagreement. The rules report says when a rule has enough agreements
  to turn on; a person turns it on.
- **Numbers stop a rule.** The loop pauses a rule on: a red base after a
  change it approved, a revert of such a change, a disagreement in
  shadow, one file changed too often by approved changes, or too many
  approved changes no person has looked at. Only a person resumes it.

## Non-Goals

- Approving a change to a specification, a contract or the principles by
  rule.
- A rule an agent writes or edits: the status check refuses an agent's
  diff of `approval_rules:`.
- Reverting automatically on a red base: the loop pauses and asks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1013` and `verification/FR-1014`.
- `coding-loop`: adds `coding-loop/FR-028` and `coding-loop/FR-029`.

## Impact

- `packages/gatehouse_openspec`: the rule format, the rule check in the
  approve command and the status check.
- `packages/lagrange_loop`: approval by rule in the watch, the check at
  the finish, the breakers, `rules` and `seen` commands.
- Principle X's amended text names standing rules
  (`keep-people-on-the-specs-and-agents-on-the-code`, `principle-x.patch`).

## Consumers

- RESHER: starts with no rules, then adds `shadow` rules for dependency
  patches, mutant-killing tests and dead code. Cost: none until a rule
  exists. Escape hatch: delete the rules.
- axonn, Reelsberry. Cost: none until they adopt the loop.
