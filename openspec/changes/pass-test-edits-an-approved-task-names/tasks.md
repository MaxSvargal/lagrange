## 1. Task-owned test edits (`verification/FR-1596`)

- [ ] 1.1 Write `verification/FR-1596/S1` to `S3` first in `packages/gatehouse/test/gatehouse/source_rules/test_integrity_task_test.exs` over a git fixture whose base holds an approved change with a task naming a test file; S1 is red on the base, where every rewrite blocks an agent. Then add the ownership reader (design D1) to `gatehouse_openspec`, read the `Change:` and `Task:` trailers of the lane's commits and of the message in `Gatehouse.SourceRules.TestIntegrity` (design D2), pass the change and task from `Gatehouse.OpenSpec.TaskCommit` to the step, and make the PreToolUse guard defer an owned finding to the `commit-msg` hook (design D3). Fault-injection plan: read the task from the worktree's `tasks.md` instead of the base (caught by S3); check only the newest commit's trailers (caught by S2); accept a draft change (caught by S3). {tokens: 80000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/source_rules/test_integrity_task_test.exs test/gatehouse/source_rules/test_integrity_test.exs` green (run on 178).

## 2. Removals need their own words (`verification/FR-1597`)

- [ ] 2.1 After 1.1, write `verification/FR-1597/S1` to `S3` first in the same file; S2 and S3 are the guard and pass on the base, S1 is red there. Then read the `{removes_tests: PATH}` tag and the removal-verb sentence of the owning task (design D4) and open the review item of `verification/FR-1044` on a pass. Fault-injection plan: let any owned file lose assertions (caught by S2); let `test_edits:` excuse a deletion (caught by S3); match the removal verb anywhere in the task, not in the sentence naming the path (caught by S2, whose task says "remove the duplicate setup" about another file). {tokens: 50000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/source_rules/test_integrity_task_test.exs` green (run on 178).

## 3. The refusal recipe (`verification/FR-1598`)

- [ ] 3.1 After 2.1, write `verification/FR-1598/S1` and `S2` first in the same file, then build the refusal text of design D5 from the owners found in 1.1. Fault-injection plan: name the person commit first (caught by S1's order check); list draft changes as owners (caught by S2 with a draft naming the file). {tokens: 30000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/source_rules/test_integrity_task_test.exs` green (run on 178).

## 4. Grants (`verification/FR-1599`)

- [ ] 4.1 After 1.1, write `verification/FR-1599/S1` to `S3` first in `packages/gatehouse/test/gatehouse/source_rules/test_integrity_grant_test.exs` over a fixture `.gatehouse.exs` with one grant on the base, then read `integrity: [grants:]` and the `Grant:` trailer in `Gatehouse.SourceRules.TestIntegrity` (design D6). Fault-injection plan: read the grant from the worktree's `.gatehouse.exs` (caught by a fixture whose diff adds the grant, in S2); ignore the actor (caught by S2); ignore `expires` (caught by S3). {tokens: 40000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/source_rules/test_integrity_grant_test.exs` green (run on 178).
- [ ] 4.2 {orchestrator: make the train commit a refused test edit itself only under a grant} After 4.1 lands, change the train's hand-to-a-person path so that it commits a lane's refused test patch with `Grant: ID` when a grant on the base covers every finding, and hands it to a person otherwise; it never writes `Approved-By: person` or `Person:`. Verify with the train's dry run on one covered and one uncovered patch. {tokens: 20000} {no-behavior: orchestrator tooling outside the repository; the rule is graded by 4.1} {tier: standard}

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate pass-test-edits-an-approved-task-names --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
