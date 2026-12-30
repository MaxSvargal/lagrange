## Why

RESHER main went red on 2026-12-02 because the derived-example kit could not build the generated input of some cells of its inventory domain, and the RESHER fix had to skip them with reasons. The kit has three gaps:

1. An update action that restores a version (an argument `version_id`) gets a random uuid from the draw (`Generated.values/3`, `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex:176`). No version of the seeded row has that id, so the action always refuses "version not found" and its generated base can never pass.
2. The kit seeds a parent row for every `belongs_to` whose attribute the action accepts, optional ones included (`parents/2`, `examples/generated.ex:315`, merged into the input by `references/2`, `examples/generated.ex:300`). The drawn parent is unrelated to the row, so a product validation such as "the parent bin is at the same warehouse" refuses the generated create or move as invalid.
3. `Generator.unique/2` (`packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generator.ex:184`) appends `-n` to every binary identity value, a uuid key such as `warehouse_id` included, which yields an invalid uuid.

## Evidence

- RESHER commit `0327ec187` ("Skip the cells the kit cannot build and allow filtered reads", 2026-12-03) skips `{Warehouse, :restore_version}` and `{StorageBin, :restore_version}` in the domain suite and the matrix of `test/resher/inventory/derived_test.exs` (lines 16-22, 443-445), and replaces the generated cells of `Warehouse.create`, `Warehouse.update`, `StorageBin.create` and `StorageBin.move` with written examples (lines 406-439) because "the kit seeds a row for every reference the action accepts, optional ones included".
- RESHER `StorageBin` declares the identity `[:tenant_id, :warehouse_id, :full_code]`, so `unique/2` turns its `warehouse_id` into an invalid uuid.
- Red on the base of this change: `test/lagrange/examples/derived_inputs_test.exs` fails each of its four scenarios (`{:invalid, :version_id}`; a `:parent` given and a `parent_id` input on `create` and `move`; `store_id` with a `-1` suffix).

## What Changes

- **`verification/FR-9159`: the generated base of an update action with a `version_id` argument, on a resource with a version history, updates the seeded row once and passes the id of the version that update wrote.**
- **`verification/FR-9160`: the generated base seeds a parent and names it in the input only for a reference the action requires; an optional reference stays unset.**
- **`verification/FR-9161`: a row made unique keeps its uuid identity keys whole; only string identity values get the suffix.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: verification/FR-9159, verification/FR-9160, verification/FR-9161 (added).

## Non-Goals

- The derived `missing_row` example of a restore action. A product that checks the version before it looks the row up refuses with `{:invalid, :version_id}`, not `:not_found`; a consumer keeps a skip or a written example for that example until a follow-up draft settles it.
- Version histories other than the AshPaperTrail shape (a `has_many` whose destination attribute is `version_source_id`). Lagrange does not depend on AshPaperTrail; the kit reads the shape.

## Metric

- RESHER `test/resher/inventory/derived_test.exs` at `0327ec187`: 2 domain-suite skips, 2 matrix skips and 13 written matrix cells stand in for cells the kit cannot build. Target after the next pin raise: the 4 skips of `restore_version` keep only the `missing_row` example out, and the 13 written cells become generated cells.

## Impact

- `lagrange_resource`: `Lagrange.Examples.Generated` (`values/3`, `given/2`, `references/2`), `Lagrange.Examples.Given` (`seed_given/4`, `versions/1`), `Lagrange.Examples.Derive` and `Lagrange.Examples.Generator.unique/2`.
- `test/lagrange/examples/derived_inputs_test.exs`: the tests of this change.
- `test/lagrange/examples/another_tenant_reference_test.exs`: its fixture change no longer assumes the optional `work_schedule_id` is set on the base.

## Consumers

- Lagrange: the domain suites `packages/lagrange_billing/test/lagrange/billing/derived_examples_test.exs`, `packages/lagrange_hosting/test/lagrange/hosting/domain_test.exs`, `packages/lagrange_kernel/test/lagrange/examples/kernel_domains_test.exs` and `packages/lagrange_engine/test/lagrange/verification/generated_base_test.exs` build their generated bases through the same kit; an optional reference they accept is no longer seeded.
- RESHER: `test/resher/inventory/derived_test.exs` (`0327ec187`) can drop its written cells and narrow its `restore_version` skips after it raises the Lagrange pin.

Cost: a generated base that used to name an optional parent now leaves it unset; a product that relied on that seeded parent sees the base run without it.
Escape hatch: a written example or `skip:` with a reason takes the cell out, as before.
