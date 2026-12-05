## Context

See proposal.md, Why.

## Evidence

- `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/matrix.ex:149`: a read cell asks `Ash.can?({resource, action})`, with no row.
- `matrix.ex:206`: a call is refused only on `:forbidden`, `:not_found` or `:refused`; a filtered read returns `{:ok, []}`.
- `packages/lagrange_resource/test/lagrange/examples/matrix_test.exs`: the fixtures' read policy is `expr(tenant_id == ^actor(:company_id))`, and every read row of the test's matrix is `allow` for every kind, a filtered-out kind included.

## Decisions

### D1. Decide a read by the base row

Seed the base row (`Generated.values/2` given) in the cell's tenant; `Ash.can?` with `data: [row]`, then read with a filter on the row's primary key. Visible is `allow`. Rejected: counting rows, because another cell's rows share the table.

## Risks / Trade-offs

- [One more seeded row per read cell.] The matrix already seeds one per write cell.
