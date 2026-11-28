## Why

Property tests that touch the database run a fixed number of cases under a fixed timeout; the kit (`packages/lagrange_test_kit/lib/lagrange_test_kit.ex:214`) has no tier-aware count. Under load they time out, and the prepush rerun then spends a boot on each. `prevent-flaky-tests-at-the-platform` (approved) and `judge-tests-by-work-not-host-speed` (approved) hold the pieces; this change amends them with a tier-aware run count and a deadline measured in work. It does not edit them.

## Evidence

All MEASURED 2026-11-21 from `~/.claude/orchestrator/research-checks-speed-1121.md`:

- RESHER prepush on the check host (`~/loops/logs/manual-prepush-train-1121d-3.log`): 17 failures under load, 8 of them property tests that hit the 180 s timeout (`barcode_generate`, `department`, `record_access`, `rate_rules`, `accounting_entity`, `storage_bin`, `isolation_property`, `accounts/isolation`).
- 6 of the 10 most flaky RESHER test files on dev1 are property tests (`record_access_property_test` 56 logs, `schedule_property_test` 52, `isolation_property_test` 40, `import_resume_property_test` 41, `tax_regime_property_test` 26).
- 48 RESHER files use StreamData; `max_runs` is explicit at 500 in 10 places and 300 in 8; the flaky DB-backed ones run 100 or the default (`git grep max_runs server/main -- test`).

Estimate (not measured): about 360 seat minutes a day if 30% of red full suites on dev1 turn green (0.3 x 22 x 3259 s).

## What Changes

- The test kit gives property checks that touch the database a run count set by the tier of the gate: small in precommit, default in prepush, large in the nightly run (`testing/FR-1474`).
- The deadline of such a check is stated in work done, not wall time, so a loaded host does not time it out (`testing/FR-1475`).

## Non-Goals

- Removing deep runs: the nightly tier keeps them.
- Adopting the helper in a product's tests (RESHER does that in its own change).

## Impact

`packages/lagrange_test_kit` (property helper), the tier setting of the gate.

## Consumers

- RESHER's DB-backed property files, first `record_access`, `isolation_property`, `schedule` and `import_resume`: they take their run count from the helper (`packages/lagrange_test_kit/lib/lagrange_test_kit.ex`).
  Cost: a smaller run count in precommit finds fewer cases; the nightly tier covers them.
  Escape hatch: a check may pin its own run count with a stated reason.
- Lagrange's own property tests that touch the database: the same helper (`packages/gatehouse/lib/gatehouse/budget.ex`).
  Cost: the same.
  Escape hatch: the same.
