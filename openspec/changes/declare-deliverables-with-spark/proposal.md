## Why

`Lagrange.Deliverables` (`agents/FR-489`) is the one product DSL written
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

None.

### Modified Capabilities

None. `agents/FR-489` is unchanged, and its tests grade the move.

## Impact

One engine module and its tests. Reelsberry's
`deliverables/declared.ex` keeps its source.

## Consumers

- Reelsberry: `apps/reelsberry/lib/reelsberry/deliverables/declared.ex`.
- axonn: `test/promoted/deliver_run_results/deliverables_test.exs`.

Cost: one Spark extension. Escape hatch: none needed, the syntax is
unchanged.
