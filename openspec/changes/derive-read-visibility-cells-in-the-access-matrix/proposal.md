## Why

The access matrix of `verification/FR-1234` decides a read cell by `Ash.can?({resource, action}, actor)` and a real call that counts as refused only on a forbidden error (`packages/lagrange_resource/test_kit/lagrange/test_kit/examples/matrix.ex:149`, `matrix.ex:206`). A read policy is usually a filter: an actor it shuts out gets an empty list, not a forbidden error. So every read cell reads `allow`, a viewer who suddenly sees another role's rows changes no row of the matrix, and the pin that catches a loosened write policy catches nothing for reads.

## What Changes

- A read cell is decided by visibility: the cell seeds the action's base row in its tenant, and reads it as the cell's actor. `allow` when the row comes back, `refuse` when the read is forbidden or the row is filtered out (verification/FR-1402).
- `Ash.can?` and the real call must still agree: a `can?` true with the row filtered out fails naming both.

## Non-Goals

- Field-level visibility; a read cell is about the row.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds verification/FR-1402.

## Impact

- `lagrange_resource`: `Lagrange.Examples.Matrix`'s read cells; existing `access.matrix` files change their read rows on the next write.

## Consumers

- RESHER: `test/resher/catalog/tenant_isolation_test.exs` (and its inventory sibling at `resher@2db917e6:test/resher/inventory/tenant_isolation_test.exs`) checks by hand which rows each company sees; change `190-derive-tests-from-declarations` would pin it in the matrix.
- Lagrange: `packages/lagrange_kernel/test/lagrange/examples/kernel_domains_test.exs` runs the matrix over the tenancy domain, whose reads are filters.

Cost: one cell kind in one module.
Escape hatch: `written:` overrides a cell; `skip:` drops an action.
