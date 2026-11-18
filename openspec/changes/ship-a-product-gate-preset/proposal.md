> Superseded 2026-11-18 by `run-lagrange-on-the-framework-preset`: task 6.1 (the platform runs on the preset) moves there, with presets as data. Ticked work stands; the change now depends on `run-lagrange-on-the-framework-preset`.

## Why

Gatehouse ships steps, a planner behaviour and a lane-table behaviour. It does not ship the set a product actually runs. `Gatehouse.Steps.defaults(:precommit)` is four steps, `Planner.Whole` is the only planner, and no `Lanes.Table` ships. So Axonn's `ops/` (3,730 lines) is a copy-fork of Lagrange's internal `ops/`:

- `Ops.Gates` re-declares `compile`, `deps.unlock` and `format` inline.
- `Ops.DiffScope` mirrors Lagrange's `ops/lib/diff_scope.ex`.
- `lanes.ex` pins `at_once`, partitions and cases around `Gatehouse.Budget`.
- `tier_lanes.ex` mirrors Lagrange's.
- Twelve rule modules re-check framework usage.

It also skips steps Lagrange runs and gatehouse already has: `text`, `readonly`, `registries`, `test_integrity`, `deprecations`, and the OpenSpec id and status checks. Every fix to Lagrange's gates must be copied by hand, and Reelsberry would fork a third copy.

## What Changes

- **A product preset** (`testing/FR-1132`). `.gatehouse.exs` may say `gates: [preset: :product]`. The preset's precommit, prepush and openspec-check step sets are what Lagrange runs on itself, minus its monorepo-only steps. A project adds steps by listing them and drops one with `skip: [{name, reason}]`.
- **`shellcheck` is a built-in step** (`testing/FR-1133`). It moves from Lagrange's `ops/lib/gates.ex` into `Gatehouse.Steps`, scoped to changed `.sh` files, and the preset includes it.
- **A diff planner ships** (`testing/FR-1134`). `Gatehouse.Planner.Diff` holds the generic rows of Lagrange's `Ops.DiffScope`: `format`, `shellcheck`, `test_put_env`, `ash_codegen` and `doc_links`. It is the preset's default `planner:`.
- **A lane table from the tier registry ships** (`testing/FR-1135`). `LagrangeTestKit.Lanes` implements `Gatehouse.Tests.Lanes.Table` from the contract and tier registry, and leaves sizing to `Gatehouse.Budget`. `LagrangeTestKit.Tiers.all/0` becomes public, and the product tier file's path is read from `.gatehouse.exs`.
- **Upstreamed rules are configured, not forked** (`testing/FR-1136`).
  - The rules about framework usage move into `lagrange_test_kit` as `LagrangeTestKit.SourceRules.*`: `platform_mechanics`, `platform_reads`, `adapter_readers`, `consumption_rows`, `host_environment`, `form_recovery`, `journey_waits` and `smoke_files`.
  - The generic checks move into gatehouse: source `core`, `test_put_env`, `merge_check`, `main_failures`, `migration_layers` and `context_exports`.
  - Each reads its roots and allow-lists from `.gatehouse.exs`, and none names a product.
- **`mix gatehouse.install` registers the Claude plugin** (`testing/FR-1137`). It already writes the aliases, `.gitattributes`, the merge driver and `gatehouse.githooks` into `mix setup`. It now also enables `gatehouse_openspec`'s plugin in `.claude/settings.json`, so its hooks run.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: a product gate preset, a shellcheck step, a diff planner, a tier-registry lane table, configured upstream rules, plugin registration at install.

## Impact

- `gatehouse`:
  - `Gatehouse.Steps.preset/2` and `step(:shellcheck)`;
  - `Gatehouse.Planner.Diff`;
  - the `Gatehouse.Gates` config reader (`preset:`, `skip:`);
  - the generic checks;
  - `mix gatehouse.install`.
- `gatehouse_openspec`: its check steps join the preset when it is loaded.
- `lagrange_test_kit`:
  - `LagrangeTestKit.Lanes`;
  - public `Tiers.all/0`, with a configurable tier file;
  - `LagrangeTestKit.SourceRules.*`.
- Lagrange's own `ops/`: `Ops.Gates` takes the preset and keeps only its monorepo steps; `Ops.DiffScope` keeps only its package rows; `Ops.TierLanes` goes.
- Products, once they take the pin:
  - Axonn replaces `Ops.Gates`' built-ins, `Ops.DiffScope`, `lanes.ex`, `tier_lanes.ex`, the moved rules and checks, its OpenSpec check copies, its stale `.githooks` and `ops/scripts/bookkeeping_merge.exs` with the preset and `mix gatehouse.install`;
  - Axonn keeps `product_rules/{core,web,studio_timers}` and its `ops/*.exs` data;
  - Reelsberry starts on the preset.

## Non-Goals

- Moving Axonn's OpenSpec check copies, such as `Axonn.OpenspecCheck.*` and `Openspec.{Evidence,Hygiene}`. `gatehouse_openspec` already has their equivalents, so their deletion is the product's.
- A preset for libraries. Only products ask for one today.
- Changing what any moved rule checks.

## Consumers

- Axonn's `ops/lib/gates.ex`, `diff_scope.ex`, `lanes.ex`, `tier_lanes.ex` and `gates/{source_rules,product_rules}/*`.
- Lagrange's own `ops/lib/gates.ex`, `diff_scope.ex` and `tier_lanes.ex`, which become the preset's first user.

Cost: one preset function, one built-in step, one planner, one lane table, and moved rule modules with their tests.
Escape hatch: `gates:` without `preset:` behaves as today; `skip:` drops any preset step with a recorded reason, and a project's own planner and lane table still win when named.
