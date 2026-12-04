## Why

Nothing stops a package from growing. `Gatehouse.Complexity` measures
long modules, long functions and long docs per package and never blocks
(`blocking?/0` is false). On 2026-12-03 `lagrange_engine` held 427
modules in 55,969 `lib` lines, `lagrange_kernel` 358 in 38,084 and
`lagrange_hosting` 206 in 31,858, and no number limits them.

Axonn's draft `hold-the-core-to-its-fitness-gates` (task 0.1, its D2
part 2, `axonn@f3157eb6e:openspec/changes/hold-the-core-to-its-fitness-gates/design.md:38`) asks Lagrange for a module budget per
package with a 10 per cent margin; `keep-the-core-compact` (task 3.2, its D3 `package_budget`)
names this draft and adds `lib` lines.

## What Changes

- **`package_budget` (`gates/FR-1581`).** Two new rows in each
  package's `complexity.ceiling`, `modules` and `lib_lines`, read by a
  blocking check: a package whose `defmodule` count or `lib` line count
  is over its row fails.
- **Recorded with the approved band.** `mix gatehouse.complexity
  --write` records each row at the measure plus the band of
  `budget-the-ratchets-with-headroom` (`max(10%, 1)` for counts), and
  lowers it as the package shrinks.
- **A raise says why.** A row raised over the band carries a reason
  after its number; a raised row without one fails.

## Non-Goals

- Making the other complexity rows blocking.
- Splitting today's large packages.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-1581`.

## Consumers

- Axonn: its fitness gates in `.gatehouse.exs` (D2 part 2 of its draft
  hold-the-core-to-its-fitness-gates).
- Lagrange agents: a package that is full tells the agent to place code
  elsewhere or delete some.

Cost: one check module and two rows per package.
Escape hatch: a raised row with its reason.

## Impact

- `packages/gatehouse/lib/gatehouse/package_budget.ex` (new),
  `packages/gatehouse/lib/gatehouse/complexity.ex` (the two rows'
  measure), every `packages/*/complexity.ceiling`, `.gatehouse.exs`.

## Evidence

Read on Lagrange 46282fbd4c and Axonn `deploy-axonn-with-the-framework-scripts`, 2026-12-03.

| What | Where |
|---|---|
| Axonn asks for the budget | `axonn@f3157eb6e:openspec/changes/hold-the-core-to-its-fitness-gates/design.md:38` to `:40` |
| Lagrange names this draft | `openspec/changes/keep-the-core-compact/tasks.md:42`, `design.md` D3 |
| Complexity never blocks | `packages/gatehouse/lib/gatehouse/complexity.ex:32` |
| Today's rows | `packages/gatehouse/lib/gatehouse/complexity.ex:23` |
| The approved band | `openspec/changes/budget-the-ratchets-with-headroom/design.md:146` |
| Today's counts | `git grep -h '^\s*defmodule ' -- packages/<p>/lib \| wc -l` |
