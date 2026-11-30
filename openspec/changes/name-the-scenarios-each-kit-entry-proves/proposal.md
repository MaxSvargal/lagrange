## Why

`prove-a-products-scenario-by-a-platform-test` (`verification/FR-1006`)
lets a product count a platform scenario as the proof of its own: a row
in its `coverage:` map names the product scenario and the platform id.
The product then has to find which platform id a kit entry proves, and
the kit does not say. Its README surface table
(`packages/lagrange_test_kit/README.md:61`) names an entry, its practice,
the hygiene rules it replaces and its example, but no id. The example
itself holds the id: `TenantIsolation.assert_isolated/2`'s example is
keyed by `testing/FR-296/S1`
(`packages/lagrange_test_kit/test/examples/tenant_isolation_test.exs:8`).
The table is generated (`ops/lib/kit_surface.ex:72`), so the id can be
generated with it.

RESHER's move onto the kit replaces its own isolation helper, nine files
and 34 calls, with `assert_isolated/2`
(`resher@2db917e64013:openspec/changes/207-move-tests-onto-lagrange-test-kit/tasks.md:30`).
After the move its isolation scenarios are proven by the kit; to say so
in its coverage map it needs the kit's ids.

## What Changes

- The kit README's surface table gains a `Proves` column: the scenario
  and requirement ids that the keys of each entry's example tests name,
  written by `Ops.KitSurface.write_kit_readme/1` with the rest of the
  table.
- The kit surface check (`testing/FR-055`) fails when a `Proves` cell
  differs from what the example's keys give, as it fails a stale table
  today.

## Non-Goals

- Writing a product's coverage rows. The product decides which of its
  scenarios a kit entry proves.
- Keying the examples anew. Each cell reads the keys the example has.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-kit`: adds `test-kit/FR-003` (the surface table names the ids
  each entry's example proves).

## Impact

`ops/lib/kit_surface.ex` (the table and its check) and the generated
table in `packages/lagrange_test_kit/README.md`. No package code changes.

## Consumers

- RESHER: reads `packages/lagrange_test_kit/README.md` to write coverage
  rows for its isolation scenarios after 207 task 4.1, at
  `resher@2db917e64013:openspec/changes/207-move-tests-onto-lagrange-test-kit/tasks.md:30`.
  - Cost: one more column in a generated table.
  - Escape hatch: a product reads the example's tags by hand, as today.
- Axonn: takes the kit with the pin bump that
  `give-the-test-kits-engine-and-hosting-builders` task 4.1 names, and
  maps its own tenant scenarios the same way.
