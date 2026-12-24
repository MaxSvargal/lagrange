## 1. Declared test edits

- [ ] 1.1 Write `verification/FR-1389/S1` to `S3` first in `packages/gatehouse/test/gatehouse/source_rules/test_integrity_declared_test.exs` over a git fixture whose base holds a change that declares a test file; S1 and S2 are red on the base. Then read the declaration on the base in `Gatehouse.SourceRules.TestIntegrity` and report a declared finding with its review item. Oracle: a reader of the worktree's `tasks.md` passes S3. {tokens: 80000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/source_rules/test_integrity_declared_test.exs test/gatehouse/source_rules/test_integrity_test.exs` green, S1 and S2 red on the base.

## 2. Undeclared weakening

- [ ] 2.1 After 1.1, write `verification/FR-1390/S1` and `S2` first in the same file, then name the file and the covering declaration in the refusal. Oracle: a rule that excuses every file of a change that declares one passes S1. {tokens: 40000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/source_rules/test_integrity_declared_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 Before 1.1 lands, count the loop runs refused by `test_integrity` in the last 72 h on the RESHER and Lagrange watches, split by whether the change's tasks name the file, and record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the query are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate accept-the-test-edits-a-change-declares --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
