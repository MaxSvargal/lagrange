## Why

`boundary.packages` is the longest step of a whole-tree gate run, and
its time is compile, not checking. `Ops.Gates.Runs.boundary_packages/2`
runs `mix compile --force` in every covered package, side by side, so
that the Boundary compiler sees every module again and prints its
warnings.

- `mix precommit --all` took 203 s wall at load 7; `boundary.packages`
  alone took 199.9 s of it and every other step ran beside it
  (MEASURED 2026-11-05, run 1 of 3).
- Over 2026-10-28 to 11-05 the catch ledger holds 1,108 precommit runs
  of the step (median 13.1 s, p90 54 s, 9.2 h in all) and 116 prepush
  runs (median 87 s, p90 428 s, 5.2 h). Together it is the second
  largest gate cost after the affected tests.
- A no-op `mix compile` already runs the Boundary compiler: it rewrites
  each package's `compile.boundary_references` every time (see
  `keep-a-no-op-compile-from-rewriting-the-build`), so the references it
  checks are on disk without a forced recompile.

## What Changes

- The step compiles each package without `--force` and reads the
  Boundary warnings Boundary prints from its stored references. A
  package forces a recompile only when the non-forced run cannot report
  (its manifest is missing or from another Boundary version).

## Non-Goals

- Rust, or a Boundary check of our own. The checks stay Boundary's.
- Changing which packages the step covers.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1054`.

## Impact

- `lagrange_ops`: `Ops.Gates.Runs.boundary_packages/2`.

## Consumers

- Axonn, Reelsberry, RESHER: no edit. Cost: none.
