# lagrange_resource

The Ash resource kernel of a Lagrange platform:

- `Lagrange.Resource`: the `tenant_isolation` and `tenant_content`
  declarations, checked at compile time, and the `StateGuard` verifier.
- `Lagrange.Scope`: the tenant scope every tenant-scoped call carries, and
  its policy checks (`OwnsParent`, `Granted`).
- `Lagrange.Resource.Changes.RequireState`: a state transition that loses a
  race fails instead of overwriting.
- `Lagrange.Resource.OperatorAccess`: the admin and operator bypasses, with
  step-up for sensitive actions.
- `Lagrange.Resource.Verification`: declared outcomes and postconditions,
  checked at run time by `Lagrange.Verification.Runtime`.
- `Lagrange.Resource.PlatformRepo`: the fragment that supplies the repo.
- `Lagrange.Resource.Effects`: an action's side effects, declared on the
  resource and run from the outbox after the commit, with
  `Lagrange.Resource.Effects.Testing` for tests.
- The `observability` section (`Lagrange.Resource.Objectives`): objectives,
  funnel steps and run edits, with `Lagrange.Resource.Span` and
  `Lagrange.Resource.Feed`.

The checks declare and verify. `Lagrange.Resource` itself injects nothing;
isolation is adopted by naming `Lagrange.Resource.TenantOwned`. See the
usage rules for how to adopt each.

## License

MIT. See `LICENSE`.
