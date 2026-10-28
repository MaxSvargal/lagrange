## Why

`move-gate-machinery-into-gatehouse` (axonn, archived) and Lagrange 5873aba8
moved the planner, graph and gate glue into gatehouse. The source rules
did not move: `ash_way`, `outside_calls`, `stage_kills`, `telemetry` and
`source_rules.ex` exist in both `axonn/ops/lib/gates/` and
`lagrange/ops/lib/gates/`, 0 to 17 lines apart after the name strip.
`owner_lookup` and `test_hygiene` differ by 61 and 84 lines. A rule fixed in
one copy stays broken in the other. axonn's `ops/lib/gates*` is 4,018 lines.

Depends on: none.

## What Changes

- The five near-identical rules move into `gatehouse` as configurable
  rules; the module names and the allow lists become data each repo keeps
  in `.gatehouse.exs`.
- `owner_lookup` and `test_hygiene` move with their shared core; each
  repo's extra rows stay as data.
- Product-only rules (`product_rules/*`, `platform_mechanics`) stay in axonn.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. The rules keep their findings; their tests move with them.

## Impact

`packages/gatehouse/lib/gatehouse/source_rules/`, `ops/lib/gates/`.
Metric: lines under `ops/lib/gates*` per repo, axonn 4,018 and Lagrange
1,927 today; ratchet: the existing package `lines` ceiling on `ops`.

## Consumers

- axonn: `adopt-the-gatehouse-source-rules` deletes its copies.
- Reelsberry: gains the rules through gatehouse with no copy.

Cost: one move plus config rows. Escape hatch: a repo keeps a local rule
beside the shared one.
