## Context

See proposal.md, Why. Axonn at `0b9ecfdd9`, Lagrange at `origin/main` `e0e5e1e19`.

### Diff evidence

| Axonn `ops/lib/` | Lines | Lagrange counterpart | What differs | Wins |
|---|---|---|---|---|
| `merge_check.ex` | 171 | none | Pure git plus the `merge=bookkeeping` attribute `Gatehouse.Bookkeeping` owns; names no product. Wired as an Axonn gate step with `ops/baselines/merge_check.tsv`. | Axonn's, moved as is; range and ledger path from config |
| `main_failures.ex` | 99 | none | Ledger read, ExUnit log parsing, judge. Pairs with `judge_lanes` in Axonn's `gates/runs.ex`. | Axonn's, moved; ledger path from config |
| `golden_repair.ex` | 153 | `Gatehouse.Tests.Golden` (42) only asserts a generator against one golden file | Re-record-if-only-volatile logic exists only in Axonn. `@sets apps/axonn/test/fixtures/recordings/golden`, version `v1` and `cd apps/axonn` are product values. | Axonn's logic in gatehouse; set dirs, version and app dir from config |
| `tier_lanes.ex` | 139 | `LagrangeTestKit.Lanes` (290) + `LagrangeTestKit.Tiers` (129) | A near-copy of the kit's `gate`, `held`, `tagged?`, `live`, `lanes`, `all`. The kit adds `inputs`, `:tiers`, `preflight`, `off`. Lane names strip `axonn_` here, `lagrange_` in the kit. | The kit's (`testing/FR-1135`); the stripped prefix becomes config; Axonn deletes its copy |
| `migration_layers.ex` | 325 | `Gatehouse.Graph.Migrations` (100), the parser Axonn already uses | Classifier and `edges/2` are generic but read AshPostgres resources. Data is product: `@layers` (framework package paths plus `product: "apps/axonn"`), `@historical`, `@historical_prefixes`, `@infrastructure`, `@migrated_by_product`. | Axonn's logic in the kit; package paths from the framework's `ops/layers.exs`, the rest from config |
| `escrow.ex` | 43 | none; `lagrange_host` `host.escrow_init` only creates escrows | Text check over `ops/secrets/*.sops.yaml`. Not wired into any Axonn gate; its only caller is `ops/test/platform/escrow_test.exs`. | Axonn's, moved and wired as a step |
| `generated_deps.ex` | 30 | Lagrange `ops/lib/lanes.ex` `prepare_deps`/`seed_builds` prepare its own generated apps | Calls `Lagrange.TestKit.GeneratedApp.fill_cache!` with `cd apps/axonn`. | The kit's `prepare/2`, app dir from config |
| `package_tests.ex` | 38 | `ops/lib/package_tests.ex` (180) | Only the `:sleep` row over `SuiteChecks`, which is `testing/FR-053` and ships as `LagrangeGen.TestHygiene.Check`. | Framework's; Axonn deletes the file |
| `product_tests.ex` | 645 | none | Mostly product (`@apps`, `AxonnWeb.BrowserCase`, `@claim_reach`, journey globs). Generic candidates: `support_lines`, `idle_db`, `machine_global_sync`, `polls`, `framework_id_files`, `declared_shares`. | Classified in task 1.1 |
| `gates/runs.ex` `judge_lanes`, `lock_audit` | part of 441 | none | `judge_lanes` reads the main-failures ledger; `lock_audit` checks the lock. | `judge_lanes` moves with `FR-1200`; `lock_audit` classified in task 1.1 |

The Axonn requirement ids cited in these moduledocs (`verification/FR-094`, `FR-095`, `testing/FR-033`, `platform/FR-047`, `axonn-deployment/FR-043/S5`) are Axonn's. Each becomes a Lagrange requirement here, and Axonn removes its own in its migration change.

## Goals / Non-Goals

**Goals:** one copy of each tool, owned by the framework, with every product value in `.gatehouse.exs`.

**Non-Goals:** new ledger formats; making the escrow check decrypt anything.

## Decisions

### D1. Homes by dependency

`merge_check`, the main-failures ledger, golden repair and the escrow check need only git and files, so they go to gatehouse, which stays dependency-light. The migration-layer classifier reads AshPostgres resources and framework package layers, so it goes to `lagrange_test_kit` beside the framework-usage rules (`ship-a-product-gate-preset` D5). Rejected: `gatehouse_openspec` for the classifier, which is about migrations, not OpenSpec.

### D2. Config keys

| Key | Default |
|---|---|
| `bookkeeping: [merge_check: [ledger:, range:]]` | `ops/baselines/merge_check.tsv`, `origin/main..HEAD` |
| `tests: [main_failures: path]` | `ops/baselines/main_failures.tsv` |
| `tests: [golden: [sets:, version:, app:]]` | none; repair is off until set |
| `graph: [migrations: [historical:, historical_prefixes:, infrastructure:]]` | empty |
| `escrow: [paths:]` | `ops/secrets/*.sops.yaml` |

A missing ledger file reads as empty, so a product adopts a step before writing its ledger.

### D3. The escrow step never prints a value

It reports `{file, key}` only. It runs whole when a file under `escrow: [paths:]` changes and is skipped otherwise by `Planner.Diff`.

### D4. Enforcement

Each scenario has its test in `proposed/contract.yaml`. The `escrow` and `merge_check` steps join the preset's `prepush` list; `merge_check` runs only when the range holds a merge commit.

### Reuse record

| Candidate | Verdict |
|---|---|
| `Gatehouse.Bookkeeping` (merge driver attribute) | Adopted by `merge_check` to find bookkeeping files |
| `Gatehouse.Tests.Golden` | Extended with repair |
| `Gatehouse.Graph.Migrations` | Adopted as the parser |
| `Gatehouse.Tests.SuiteChecks` | Extended with the rows task 1.1 classifies as generic |
| `LagrangeGen.TestHygiene.Check` | Adopted for `:sleep`; replaces Axonn's `package_tests.ex` |
| `LagrangeTestKit.Lanes`, `Lagrange.TestKit.GeneratedApp.fill_cache!` | Adopted; `prepare/2` calls the filler |
| `lagrange_host` `host.escrow_init` | Not reused: it writes escrows, the step reads them |

## Risks / Trade-offs

- [Lagrange's first `merge_check` run flags old merges] → The default range is the branch since `origin/main`, not history.
- [Axonn's ledgers diverge from the new readers] → The formats do not change, and Axonn's own tests for each tool move with it as fixtures.
- [Two changes edit Axonn's `gates.ex`] → This change's task 4.1 lands first; `move-the-gate-engines-into-gatehouse` task 5.1 waits for it.

## Migration Plan

1. Move each tool with its tests; Lagrange enables `merge_check`, `escrow` and the ledger in its own `.gatehouse.exs`.
2. Axonn, after the pin: name its ledgers and golden sets in `.gatehouse.exs`, drop the steps from its gate module, delete the files proposal.md lists, and remove its requirements `verification/FR-094`, `FR-095`, `testing/FR-033`, `platform/FR-047` and `axonn-deployment/FR-043/S5` through a change of its own that points here.
3. Rollback: re-pin.
