## Context

`Gatehouse.Graph.References.tiers/1` already computes each module's tier
from source. The axonn count was measured by resolving every
`Lagrange.*` alias in its `.ex` and `.exs` files, excluding
`priv/app_release` and `vendor/`, against the 729 internal modules.

## Decisions

- **A ratchet, not a block.** Blocking would fail axonn on 142 modules on
  the first day. The product rule says to tolerate and record.
- **Tests count too.** `Engine.Test.Case` shows that test-only names break
  products just as hard.

## Reuse record

- `References.tiers/1`, `defined/1` and `walk/2` are reused.
- The ceiling-file pattern from `undescribed-actions.ceiling` is reused.

## Enforcement

The tests keyed `testing/FR-293/S1` and `S2` run against a fixture product.

## Risks / Trade-offs

- **Alias resolution misses `alias Lagrange.X, as: Y` uses.** Mitigation:
  use `References.walk/2` with the `Lagrange`
  namespace, which resolves aliases for the graph gate.
