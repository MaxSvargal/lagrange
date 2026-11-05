## 1. Wording

- [ ] 1.1 After `split-the-flow-runtime-from-agent-words` archives, run `openspec validate describe-the-engine-examples-in-words --strict` and `mix gatehouse.openspec.ids`; fix what they report in `specs/engine/spec.md`. Verify both exit 0. Oracle: a delta whose scenario list drops `engine/FR-562/S3` fails the archive with "missing scenario", which `openspec archive` names.
  {no-behavior: spec wording; no logic}
- [ ] 1.2 Archive this change in the order after `split-the-flow-runtime-from-agent-words`, then run `mix openspec.check`. Verify it reports neither `Shop.MonthClose` nor `Shop.ReferenceCapture`, and `ops/baselines/spec_refs.baseline` has no row for either. Oracle: leaving one `GIVEN` unedited makes the spec-reference check name that module.
  {no-behavior: an archive and a check run; no logic}

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate describe-the-engine-examples-in-words --strict`.
  {no-behavior: gate runs; no logic}
