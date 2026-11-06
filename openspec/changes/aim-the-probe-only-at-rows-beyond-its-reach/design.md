## Context

- `LagrangeApp.Probe.foreign_row/2` has three clauses. With accounts it
  copies an organization row into the other organization's tenant and
  an account row with the other account's `user_id`; for the `visitor`
  and `public` scopes it calls the unscoped clause, which copies every
  attribute but `visitor_id`, `inserted_at` and `updated_at`.
- `own_row/2` with accounts seeds through `seed_own/3` for the
  `organization` and `account` scopes only; without accounts it seeds a
  visitor row from the session's `visitor_id`.
- `foreign_ids/3` takes the first row `foreign_row/2` returns for each
  relation whose source attribute a form control names.
- The generator marks a visitor entity that follows the account
  (`LagrangeGen.Plan.with_owners/1`): it carries both `visitor_id` and
  `user_id`, and a sample copy carries `sample_of`
  (`LagrangeGen.Operations`, the sample clauses).

## Decisions

### D1. One list of ownership attributes, cleared or replaced

`foreign_row/2` builds every foreign row from the probe's row through
one function that drops `visitor_id`, `user_id`, `organization_id` and
`sample_of` and then sets the other owner's values: a fresh `visitor_id`
for a visitor row, the other account's `user_id` when the resource has
the attribute and accounts exist, the other organization's tenant for an
organization row. An attribute the resource lacks is skipped. The
unscoped clause keeps its role for applications with no accounts.

### D2. The visitor clause of own_row with accounts

`own_row(%{accounts: _}, resource)` gains the visitor scope: it reads the
signed-in session's `visitor_id`, and when no row carries it, seeds one
with the probe owner's `user_id` when the resource has the attribute.
It reuses `defaults/1`, as the clause without accounts does.

### D3. Readability decides a foreign relation row

`foreign_ids/3` asks `Ash.can?({destination, primary_read}, owner_actor,
tenant: tenant)` with a filter on the candidate's primary key, through
the owner the probe signed in as. A readable candidate is not used; the
probe makes or takes another row of a different owner, up to three, and
reports `relation not probed: every other owner's row is readable` when
none is unreadable.

## Reuse record

- `LagrangeApp.Probe.copied/3` and `seed_own/3`: extended, not replaced.
- `Ash.can?/3` for D3, as the generated screens of
  `derive-screens-from-declarations` decide what an actor may do; no
  probe-side policy reading.
- `LagrangeApp.ProbeFixture` (`packages/lagrange_app/test/support`):
  the fixture application the scenarios run against, extended with two
  resources.
- Considered and not used: `Lagrange.Testing` isolation cases
  (`platform/FR-006`). They prove reads across tenants, not a form's
  write through a page.

## Enforcement

- `platform/FR-221` to `FR-223`:
  `packages/lagrange_app/test/lagrange_app/probe_test.exs` over the
  probe fixture endpoint, asserting on the probe's findings as the
  generated operation test reads them.

## Risks / Trade-offs

- [Up to three extra rows per relation] the probe seeds into the
  fixture or sandbox database it already writes to; each run starts
  from the seeded state.

## Migration Plan

D1 first (it changes no finding for a correct application without
accounts), then D2, then D3. No consumer changes a call.

## Open Questions

None blocking. Q1 and Q2 of the proposal are decided.
