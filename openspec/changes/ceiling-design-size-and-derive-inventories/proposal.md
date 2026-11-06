## Why

Lagrange measures the size of living specs and agent docs. It does not
measure a change's `design.md`.

- `Gatehouse.OpenSpec.SpecBytes` reads only living `spec.md` files
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/spec_bytes.ex:2`).
- `Gatehouse.DocRules` adds byte rows for the `docs:` paths
  (`packages/gatehouse/lib/gatehouse/doc_rules.ex:11`). Those paths also
  get the rule-paragraph check, which a design does not need.

Designs grow without a bound. RESHER has 78 open `design.md` files,
7,499,802 bytes in total. The median is 96,880 bytes, and 34 of them are
over 100 KB. 1,938,465 of those bytes (26%) are table rows. Many rows
restate resources, attributes and actions that the DSL and `contract.yaml`
already hold. In Lagrange's open changes the median design is 1,876 bytes
and the largest is 38,662.

Lagrange already generates tables from source between markers:
`Gatehouse.Table` writes the gate table (`table.ex:3`), and
`Gatehouse.Codemap` writes the codemap (`testing/FR-301`). Nothing lets a
design use the same mechanism for an inventory.

Depends on: `stop-the-gates-reporting-green`, for the `warned` outcome a
design over its limit ends with.

## What Changes

- `gatehouse_openspec`'s `bytes:` step also reads each open change's
  `design.md` against a `design_bytes:` limit. It reports and never fails,
  as `testing/FR-059` requires. One limit covers every design, because a
  design's file goes away when its change is archived.
  `mix gatehouse_openspec.install` writes `design_bytes: 49_152` (48 KB), a quarter
  above Lagrange's largest open design, so the first new design does not
  overflow a limit set at today's measure.

## Non-Goals

- A failing ceiling. Living spec bytes stay report-only under
  `testing/FR-059`, and `specify-the-core-before-more-tooling` keeps them
  so (`testing/FR-932`) while freezing the tooling specs by requirement
  count. A design is a working file, so its limit stays a report too.
- Deciding which inventories a product derives. The product chooses its
  sources.
- Trimming a product's existing designs. That is the product's own change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-994` (design bytes reported).

## Impact

- `packages/gatehouse_openspec`: `SpecBytes` gains designs.
- Products: a product with no `design_bytes:` setting sees nothing new.

## Consumers

- RESHER: `openspec/changes/*/design.md`, whose size is reported against
  the limit.
- axonn: `apps/axonn/dev/mix_tasks/openspec.ash.sync.ex` already fills
  `ash-derived` regions in its living specs, where the inventories belong.

Cost: one setting.
Escape hatch: without `design_bytes:`, nothing runs.
