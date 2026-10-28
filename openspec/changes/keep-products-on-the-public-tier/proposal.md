## Why

The framework marks 729 modules `@moduledoc false` or `tier: :internal`
(`gatehouse/graph/references.ex:185-191`), 81 `tier: :extension` and 2
`tier: :public`. Tiers are checked only inside a repo: axonn's
`ops/lib/layers.ex:107-127` reads them for its own contexts.

Nothing checks a product's references into the framework. axonn names 142
internal framework modules, from 422 file references. The top ones are:

- `ModelAccess.Cli.Args` (26);
- `Engine.Test.Case` (21);
- `ModelAccess.Consumption` (20);
- `Engine.Port.Live` (19).

Reelsberry names one, `Engine.Test.Case`. Each such reference is an
unannounced break waiting for the next pin.

Depends on: `publish-the-pipeline-test-case` (it publishes the most-named
test module).

## What Changes

- A `gatehouse.tier` check lists a product's references to framework
  modules that are neither public nor extension tier, by module and file.
- The check compares the count with a ceiling file the product commits. It
  fails when the count rises, and prints the new ceiling when it falls, as
  `undescribed-actions.ceiling` does.
- A framework module that products need moves to `tier: :extension` or
  `:public` and gets a snapshot row, which is the normal API route.

## Non-Goals

- Blocking existing references. The ceiling starts at today's count.
- Boundary across repos. Boundary works per application, and the tier
  check covers the cross-repo edge.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-293`, a ratchet on product references to
  internal framework modules.

## Impact

One gatehouse task. Products add one ceiling file and a gate step.

## Consumers

- axonn: ceiling 142 (`ratchet-internal-framework-references`).
- Reelsberry: ceiling 1, falling to 0 after the test-case change; it adopts the
  ceiling in `register-the-product`.

Cost: one mix task. Escape hatch: raise the ceiling in the product's diff,
which a reviewer sees.
