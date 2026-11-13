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

## Non-Goals

- This repository's own `openspec/principles.md`: it describes Lagrange,
  not a product, and changes through its own amendments.
- New derived-section or harness tooling: the template stops promising
  it, and building it is another change's.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-215`.

## Impact

- `packages/gatehouse_openspec/priv/openspec/principles.md` (by patch).
- `packages/gatehouse_openspec/test/gatehouse/open_spec/principles_template_test.exs`
  (new, by patch).
- `ops/baselines/old_names.tsv`: one row for the test, which lists the
  product names it refuses.

## Consumers

- Axonn, RESHER and Reelsberry: each reads the template from the
  package, so it gets the neutral text with its next `gatehouse_openspec`.
