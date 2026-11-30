## Why

On 2026-11-15, `docs/agents/measurements.md` in RESHER conflicted in 4
merges of lanes with main. Each needed a person script to resolve it. The
file is an append-only log: two lanes that each add rows have no real
conflict, and `merge=union` joins them. Lagrange already ships the
attribute for its own `openspec/lessons.tsv` (`verification/FR-1013`) and
the `bookkeeping` driver for ceilings (`verification/FR-050`), but a
generated product gets neither for the append-only logs its own docs name,
and nothing fails when such a log lacks the attribute.

The attribute Lagrange ships for its own log is checked in `packages/gatehouse/lib/gatehouse/lessons.ex:1` (`.gitattributes` line 14).

## What Changes

- **A declaration.** A product lists its append-only logs under an
  `append_only:` key of `.gatehouse.exs` (paths or globs). The generated
  `.gatehouse.exs` of `packages/lagrange_gen` lists
  `docs/agents/measurements.md` and `openspec/lessons.tsv`.
- **The attribute ships.** The generated product's `.gitattributes` has
  `<path> merge=union` for each declared log, written by `mix lagrange.gen`
  and kept by its regeneration.
- **A gatehouse check.** `Gatehouse.AppendOnly.Attributes` fails when a
  tracked file that matches a declared log has no `merge=union` in
  `git check-attr merge`, naming the file and the line to add
  (`verification/FR-1292`). It runs in the precommit and prepush ladders of
  a generated product.

## Non-Goals

- Merging logs that are not append-only (ceilings keep the `bookkeeping`
  driver, prose keeps text merge).
- Reordering or deduplicating rows after a union merge.
- Guessing a log from its name: only declared files are checked.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1292` (added).

## Metric

- Conflicts in declared append-only logs per week: 4 on 2026-11-15
  (RESHER `docs/agents/measurements.md`); target 0, falsified by one merge
  that stops on a declared log (`verification/FR-1292/S2`).

## Impact

- gatehouse: the check beside `Gatehouse.Bookkeeping.Attributes`, and the
  `append_only:` setting.
- lagrange_gen: `priv/base/.gatehouse.exs`, the generated `.gitattributes`,
  and the step in both ladders.
- Related, not duplicated: `land-a-batch-in-one-command` declares `union`
  for Lagrange's own `docs/agents/measurements.md`; this change covers
  generated products.
