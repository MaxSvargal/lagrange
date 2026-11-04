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
- Bytes inside a generated region do not count toward the limit.
- A design may hold `<!-- inventory:start source=<name> -->` regions.
  `mix gatehouse.openspec.inventory` fills each region from a source module
  the product names, and `--check` reports a region that is out of date.
- The obligation lock and the rule check already skip generated regions.
  `inventory` joins `gates` and `ash-derived` in their region pattern.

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

- `verification`: adds `verification/FR-994` (design bytes reported),
  `verification/FR-995` (generated regions do not count) and
  `verification/FR-996` (inventory regions are generated and checked).

## Impact

- `packages/gatehouse_openspec`: `SpecBytes` gains designs, and one new task
  and a source behaviour are added.
- `packages/gatehouse`: `DocRules` adds `inventory` to its region pattern.
- Products: a product with no `design_bytes:` setting sees nothing new.

## Consumers

- RESHER: `openspec/changes/*/design.md`, whose resource and action tables
  become inventory regions filled from its Ash domains.
- axonn: `apps/axonn/dev/mix_tasks/openspec.ash.sync.ex` already fills
  `ash-derived` regions. It can register its renderer as an inventory
  source.

Cost: one setting, one task and one behaviour with a single callback.
Escape hatch: without `design_bytes:` and without a region, nothing runs.
