## Context

See proposal.md - Why. The template's lines and their replacements:

| Line | Was | Becomes |
| --- | --- | --- |
| 44 | `mix openspec.ash.sync --check` in `mix precommit`; `pawl hook derived-zone` | a derived-section check among the product's `mix precommit` steps; the agent harness |
| 427 | `mix openspec.ash.sync --check`, in `mix precommit` | the product's derived-section check, in `mix precommit` |
| 458 | the runner's rejection -- `pawl` | the agent harness's rejection |
| 469 | `mix mutants.check` in `mix verify`; `mix mutate` | `mix openspec.check` with the product's `tick_requires:`; `mix gatehouse.mutate` |

## Decisions

### D1. Name what the product configures, not a product's tool

Where a product may or may not have a mechanism (a derived-section
check, a harness hook), the template says what the mechanism does and
that the product lists it, so the sentence stays true in a product that
has none yet: the clause is then review-enforced. Where Lagrange ships
the tool (`mix openspec.check` reads `tick_requires:`;
`mix gatehouse.mutate`), the template names it. Alternative: delete the
mechanism lines. Rejected: they tell the reader how the rule is held.

### D2. A closed list in the test

The test lists the tasks the template may name instead of resolving
them against the workspace, so adding a task to the template is a
deliberate edit of the test. `mix gatehouse.prompt_names` resolves
names generally; this test pins the one template every product copies.

### D3. A patch, not an edit

The protected-paths hook refuses an agent's write to any file named
principles.md. The patch carries the template edit, the test that would
fail without it, and the test's `old_names` row together, so applying
it leaves the gates green.

## Risks / Trade-offs

- [A product's agent followed the old command names] → Those commands
  stay the product's; the template now points at the product's own gate
  list, which names them where the product ships them.
