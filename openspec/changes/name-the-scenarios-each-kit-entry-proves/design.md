## Context

`Ops.KitSurface` builds the kit README's surface table from the
`@surface` rows of `LagrangeTestKit` and checks that the committed table
equals the generated one (`testing/FR-055`). Each row names an example
file under `test/examples/`. `Gatehouse.OpenSpec.ScenarioLinks` reads a
test's key through `Gatehouse.Tests.SuiteChecks.tests/2` and the
`tests: [key_tags:]` setting (`verification/FR-999`).

## Decisions

### D1. The column is generated from the example's keys

Each row's `Proves` cell lists, sorted and once each, every key of the
row's example tests that has the shape of a scenario or requirement id,
read with `Gatehouse.Tests.SuiteChecks.tests/2` and the root's key tags,
so a key a suffix extends (`testing/FR-296/S1/a-case`) gives its
scenario id. An example with no such key gives `none`. Alternative: a
`proves:` field in each `@surface` row. Rejected: a second statement of
what the example's tags already say, which can drift from them.

### D2. A stale cell fails with the stale table

The check already fails when the README table differs from the
generated one; the column is part of that table, so a stale cell fails
the same way and names the entry. No new step.

## Evidence

- `packages/lagrange_test_kit/README.md:61`: the
  `assert_isolated/2` row names its example and no id.
- `packages/lagrange_test_kit/test/examples/tenant_isolation_test.exs:8`:
  that example is keyed by `testing/FR-296/S1`.
- `ops/lib/kit_surface.ex:72`: the table's header has four columns and
  is generated from the rows.
- `resher@2db917e64013:openspec/changes/207-move-tests-onto-lagrange-test-kit/tasks.md:30`:
  RESHER moves 34 isolation calls onto `assert_isolated/2`.

## Risks / Trade-offs

- [An example keyed by an id that proves less than the entry does] ->
  the cell states what the example keys; review of the example decides
  whether the key is honest.
