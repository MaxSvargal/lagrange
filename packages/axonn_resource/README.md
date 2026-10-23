# axonn_resource

The Ash resource kernel of an Axonn platform:

- `Axonn.Resource`: the `tenant_isolation` and `tenant_content`
  declarations, checked at compile time, and the `StateGuard` verifier.
- `Axonn.Scope`: the tenant scope every tenant-scoped call carries, and
  its policy checks (`OwnsParent`, `Granted`).
- `Axonn.Resource.Changes.RequireState`: a state transition that loses a
  race fails instead of overwriting.
- `Axonn.Resource.OperatorAccess`: the admin and operator bypasses, with
  step-up for sensitive actions.
- `Axonn.Resource.Verification`: declared outcomes and postconditions,
  checked at run time by `Axonn.Verification.Runtime`.
- `Axonn.Resource.PlatformRepo`: the fragment that supplies the repo.
- `Axonn.Resource.Effects`: an action's side effects, declared on the
  resource and run from the outbox after the commit, with
  `Axonn.Resource.Effects.Testing` for tests.
- The `observability` section (`Axonn.Resource.Objectives`): objectives,
  funnel steps and run edits, with `Axonn.Resource.Span` and
  `Axonn.Resource.Feed`.

The checks declare and verify. `Axonn.Resource` itself injects nothing;
isolation is adopted by naming `Axonn.Resource.TenantOwned`. See the
usage rules for how to adopt each.

## License

MIT. See `LICENSE`.
