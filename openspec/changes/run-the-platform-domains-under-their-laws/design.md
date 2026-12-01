## Context

The owner asked on 2026-11-30 whether the platform's own tests should move onto the declarative kit and derived tests, and then asked for specs wherever that pays off. This change is the base every per-package move builds on: it turns the derived suites on for the platform's domain packages and adds nothing else.

## Best practices applied

- Dogfooding: the platform runs the kit it ships, so a kit fault shows up in the platform first.
- Independent oracle: the kit's own tests stay hand-written; the derived suites are proven by mutation, not by themselves.
- Measure before deleting: this change only adds; each package's move deletes hand tests later, behind `mix gatehouse.migration_report` (`testing/FR-1623`).
- Use the tool for its purpose: only packages whose tests are about Ash declarations are in scope.
- A rule, not a test, for a tree-wide property: the coverage check is a Gatehouse source rule that runs on every diff.

## Evidence

MEASURED 2026-11-30 on Lagrange main c5bd47342e with `git grep`:

| Package | `authorize?: false` in tests | `tenant:` in tests | test helper lines |
|---|---|---|---|
| `lagrange_kernel` | 224 | 148 | 12 |
| `lagrange_engine` | 150 | 81 | 13 |
| `lagrange_hosting` | 262 | 13 | 41 |
| `lagrange_billing` | 19 | 31 | 11 |
| `lagrange_observability` | 64 | 0 | 13 |
| `lagrange_storage` | 0 | 8 | 12 |
| `lagrange_model_access` | 23 | 19 | 15 |

Each of the seven helpers already calls `LagrangeTestKit.start_platform/1` with a fixture product and its migrations (`packages/lagrange_billing/test/test_helper.exs:1`), so the move to `start/0` is a config move.

## Decisions

### D1. Turn the suites on by config, not by test files

The mount of `testing/FR-1621` reads `ash_domains`; a package gets its domains' suites by moving its `start_platform/1` arguments to `config/test.exs`. No per-domain test module is written, so a new domain is covered with no edit (`testing/FR-1636/S3`).

### D2. The rule lives in `ops`, beside the other repository rules

`Ops.Gates.SourceRules.PlatformLaws` sits with `Ops.Gates.SourceRules.UsageRules` (`ops/lib/gates/source_rules/usage_rules.ex`) and is listed in `.gatehouse.exs` `source_rules: [modules: ...]`. It reads each package's `config/config.exs` and `config/test.exs` as data, without compiling the package.

### D3. Cost of the added runs

A diff runs only the derived examples of the declarations it touches (`verification/FR-1249` to `FR-1251`), so the affected step grows only for diffs that touch a resource. The full run grows by the derived suites of 17 domains; each package's task records its full-run seconds on the CI host before and after in its task line, and a package whose full run grows by more than 5 percent puts its slowest derived modules on the slow tier of `verification/FR-1239` before the task is ticked.

## Risks

- A derived example fails on a platform resource whose behaviour is right but unusual. Then the kit, not the resource, is wrong: the task writes a draft against the kit with the failing example, and the domain is dropped with a `reason:` naming that draft until it lands.
