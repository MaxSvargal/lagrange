## 1. The readers

- [x] 1.1 Write `S1` in `packages/lagrange_loop/test/lagrange/loop/settle_test.exs`, `S2` in `steward_ask_rules_test.exs` and `S3` in `blocked_check_test.exs`, each tagged with its scenario id and red on the base. Then move `Settle.tasks/3`, `Steward.AskRules.tasks/2` and `Blocked.landed?/3` onto `Gatehouse.OpenSpec.Tasks.line/1`, with `:in_progress` read as open, and delete `@task_line`, `@task` and the two inline regexes. Verify the three scenarios and the three modules' suites green. Oracle: reading `:in_progress` as ticked makes `S1` close the ask and fail. {tokens: 30000}
  Fault-injection: `Settle` dropping lines whose box is `:in_progress`.
  Caught-by: `coding-loop/FR-2045/S1`.

## 2. The rule

- [ ] 2.1 After 1.1, add a source rule to `.gatehouse.exs` that refuses a regex literal matching `- \[` in `packages/lagrange_loop/lib`, and verify `mix gatehouse.source_rules` exits 0 on the branch and names the line when one of the deleted regexes is put back. {tokens: 15000}
  The module `Ops.Gates.SourceRules.TaskLineReader` is on the branch; listing it in `.gatehouse.exs` is a protected-path edit left to a person (dropped from land/queue-1202, 2026-12-02).

## 3. Gates

- [ ] 3.1 Run `mix precommit`, the `lagrange_loop` suite, `mix gatehouse.openspec.check` and `openspec validate read-the-loops-task-lines-through-one-parser --strict`; each exits 0. {no-behavior: gate runs} {tokens: 8000} {tier: standard}
