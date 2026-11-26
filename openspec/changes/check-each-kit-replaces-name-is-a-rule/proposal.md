## Why

`read-the-kit-hygiene-rows-from-lagrange-gen` makes a surface row's `replaces:` an edge that puts a hygiene rule on the kit's surface (`ops/lib/kit_surface.ex:266` on lane/kitfin-1125). Nothing checks that a `replaces:` name is a rule. Of the 23 names the kit's surface rows list, 12 match none of the 15 rows of `LagrangeGen.TestHygiene` (design, Evidence), for example `replaces: [:shared_mode, :hand_tree]` (`packages/lagrange_test_kit/lib/lagrange_test_kit.ex:32`). That change's own design lists them as an open question and recommends a later change (`openspec/changes/read-the-kit-hygiene-rows-from-lagrange-gen/design.md:110`).

A misspelled or renamed rule in `replaces:` passes silently today, and once that change lands, a rule renamed in `LagrangeGen.TestHygiene` drops off the surface edge with no finding. The README table (`ops/lib/kit_surface.ex:78`) then tells a product that an entry replaces a rule that does not exist.

## What Changes

- The `package_surface` step fails on a `replaces:` name that is no hygiene rule's name, naming the entry and the name (`testing/FR-1537`).
- Each of the 12 stale names is renamed to the rule it meant or dropped; a name that stands for practice prose and no rule moves to the row's `practice` text.

## Non-Goals

- New hygiene rules for the dropped names.
- The rules' matchers, `instead` or `hint` text.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-kit`: `testing/FR-1537` added.

## Impact

- `ops/lib/kit_surface.ex` and `ops/test/kit_surface_rows_test.exs`.
- `LagrangeTestKit`'s `@surface` and each package's `Lagrange.TestKit.Test` rows; the kit's README table.
