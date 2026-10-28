## Context

`Ops.ContextBrief` reads `ops/contexts.exs`, Ash domains through
`Ash.Domain.Info`, spec text under `openspec/specs`, and `Ops.Gates`
steps with their scopes. Only the paths and the gate module are axonn's.

## Decisions

- **Gatehouse owns it.** Gatehouse already reads the contexts file
  (`Gatehouse.Graph`) and owns the gate steps, and every product depends on
  it. Lagrange's packages do not know a product's layout.
- **Settings, not arguments.** `brief: [contexts:, trees:, tests:]` in
  `.gatehouse.exs`, so the command an agent types stays one word long.

## Reuse record

- `Ops.ContextBrief` moves; its tests move with it.
- `Gatehouse.Steps` for the gate list, `Gatehouse.Config` for the section.

## Enforcement

Tests keyed `verification/FR-047/S1` to `S4` run against a fixture product.

## Risks / Trade-offs

- **Ash domains need the product compiled.** The task runs `compile`
  first, as the axonn task does.
