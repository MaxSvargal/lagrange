# Static steps in the Lagrange prepush, 2026-11-14

Evidence for `testing/FR-1125` (a static step skips a project whose inputs
already passed; task 2.0 open, `slim-the-docker-tier` task 12.1 until it
moved here on 2026-11-16). Read-only analysis; nothing was changed.

## Figures

MEASURED 2026-11-14 on the loop host (16 cores) from the per-step tables of
the 12 most recent Lagrange `mix prepush` runs that wrote one:

| Step | Runs | Average | Shortest | Longest |
| --- | --- | --- | --- | --- |
| `boundary.packages` | 9 ran, 3 `passed earlier` | 738 s | 253 s | 1853 s |
| `sobelow` | 11 ran, 1 `passed earlier` | 566 s | 153 s | 1563 s |
| `affected` | 9 ran, 1 `passed earlier` | 689 s | 65 s | 2552 s |

In the green run `prepush-0d7a4bad` (3929 s in all), `boundary.packages`
took 1853 s, `sobelow` 1563 s and `affected` 1918 s: 5334 s of step time in
one run (steps overlap, so the sum exceeds the wall), against 1105 s for its other 28 steps together. Averages count the runs that ran.

Today a static step is either skipped whole (`passed earlier`, the worktree
ledger of `verification/FR-069`) or scans every project of `packages/*`: a
land tree that changes two packages still scans all of them.

## Reading

- `boundary.packages` and `sobelow` are what `FR-1125` covers: with a pass
  recorded per project input hash, a land tree runs only the projects whose
  files, lock, path dependencies, configuration or tool version changed.
  ESTIMATE, not measured: 5 to 10 core-hours a day of the about 300 the host
  spends.
- `affected` already selects tests from the diff (`testing/FR-003`); its
  spread of 65 to 2552 s mixes a varying test set with load. It needs no
  change here; its load share is evidence for
  `admit-loop-turns-by-measured-load`.
- The same step varies 7 to 10 times between runs of similar trees, so most
  of the long figures above are waiting for a core. Skipping projects cuts
  work; it does not by itself make a step's wall time predictable.

## Measure after task 2.0

Per run: projects scanned against projects skipped as passed on their hash,
for both steps, and the step's wall time beside the host's one-minute load.
