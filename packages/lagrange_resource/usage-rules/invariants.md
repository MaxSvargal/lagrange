# Invariants

`Lagrange.Resource.Invariants` declares a business rule the rows of a
resource keep: it is checked in the transaction that could break it, refused
or reported by the tenant's setting, and reconciled every night.

```elixir
use Ash.Resource,
  extensions: [Lagrange.Resource, Lagrange.Resource.Invariants]

invariants do
  invariant :never_overdrawn,
    holds: expr(credits_left >= 0),
    after: [:draw],
    enforce: {MyApp.Settings, :overdraft},
    explain: "This grant has no credits left."
end
```

- Write it with keywords: `after` is a reserved word inside a `do` block.
- `holds` is an Ash expression over `on`, this resource unless named. A row
  is broken when it is false; a row where it is null holds.
- `after` lists the creates, updates and destroys of this resource that can
  break it. After one, only the rows it touched are read: the action's own
  record, or the primary keys `keys: {Module, :fun}` answers for
  `fun(result, changeset)`. Return only the keys the action made worse when
  an old shortfall must not refuse new work. A map per key where the primary
  key has several fields.
- `on:` another resource needs `keys:`.
- `enforce` is `:refuse` (the action returns the `explain` text and is rolled
  back), `:report` (the action commits and the sink gets one issue per broken
  row), `:off` (nothing is read), or a `{Module, :fun}` called as
  `fun(tenant, invariant)` on every check.
- `scan:` names a `Lagrange.Resource.Invariants.Scan` for a condition over a
  history, called with the touched keys and, in reconciliation, with `:all`.
- A contract on one result is `ensures` (`lagrange_resource:verification`),
  which never stops an action. A rule one row always holds is an
  `ash_postgres` check constraint.

## The sink

```elixir
config :lagrange_resource, Lagrange.Resource.Invariants, sink: MyApp.InvariantIssues
```

- It implements `Lagrange.Resource.Invariants.Sink`: `report/1` takes a
  `Lagrange.Resource.Invariants.Issue`, after the transaction. Keep one open
  issue per `{issue.invariant, issue.key}`; a report repeats it.
- A product with an invariant that can report and no sink does not boot.
- `Lagrange.Resource.Invariants.Reconcile.run/2` reads one resource in one
  tenant. The kernel runs it nightly on the `:maintenance` queue.
