## Why

Owner question of 2026-11-30 (translated): "Is there any advantage in rewriting part of the platform's own tests onto the new declarative test kit and automatic test derivation?" Owner direction the same day, after the answer (translated): "Yes, write specs for every package where it pays off and makes practical sense."

The platform ships a kit that derives tests from Ash declarations (`derive-verification-from-declarations`, `derive-a-products-tests-from-its-declarations`), yet no platform package runs it over its own domains. MEASURED 2026-11-30 on Lagrange main c5bd47342e (`git grep` over `packages/*/test`): no test of `lagrange_kernel`, `lagrange_engine`, `lagrange_hosting`, `lagrange_billing`, `lagrange_observability`, `lagrange_storage` or `lagrange_model_access` names `LagrangeTestKit.Laws` or `assert_laws`. Those seven packages declare 17 domains and about 325 resources:

| Package | Domains | Resource modules | Test files | Test lines |
|---|---|---|---|---|
| `lagrange_kernel` | 8 (`packages/lagrange_kernel/lib/lagrange/accounts.ex`, `packages/lagrange_kernel/lib/lagrange/tenancy/tenancy.ex`, ...) | 126 | 243 | 32386 |
| `lagrange_engine` | 2 (`packages/lagrange_engine/lib/lagrange/engine/engine.ex`, `packages/lagrange_engine/lib/lagrange/engine/host.ex`) | 109 | 208 | 24527 |
| `lagrange_hosting` | 2 (`packages/lagrange_hosting/lib/lagrange/hosting/routing/routing.ex`, ...) | 44 | 157 | 21303 |
| `lagrange_billing` | 1 (`packages/lagrange_billing/lib/lagrange/billing/billing.ex`) | 21 | 13 | 1378 |
| `lagrange_observability` | 1 (`packages/lagrange_observability/lib/lagrange/observability/observability.ex`) | 10 | 24 | 2337 |
| `lagrange_storage` | 2 (`packages/lagrange_storage/lib/lagrange/assets.ex`, ...) | 10 | 23 | 4020 |
| `lagrange_model_access` | 1 (`packages/lagrange_model_access/lib/lagrange/model_access/model_access.ex`) | 5 | 120 | 18490 |

Each package's helper starts ExUnit through `LagrangeTestKit.start_platform/1` with a fixture product and its migrations (`packages/lagrange_billing/test/test_helper.exs:1`), which mounts no derived suite. So the platform does not dogfood the kit it asks every product to use, a declaration a platform resource gains is checked only if someone writes a test by hand, and a fault in the kit's derivations shows up first in a product.

## What Changes

- **Every platform domain runs under its laws (`testing/FR-1636`).** Each of the seven packages starts ExUnit through `LagrangeTestKit.start()` with its options in `config/test.exs` (`testing/FR-1620`), so the derived suites and laws of each domain its `ash_domains` names are mounted with no test file (`testing/FR-1621`), and its precommit step runs `mix lagrange_test_kit.inventory` in gate mode over those domains (`testing/FR-1268`). This adds tests and deletes none.
- **A Gatehouse source rule keeps it so (`testing/FR-1637`).** `Ops.Gates.SourceRules.PlatformLaws` fails a diff in which a package under `packages/*` with `ash_domains` turns its derived suites off (`derived: false`) or drops a domain from them without a `reason:`. It runs on every diff with the other source rules, so a new domain is covered without anyone remembering to.

The moves of hand-written tests onto the kit are separate changes, one per package, each measured before and after by `mix gatehouse.migration_report` (`testing/FR-1623`): `move-the-billing-tests-onto-the-kit` (the pilot), then `move-the-kernel-tests-onto-the-kit`, `move-the-engine-tests-onto-the-kit`, `move-the-hosting-tests-onto-the-kit` and `move-the-small-packages-tests-onto-the-kit`.

## Overlap with other changes

- `derive-verification-from-declarations` (approved): owns the kit behaviour (`testing/FR-1267`), the inventory (`testing/FR-1268`) and the declaration-affected narrowing that keeps a diff's run small (`verification/FR-1249` to `FR-1251`). This change only turns them on for the platform's packages.
- `derive-a-products-tests-from-its-declarations`: owns the derived suites and the platform default product module (`verification/FR-1233`). Its `packages/lagrange_billing/test/lagrange/billing/derived_examples_test.exs` (`verification/FR-1233/S2`) already runs billing's derived suite; this change keeps it, and the mount of `testing/FR-1621` skips a domain a hand module holds, so billing's keys run once.
- `use-the-kit-cases-without-a-product-case` (draft): owns `start/0` from config (`testing/FR-1620`), the mounted suites (`testing/FR-1621`) and the migration report (`testing/FR-1623`).

## Non-Goals

- Packages whose tests are not about Ash declarations: `gatehouse`, `gatehouse_openspec`, `lagrange_host` (shell and Ansible), the `lagrange_loop` runner, `ops`. The kit has nothing to derive there.
- The kit's own tests (`lagrange_test_kit`, `lagrange_test_kit_web`, `lagrange_resource`'s `test_kit/`): they stay hand-written as the independent oracle the derivations are checked against.
- `lagrange_gen`: its four resources are generator fixtures; its `verified` mode already runs the laws over what it generates (`verification/FR-1252`).
- Deleting any hand-written test: the per-package changes do that, measured.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-kit`: `testing/FR-1636`, `testing/FR-1637`.

## Consumers

- Lagrange: `packages/lagrange_billing/test/test_helper.exs` and the test helpers of the six other packages move to `LagrangeTestKit.start()`, and `packages/lagrange_test_kit/usage-rules.md` names the rule.
- RESHER: `test/resher/inventory/single_warehouse_property_test.exs` (`resher@2db917e6`) is the kind of hand check the laws replace; a kit fault the platform's own domains catch first never reaches it.

Cost: config lines in seven test helpers, one source rule, one more precommit call per package; the derived runs are narrowed to the affected declarations on a diff.
Escape hatch: `derived: false` with a `reason:` turns one package's mount off, and `domains: [except: [...], reason: ...]` drops one domain.

## Impact

- Apps: `lagrange_kernel`, `lagrange_engine`, `lagrange_hosting`, `lagrange_billing`, `lagrange_observability`, `lagrange_storage`, `lagrange_model_access` (test config and helpers only), `ops` (`Ops.Gates.SourceRules.PlatformLaws`, `.gatehouse.exs` `source_rules:`), `lagrange_test_kit` (usage rules line).
- No runtime code changes.
