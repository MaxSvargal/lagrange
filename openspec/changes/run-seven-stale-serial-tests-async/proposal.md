## Why

The `package_tests` step warns that six packages are over their `test.ceiling`, and from 2026-12-31 the train fails on it (`ops/lib/gates.ex:161`). Seven test files run serially for a reason that no longer holds: `LagrangeTestKit.Config.with_config/2` keeps its values per test process.

## Evidence

- MEASURED 2026-12-29 on 4a73be73: files that run serially, `lagrange_billing` 5, `lagrange_storage` 3, `lagrange_model_access` 23.

## What Changes

- Two files of `lagrange_billing`, two of `lagrange_storage` and three of `lagrange_model_access` take `async: true`. The counts become 3, 1 and 20.

## Non-Goals

- `test.ceiling`, the date in `ops/lib/gates.ex` and the `lines` rows. The counts are still over their limits: whether the step stays a standing report is the owner's decision.

## Impact

- Seven test files; no product code.
