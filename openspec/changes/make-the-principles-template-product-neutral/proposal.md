## Why

`packages/gatehouse_openspec/priv/openspec/principles.md` holds the
process principles `gatehouse_openspec` ships with its checks; every
repository that takes the package, each product included, reads it as
binding next to its own `openspec/principles.md`. Three of its mechanism lines name tasks only one product ships
(`mix openspec.ash.sync`, `mix mutants.check`, `mix verify`), one names
a root alias Lagrange has and a product may not (`mix mutate`), and two
name the `pawl` harness. An agent in a product that reads the template
is told to run commands its project does not have.
`mix gatehouse.prompt_names` (`platform/FR-213`) reports those lines.
The owner approved the fix on 2026-11-05.

## What Changes

- **The template names the product's own gates.** Each mechanism line
  names what the product configures (its `mix precommit` steps, the
  `tick_requires:` lines its `.gatehouse.exs` sets), Lagrange's own
  `mix openspec.check` and `mix gatehouse.mutate`, or the agent harness
  in general.
- **A test keeps it so.** It fails when the template names a product or
  a task outside Lagrange's and the product conventions.
- Every file named principles.md is read-only to an agent, so the
  change ships its edit as `person/001-template-principles.patch`, with the
  test and the test's `old_names` row; a person or the orchestrator
  applies it.

## Amendment 2026-11-18 (rules and gates review)

Added, closing rules review F10 (change C10) and the principles half of C5:

- The template and a product's `openspec/principles.md` both bind, and
  today two texts can bind under one numeral. The template says a
  repository uses the free numerals I, II and IV to VII
  (`packages/gatehouse_openspec/priv/openspec/principles.md:3-7`), while
  a product file restates III and VIII to XII, redefines XIII with other
  content and adds XIV to XVI. No check sees it.
- **The template declares the numerals it owns** in one line a check
  reads (`platform/FR-275`). A repository numbers its own principles
  under any other numeral or under its own prefix.
- **`mix gatehouse.openspec.check` refuses a reused numeral**
  (`verification/FR-1321`): a repository heading that carries an owned
  numeral with another title fails, unless an override entry with a
  reason names that numeral.
- **Principle files stay with a person.** Every task that edits the
  shipped template is a `{person: ...}` task with its file under
  `person/`, as task 1.1's patch already was (design D3, D6).
- It deletes the prose rule "under the numerals these leave free (I, II
  and IV to VII)", which no check read, in favour of the declared line
  and the check.
- New dependencies: none.

## Non-Goals

- This repository's own `openspec/principles.md`: it describes Lagrange,
  not a product, and changes through its own amendments.
- New derived-section or harness tooling: the template stops promising
  it, and building it is another change's.
- A product's own principles file: renumbering it or writing its
  override entries is the product's change.
- Rules: a principle keeps the rationale; the rule it states, with its
  enforcement point, is a `declare-every-rule-in-one-registry` entry.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-215` and `platform/FR-275`.
- `verification`: adds `verification/FR-1321`.

## Impact

- `packages/gatehouse_openspec/priv/openspec/principles.md` (by patch).
- `packages/gatehouse_openspec/test/gatehouse/open_spec/principles_template_test.exs`
  (new, by patch).
- `ops/baselines/old_names.tsv`: one row for the test, which lists the
  product names it refuses.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/principle_numerals.ex`
  (new) and its place in `Gatehouse.OpenSpec.checks/0`.
- A product whose principles reuse an owned numeral adds one override
  entry per numeral to its `.gatehouse.exs`, or renumbers.

## Consumers

- Axonn, RESHER and Reelsberry: each reads the template from the
  package, so it gets the neutral text with its next `gatehouse_openspec`.
- `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.check.ex`
  runs the new numeral check in every product.
- Cost: a product that restates or redefines an owned numeral writes one
  override entry with a reason per numeral before its next
  `mix gatehouse.openspec.check` passes.
- Escape hatch: the override entry; or the product moves its own
  principles to free numerals or its own prefix.
