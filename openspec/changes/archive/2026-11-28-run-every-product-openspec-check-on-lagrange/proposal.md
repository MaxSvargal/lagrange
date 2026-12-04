## Why

A product runs `mix gatehouse.openspec.check`, whose checks are `Gatehouse.OpenSpec.checks/0` (`packages/gatehouse_openspec/lib/gatehouse/open_spec.ex:161`). Lagrange runs `mix openspec.check`, whose checks are the `:openspec_check` list in `ops/lib/gates.ex:280`. Five of the product's checks are missing from Lagrange's list: `Gatehouse.OpenSpec.ChangeFolder`, `Gatehouse.Store.Journals`, `Gatehouse.OpenSpec.Freeze`, `Gatehouse.OpenSpec.InferredDependencies` and `Gatehouse.OpenSpec.DesignBytes`. A defect in one of them, or a change folder Lagrange's tree breaks, reaches a product first.

`ops/test/gates/preset_coverage_test.exs` already holds the rule for `precommit` and `prepush`: Lagrange's gates run every product step or name why not. It does not read the OpenSpec checks.

On 2026-11-27 the five report 10 findings on Lagrange's tree, all from `ChangeFolder` and none blocking.

The owner decided on 2026-11-27 that products must not notice this fix.

## What Changes

- The `:openspec_check` list in `ops/lib/gates.ex` gains the five checks.
- The coverage test also checks that `:openspec_check` runs every module in `Gatehouse.OpenSpec.checks/0` or names the reason it skips one.

## Non-Goals

- Products see no change: `Gatehouse.OpenSpec.checks/0` stays as it is.
- Caching or running the product's `mix gatehouse.openspec.check` in parallel.
- Fixing the 10 `ChangeFolder` findings. They do not block.

## Impact

- `ops/lib/gates.ex`, `ops/test/gates/preset_coverage_test.exs`.
