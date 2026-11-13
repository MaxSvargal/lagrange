## Why

`Gatehouse.SourceRules.AshWay` ships two rules every Ash product wants, `raw_ecto` and `read_then_filter` (`testing/FR-026`). Four more patterns recur in products and each product writes its own copy of the rule:

- an action called with `authorize?: false`, which skips the policies;
- a hand-written Oban worker (`use Oban.Worker`) where the product has a declared way to schedule work;
- a hand-built PubSub topic or broadcast where the product derives topics from the resource;
- a direct wall-clock read in `lib` where the product has one clock module.

The first consumer, RESHER, counted them on 2026-11-14: `authorize?: false` in 89 files, `use Oban.Worker` in 13, hand topics in 11, a direct clock read in 1. Each is a way to bypass a rule the product already states, and each needs the same shape: forbid the pattern, list the files that may still hold it with a reason, and report a listed file that no longer matches.

## What Changes

- `Gatehouse.SourceRules.AshWay` gains four rules, off unless named: `skip_authorization`, `hand_workers`, `hand_topics` and `lib_wall_clock`. A product turns one on by naming it in `source_rules: [ash_way: [rules: [...]]]`.
- Each rule is `only_in/6` with `exact: true`, so a new file with the pattern is a finding and a listed file without it is reported for removal.
- `hand_topics` and `lib_wall_clock` take the files that own the thing (`topic_files:`, `clock_files:`); those files may hold the pattern without a seam.
- The wall-clock matcher moves into `Gatehouse.SourceRules.Matchers` so the test-hygiene `wall_clock` row and `lib_wall_clock` read one definition.
- Each rule's message names the seams file and the replacement the product's catalogue gives (see `catalogue-product-standards-with-ratcheted-seams`).

## Non-Goals

- Turning any of the four rules on in Lagrange's own tree. Lagrange has `authorize?: false` in its own code and sets no `ash_way: [rules:]`.
- A rule per product standard. A product still writes its own rule for a pattern only it has, as `Ops.Gates.SourceRules.*` does.
- Replacing the hygiene `wall_clock` row (`testing/FR-053`). It reads test trees and clock-port `lib` trees with a count ceiling; the new rule reads a product's whole `lib` with exact seams.
- Choosing a product's topic names or clock module.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1273` (four opt-in rules) and `testing/FR-1274` (a rule is off until named, and exact).

## Impact

- `packages/gatehouse`: four rules and one matcher in `Gatehouse.SourceRules.AshWay` and `Gatehouse.SourceRules.Matchers`; the `ash_way:` setting.
- Products: no change unless they name a rule.

## Consumers

- RESHER: `lib/resher/clock.ex` is the one clock a product module may read; `lib/resher/tenancy/worker.ex` is the one worker wrapper; both stand today only as prose.
- Axonn: `apps/axonn/lib/axonn/design/workers/capture_worker.ex` is one of several hand-written Oban workers the `hand_workers` rule would list as seams or retire.

Cost: four rules in an existing module, each a few lines over the existing `only_in/6`.
Escape hatch: a product names no rule and keeps its own.
