## Context

`Gatehouse.Complexity` measures six counts per package against
`<package>/complexity.ceiling` and reports, never fails
(`testing/FR-059`). `Gatehouse.Tests.RuleTests` (`testing/FR-085`)
reports a test file that reads DSL introspection or parses source and
also enumerates modules or files, unless `ops/baselines/rule_tests.tsv`
holds it. This change pays debt and states no new requirement, so it
uses `lagrange-minimal` with `skip_specs: true`.

## Measurements

MEASURED 2026-11-06, `mix gatehouse.step complexity` on `main` merged
into `lane/debt-specs`, 14 cores, load about 60 (31 s wall):

| Package | Over its row |
|---|---|
| `gatehouse` | modules over 400: 12 > 9; functions over 40: 15 > 10; moduledocs over 15: 4 > 2; config keys 4 > 2; env vars 9 > 2 |
| `lagrange_admin_kit` | moduledocs 4 > 3 |
| `lagrange_ai` | functions 2 > 1 |
| `lagrange_app` | functions 5 > 4 |
| `lagrange_billing` | no file: modules 2 |
| `lagrange_engine` | env vars 4 > 2; single-impl behaviours 9 > 8 |
| `lagrange_gen` | functions 9 > 7 |
| `lagrange_host` | functions 4 > 0; moduledocs 1 > 0; env vars 2 > 0 |
| `lagrange_hosting` | no file: modules 12, functions 6, moduledocs 75, config keys 3, single-impl 1 |
| `lagrange_kernel` | functions 4 > 1; config keys 2 > 1 |
| `lagrange_loop` | no file: modules 1, functions 11, moduledocs 1, env vars 1 |
| `lagrange_model_access` | functions 4 > 2; moduledocs 11 > 9 |
| `lagrange_site` | modules 2 > 0; config keys 1 > 0 |
| `lagrange_storage` | no file: modules 6, functions 1, moduledocs 13 |
| `lagrange_test_kit` | functions 3 > 2; moduledocs 2 > 1; config keys 3 > 2; env vars 5 > 4 |
| `lagrange_web_kit` | functions 10 > 8; moduledocs 53 > 48 |
| `live_optimistic` | no file: moduledocs 1 |

`gatehouse`'s modules over 400 lines: `PackageSurface` 1,150,
`Tests.Lanes` 875, `Tests.SuiteChecks` 792, `Gates` 727, `Tests.Closure`
725, `Bookkeeping` 542, `PackageSurface.Api` 538, `BoundaryAdopt` 516,
`Complexity` 471, `DocRules` 454, `Brief` 444, `SourceRules` 407. Its
functions over 40 lines include `Tests.Lanes.run/3` (120),
`PackageSurface.contexts/1` (69), `Tests.Lanes.affected_lanes/3` (64),
`Tests.Lanes.retry_failures/6` (57), `Tests.Repeat.batch/7` (56) and
`BoundaryAdopt.plan/3` (53).

The `rule_tests` findings in the ledger's last warned row
(2026-11-05T18:35:14Z): `ops/test/promoted/split_the_framework_into_its_own_repo/package_names_its_dependencies_test.exs`,
`packages/gatehouse/test/gatehouse/boundary_adopt_test.exs`,
`packages/lagrange_admin_kit/test/platform/package_docs_test.exs`,
`packages/lagrange_gen/test/lagrange_gen/templates_test.exs`,
`packages/lagrange_gen/test/promoted/scaffold_generated_app_tests_on_the_kit/new_app_test_tree_test.exs`,
`packages/lagrange_kernel/test/lagrange/platform_row_level_security_test.exs`,
`packages/lagrange_kernel/test/lagrange/product/upgrade_layout_test.exs`,
`packages/lagrange_kernel/test/lagrange/product/wiring_test.exs`,
`packages/lagrange_model_access/test/lagrange/platform/first_run_schema_test.exs`
and `packages/lagrange_storage/test/lagrange/storage/package_defaults_test.exs`.

## Decisions

### D1. A missing ceiling is written, not left open

A package with no `complexity.ceiling` reports every module "over no
row", which reads as noise and hides growth. Its file is written at
today's measure in one commit that names each package; from then on it
only falls. The measures are limits on new code, not approval of it.

### D2. Split by responsibility, one module per commit

A module over 400 lines is split where it already has a seam: the
`-- exports --`, `-- the check --` style sections of `PackageSurface`,
the lane planning and the lane running of `Tests.Lanes`. A function
over 40 lines is split into named steps. Each split keeps the public
functions and their docs where callers find them, and the package's
tests stay green with no test edited. `gatehouse` goes first, since it
holds 5 of the 40 rows and every gate run loads it.

### D3. Raising a row is a person's recorded decision

Where a measure is a deliberate design limit (for example the
environment variables `gatehouse` reads, each a documented switch), the
row rises only through `verification/FR-1093`'s decided raise: a
`# change:` comment naming this change, whose design names the file,
with a person approving. No agent raises a row.

### D4. A rule test is moved, re-scoped or recorded

For each `rule_tests` file: if it checks a rule over declarations a DSL
owns, the rule moves into that DSL's verifier (`testing/FR-084`) and
the test becomes a verifier fixture test. If it tests a source tool
over its own fixture files, the detector is wrong: `RuleTests` stops
counting a file whose enumeration is confined to a fixture directory,
with a test under `testing/FR-085`. Otherwise a person adds the row.

## Reuse record

- `mix gatehouse.step complexity` and `mix gatehouse.step rule_tests`
  measure; `--write` lowers rows.
- `verification/FR-1093` (from `budget-the-ratchets-with-headroom`) is
  the only path for a raise.

## Risks

- A split that moves a public function breaks a product's call. D2
  keeps public functions in place and delegates.

## Open Questions

None.
