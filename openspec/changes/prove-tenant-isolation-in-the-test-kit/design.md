## Decisions

- **Derive from declarations.** Resources and actions come from
  `Ash.Domain.Info` and `Ash.Resource.Info`, and the isolation declaration
  from `Lagrange.Resource.Info`, so a new resource is covered with no edit.
- **Seed through the product's own create actions** with generated input
  (`Ash.Generator`), falling back to a skip list.

## Reuse record

- `Ash.Generator`, `LagrangeTestKit.DataCase`, the `TenantIsolation`
  declaration.

## Enforcement

Tests keyed `testing/FR-296/S1`, `S2` over a fixture domain with one
correctly isolated resource and one whose read loses the tenant.

## Risks / Trade-offs

- **Slow over many resources.** Mitigation: one sandbox transaction per
  resource; it runs in the product's normal suite.
