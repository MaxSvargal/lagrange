## Why

Ceilings stop growth, and nothing makes them fall. `unlinked_scenarios.baseline` holds 1,099 rows, and five capabilities hold 630 of them. `old_names.tsv` has 361 lines, of which 64 carry dates in free text. 104 files record debt or limits, and only some share a loader. A written rule saying "pay this down" depends on someone remembering it. A date in the row fails the gate on its own.

Warnings never end either. Every run on 2026-11-05 warned the same way. `spec bytes` warned on 14 specs in the observed run and on 16 on this base, among them `openspec/specs/platform/spec.md` at 114,217 bytes on this base (120,743 in the observed run) against its 66,846 row (`openspec/specs/bytes.ceiling:14`). `docs.rules` warned on 5 docs and `source_rules` on 12 hygiene ceilings. `testing/FR-059` makes each of them a note that never fails, so nobody owns them.

Depends on: `stop-the-gates-reporting-green` for the `warned` outcome and the dead path check.

## What Changes

- **A debt row carries an owner and an end date.** The gate fails after the date. **BREAKING** for each repo holding debt rows, with a migration writing today's owner and a first date.
- **A warning nobody owns ends.** An overflow carries the date it was first reported. Past 14 days with no owner and end date, the gate fails (`testing/FR-1025`). With both, it is debt under the first bullet.
- **A limit stays dateless.** Size budgets such as complexity and bytes are design limits and need no end. Only rows allowing a violation are debt.
- **One loader.** Debt files parse through `Gatehouse.Bookkeeping`, and they fall the same way: a lower count prints the lower row, and a stale row fails.
- **`--write` keeps owner and date.** Lowering a digit does not lose the tail.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: what a debt row holds, how it falls, and how long a reported overflow may go unowned (`testing/FR-1025`).

## Impact

- `gatehouse`: `Gatehouse.Bookkeeping`, `complexity.ex`, `suite_checks`, `spec_bytes`, surface, doc rules, `memory`, `compile_connected`, `boundary_opt_outs`, `old_names`.
- `gatehouse_openspec`: unlinked baseline.
- Each debt file in Lagrange, Reelsberry and Axonn.

## Non-Goals

- Paying the debt here. Each row gets an owner and a date. `specify-the-core-before-more-tooling` works through the core specs.
- Adding more written rules about debt. The date replaces them.
- Dating limits. `complexity.ceiling`, `options.ceiling`, `test.ceiling`, `bytes.ceiling` and `role_options.ceiling` stay as they are, apart from sharing the loader. Only an overflow past a limit carries a date, and only while it lasts.

## Consumers

- Reelsberry and Axonn gates.
  Cost: the migration writes rows with `first date = landing + 90 days`, so the first failures arrive 90 days out unless a row is paid or moved.
  Escape hatch: moving a date is a one-line commit that a reviewer sees, which is the point.
