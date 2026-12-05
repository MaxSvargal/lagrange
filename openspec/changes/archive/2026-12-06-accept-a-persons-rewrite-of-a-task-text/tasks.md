## 1. The person commit reader

- [x] 1.1 Write `verification/FR-1423/S1` to `S6` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_person_test.exs` over a temporary repository with a base commit, a person commit and an agent commit (`GIT_COMMITTER` trailers set by `git commit -m` with `--trailer`); red while S1 blocks. Then add `Gatehouse.Base.last_commit_trailers/3` (the last non-merge commit touching a path in the base..HEAD range, with its trailers and sha) and use it in `TaskLedger.judge/5` beside the SCR test. Fault-injection plan: `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex` -- skip the check that the working tree text equals the commit's text; S5 must fail. Second plan: same file -- drop the `Change:` trailer name comparison; S3 must fail. Third plan: `packages/gatehouse/lib/gatehouse/base.ex` -- read the first commit of the range instead of the last; S2 must fail. {tokens: 50000}
- [x] 1.2 Write the lost-task case S4 in the same test file and keep `kept(task, nil, ...)` outside the exemption; Fault-injection plan: `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex` -- let the person's commit also sanction a missing task; S4 must fail. {tokens: 15000}
- [x] 1.3 Name the accepted commit on the pass line of the step; oracle: S1 reads `person commit SHA`. Fault-injection plan: same file -- omit the sha from the line; S1 must fail. {tokens: 10000}

## 2. Docs and gates

- [x] 2.1 Update the `task_ledger` step's `fix:` text and `docs/agents/gates.md` row to say a commit with the full person trailer set of `verification/FR-1302` and `Change:` is a deliberate rewrite, ending any rule line with `(check: packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_person_test.exs)`; Fault-injection plan: the doc line -- delete the `(check:` tail; the doc rule step must fail. {tokens: 8000}
- [x] 2.2 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0 {tokens: 10000}
  Fault-injection: openspec/changes/accept-a-persons-rewrite-of-a-task-text/tasks.md -- none, a gate-run task changes no behavior
  Caught-by: openspec/changes/accept-a-persons-rewrite-of-a-task-text/tasks.md -- not applicable, the gates it names are the check
