## 1. Specs

- [x] 1.1 Re-point `platform/FR-012`, `platform/FR-031`, `verification/FR-050` and `verification/FR-067` at `gatehouse.graph`. Verify: `git grep` finds none of the five drift names under `openspec/specs` after archive.
  {no-behavior: spec wording only}

## 2. Baseline

- [x] 2.1 Delete the five drift rows of `ops/baselines/spec_refs.baseline`. Verify: `mix openspec.check` passes.
  {no-behavior: baseline rows only}
