## 1. Base findings at the commit gate (`gates/FR-1586`)

- [ ] 1.1 Write `gates/FR-1586/S1` to `S4` first in `packages/gatehouse/test/gatehouse/commit_gate_base_findings_test.exs` {tier: standard}
  over a two-commit fixture repository with the gatehouse hooks; S1 is red on the base, where the commit is refused.
  Then, in the hook path of `testing/FR-1344`, split each red static step's findings by the diff from the merge base,
  grade the untouched ones against the step on the merge base's tree (its key in the record, else one run there), print
  each base finding, note it with `Gatehouse.LaneReport.note(root, "base-finding", line)`, and record a warned verdict
  when only base findings remain.
  Verify: the file passes, and the existing tests of the hook gate still pass.

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate let-a-task-commit-pass-on-reds-its-base-already-has --strict`. Verify each exits 0. {no-behavior: gate runs} {tier: standard}
