## Why

`Lagrange.Deliverables` (`agents/FR-489`, specified in axonn's
`openspec/specs/agents-runs/spec.md` and graded by axonn's
`apps/axonn/test/promoted/deliver_run_results/deliverables_test.exs`;
Lagrange has no test of it) is the one product DSL written
with hand-rolled macros (`deliverables.ex`, `import ... only: [flow: 2]`).
Every other product DSL is Spark: `Lagrange.Product`,
`Lagrange.Engine.Flow` and `LagrangeAdminWeb.ProductAdmin`. A
hand-rolled DSL has no compile-time verifier, no `Info` module and no docs
generation. Its `verify!/3` runs only when called.

Depends on: none.

## What Changes

- `Lagrange.Deliverables` becomes a Spark DSL with the same `deliverables`,
  `flow` and `deliver` syntax.
- Placeholder and type checks become a verifier, so they run at compile
  time.
- `deliverables/0` keeps its return shape.

## Non-Goals

- A new syntax, or new placeholders.

## Capabilities

### New Capabilities

- `agents`: the product-facing agent declarations the engine reads,
  seeded with `agents/FR-489` moved from axonn unchanged.

### Modified Capabilities

None. `agents/FR-489` is unchanged, and its tests grade the move: axonn's
promoted test and Reelsberry's `test/reelsberry/deliverables_test.exs`, run
against a pin that carries this change.

## Impact

One engine module and a new Lagrange test of it. Reelsberry's
`deliverables/declared.ex` keeps its source.

## Consumers

- Reelsberry: `apps/reelsberry/lib/reelsberry/deliverables/declared.ex`.
- axonn: `test/promoted/deliver_run_results/deliverables_test.exs`.

Cost: one Spark extension. Escape hatch: none needed, the syntax is
unchanged.

## Open Questions

Resolved by the user, 2026-10-29, taking the recommended option:

- `agents/FR-489` moves into Lagrange's `agents` spec under the same id: a
  Lagrange change adds it and an axonn change removes it, both archived in
  the same pin bump. A framework requirement lives with the code that
  implements it.
