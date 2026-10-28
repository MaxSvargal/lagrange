## Context

Each requirement keeps its id and scenario ids; only the names of deleted
modules and files change, plus what the ceiling rule does today.

## Decisions

- D1. `platform/FR-031` says the drift is reported, not failing:
  `Gatehouse.Graph`'s `ceiling` rule is reported by
  `mix gatehouse.graph --check`, as a baseline is (`testing/FR-059`).
- D2. `verification/FR-050/S3` names `compile_connected.tsv`, the
  remaining `ops/baselines/*.tsv` with a merge-driver hint, so the
  scenario still describes a row-keyed baseline in this repository.
- D3. `verification/FR-067/S3` keeps its title, which archive matches
  scenarios by, and describes Axonn's `graph: [root:]`; Lagrange has none.

## Risks / Trade-offs

- None beyond wording: no check or test changes.
