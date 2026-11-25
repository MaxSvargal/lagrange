## Why

Axonn keeps about 1,100 lines of generic suite tooling with no Lagrange counterpart: a merge-drop check, a ledger of tests known to fail on `main`, a golden-set re-recorder, a migration-layer classifier, a sops escrow plaintext check and a cache filler for generated apps. Each names Axonn only in paths. Lagrange and Reelsberry run none of them, so a merge that silently drops a bookkeeping line, or a recording refreshed by hand, is caught in one product only. The escrow check is not wired into any gate even in Axonn: its only caller is its own test.

`keep-one-copy-of-the-tooling` task 2.2 and `ship-a-product-gate-preset` task 4.1 both list `merge_check`, `main_failures` and `migration_layers`, and neither has moved them (the second records them as blocked by size). This change takes them, with the three tools neither lists, and specifies what each must do once it is the framework's.

## What Changes

- **A merge that drops a line fails** (`testing/FR-1199`): Axonn's `Ops.MergeCheck` (Axonn `verification/FR-095`) becomes a gatehouse step `merge_check`, with its reviewed-drops ledger path from `.gatehouse.exs`.
- **Known failures on `main` are a ledger** (`testing/FR-1200`): Axonn's `Ops.MainFailures` and the `judge_lanes` half of its `gates/runs.ex` (Axonn `verification/FR-094`) become `Gatehouse.Tests.MainFailures`, read by the lane judge. The lane judge skips the alone reruns of a failed test the ledger lists: a known failure needs no rerun to be judged.
- **Golden sets re-record when only volatile fields move** (`testing/FR-1201`): Axonn's `Ops.GoldenRepair` (Axonn `testing/FR-033`) joins `Gatehouse.Tests.Golden` as `mix gatehouse.golden.repair`, with set directories from config.
- **Migrations stay in their layer** (`testing/FR-1202`): Axonn's `Ops.MigrationLayers` classifier and `edges/2` (Axonn `platform/FR-047`) move to `lagrange_test_kit`, because they read table owners from AshPostgres resources. They parse with `Gatehouse.Graph.Migrations`, take the framework's package layers from the framework's declaration, and take the historical and infrastructure tables from the product's config.
- **Escrow plaintext fails the gate** (`testing/FR-1203`): Axonn's `Ops.Escrow` (Axonn `axonn-deployment/FR-043/S5`) becomes a gatehouse step, run whenever an escrow file changes.
- **Test sleeps are already the framework's.** The `:sleep` row of Axonn's `package_tests.ex` calls `LagrangeGen.TestHygiene` (`testing/FR-053`), which ships as `LagrangeGen.TestHygiene.Check`; Axonn's wrapper goes. The generic counts in `product_tests.ex` (`support_lines`, `idle_db`, `machine_global_sync`, `polls`, `framework_id_files`, `declared_shares`) are classified by task 1.1, and those that are generic join `Gatehouse.Tests.SuiteChecks`.
- **Generated apps get their dependency cache from the kit**: Axonn's `Ops.GeneratedDeps` joins `LagrangeTestKit.Lanes`' `prepare/2`.

## Evidence

- MEASURED 2026-11-25, Axonn prepush 1125i on loop@217 (`~/.claude/orchestrator/prepush-axonn-hosting-1125i.log`): all 11 failures of the platform lane phase were ledger rows, and Gatehouse (`packages/gatehouse/lib/gatehouse/tests/lanes.ex`, the alone reruns) reran each alone before the judge read the ledger. Ten of the eleven failed their first alone rerun, as their rows say they would. From 3362 s to past 5042 s of the phase only `axonn-machine-global-r0-2of4` ran, with 14-15 cores idle, rerunning five ledgered Docker tests and one flake one boot at a time: about 28 minutes of the critical path spent confirming known failures.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: merge drops, the main-failures ledger, golden repair, migration layers and escrow plaintext are framework checks.

## Impact

- `gatehouse`: steps `merge_check` and `escrow`, `Gatehouse.Tests.MainFailures`, `Gatehouse.Tests.Golden` repair and its task, the `SuiteChecks` rows task 1.1 classifies as generic; config keys under `tests:`, `graph:` and `bookkeeping:`.
- `lagrange_test_kit`: `LagrangeTestKit.MigrationLayers`, and `LagrangeTestKit.Lanes.prepare/2` fills the generated-app cache.
- Lagrange's own `.gatehouse.exs` enables `merge_check`, `escrow` and the ledger.
- Axonn deletes `ops/lib/{merge_check,main_failures,golden_repair,tier_lanes,migration_layers,escrow,generated_deps,package_tests}.ex` and the generic parts of `product_tests.ex` and `gates/runs.ex`.

## Non-Goals

- The gate engine (`gates.ex`, `lanes.ex`, `layers.ex`): `move-the-gate-engines-into-gatehouse`.
- `tier_lanes.ex`: `LagrangeTestKit.Lanes` already replaces it (`testing/FR-1135`); Axonn only deletes its copy here.
- Changing the ledger file formats (`test_id<TAB>change<TAB>since`, the reviewed-drops TSV, `manifest.json` `volatile:`).
- The product parts of `product_tests.ex` (`@apps`, `AxonnWeb.BrowserCase`, `@claim_reach`, the journey globs).

## Assumptions

- Axonn's ledgers keep their paths (`ops/baselines/merge_check.tsv`, `ops/baselines/main_failures.tsv`) and name them in `.gatehouse.exs`.
- Lagrange starts with empty ledgers.

## Consumers

- Axonn's `ops/lib/merge_check.ex`, `ops/lib/main_failures.ex`, `ops/lib/golden_repair.ex`, `ops/lib/migration_layers.ex`, `ops/lib/escrow.ex` and `ops/lib/generated_deps.ex` run these today.
  Cost: two steps, one ledger module, one repair task, a classifier, the classified suite rows and a kit prepare step, each with its tests.
  Escape hatch: each is a step or key a product leaves out of its gate, or drops with `skip:` and a reason.
- Lagrange runs `merge_check`, `escrow` and the ledger on itself; Reelsberry gains them through the preset.
