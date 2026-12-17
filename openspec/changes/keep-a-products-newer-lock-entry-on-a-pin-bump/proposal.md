## Why

On 2026-12-15 the first `mix lagrange.upgrade` in RESHER (pin 280eb2f6c8 to 9d4aec8103, on 178) stopped at `deps.update`: "the lock specifies playwright_ex 0.9.0 and phoenix_test_playwright 0.19 depends on playwright_ex ~> 0.15". RESHER declares `phoenix_test_playwright ~> 0.19.0` and its lock holds `playwright_ex` 0.15.0 as that package's child. `follow_lock/1` (`packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:348`) gives every lock entry the product's `mix.exs` files do not declare the new ref's entry (`platform/FR-105`), so it moved `playwright_ex` down to the framework's 0.9.0, and hex resolution failed. RESHER holds nine hex entries above the framework lock (among them `phoenix_test`, `hammer` and `opentelemetry_api`); each one it does not declare would be moved down the same way. `platform/FR-108/S2` already says a product ahead of the new ref keeps its version; FR-105's undeclared rule did not honour it.

## What Changes

- **An undeclared hex entry the product holds above the new ref's stays (`platform/FR-105/S8`).** `follow_lock/1` skips an entry both locks hold from hex when the product's version is higher. Every other undeclared entry still takes the new ref's, so `platform/FR-105/S7` (a dependency moved from hex to git keeps its children at the framework's versions) is unchanged.

## Non-Goals

- Moving the lock carry after the hand-off of `platform/FR-130`: the carry runs in the old ref's task, so a product whose pin predates this change needs the fixed task once (`LAGRANGE_PATH` at a checkout holding it) for the bump that takes it.

## Consumers

- RESHER: `mix lagrange.upgrade` keeps the `playwright_ex` its `phoenix_test_playwright` needs.
- Any other product holding an undeclared hex entry above the framework lock keeps it on a bump.

Generic: the rule compares two lock entries and names no product.
Cost: one version comparison for each undeclared entry of a pin bump.
Escape hatch: a product that wants the framework's version unlocks the dependency after the bump.

## Impact

- `lagrange_gen`: `Mix.Tasks.Lagrange.Upgrade.follow_lock/1` and `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs`.
