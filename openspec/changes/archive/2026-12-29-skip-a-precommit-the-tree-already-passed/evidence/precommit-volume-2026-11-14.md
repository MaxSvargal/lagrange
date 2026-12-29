# Precommit volume on the loop host, 2026-11-14

Evidence for `testing/FR-1113` (built since 2026-11-08, `de94aa20b`) and for
the per-step reuse that `cache-a-step-pass-by-its-inputs` (approved, no task
done) adds. Read-only snapshot; nothing was changed on the host.

## Figures

MEASURED 2026-11-14 on the loop host (16 cores) from gate logs and a `ps`
snapshot:

| Figure | Value |
| --- | --- |
| Precommit logs written on 2026-11-12 | 462 |
| Precommit logs written on 2026-11-13 by midday | 223 |
| Prepush runs per day, same days | 16 to 21 |
| Precommit logs that ran ExUnit | 73 of 688 (11%) |
| CPU time of a live RESHER `mix precommit` (3 seen) | 28 to 36 CPU-min each |
| ExUnit wall of one RESHER precommit | 2095 s (548 s async, 1547 s sync) |
| Live gate processes in the snapshot | 7 Lagrange `gatehouse.run precommit`, 3 RESHER `mix precommit` |
| Orphaned RESHER precommits (PPID 1) | 2, 27.7 h old, 47 CPU-min each |

Precommit, not prepush, drives gate volume: about 20 to 25 precommits per
prepush.

ESTIMATE, not measured: reusing a pass for a tree or for a step's unchanged
inputs returns 15 to 30 core-hours a day of the about 300 the host spends.

## What the figures do not tell

- How many of the 462 runs printed `precommit: passed on tree` (`FR-1113`
  skip). The log count includes them, so the share of runs that did work is
  not known. Measure next: count logs with that line per day, and the tree
  hash of each run, to split exact repeats (this change) from runs on a new
  tree whose steps read unchanged files (`cache-a-step-pass-by-its-inputs`,
  `testing/FR-1186`).
- Whether the RESHER checkout on the host runs Lagrange code with `FR-1113`.
  The RESHER precommits above may predate its pin of that code.
- Per-step time inside RESHER precommits: its logs carry no step table, only
  ExUnit `Finished in` and credo times.

## Reading

If most of the volume is new trees, the next gain is the per-step key of
`testing/FR-1186` and the test-closure key of `testing/FR-003` for the
expensive ExUnit runs, not a wider tree match here.
