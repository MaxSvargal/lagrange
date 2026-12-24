## 1. Trace and compare

- [ ] 1.1 Add `Gatehouse.Tests.Tracer` over a `:trace` session with return and exception traces, `max_calls` and `:off_heap`, and its attach call in `LagrangeTestKit.start/1` on `GATEHOUSE_TRACE`; verify `testing/FR-1017/S5`; oracle: attaching without checking the variable traces in S5's second run.
- [ ] 1.2 Add `mix gatehouse.behaviour --base REF`: touched `:def` functions from `Gatehouse.Mutation.Scope.select/2`, the reaching tests from `Closure` and `Affected --since`, two base runs in a scratch worktree and one on the working tree with a fixed seed and `--max-cases 1`, calls keyed by test, function and index, the drops by reason, and the query counts; verify `testing/FR-1017/S1`, `S2`, `S3`, `S4` and `S6`; oracle: running the base once instead of twice keeps S3's calls and fails S3.

## 2. Rule

- [ ] 2.1 Report a rule whose paths match `mutation: [sources:]` without the `behaviour` check, and run the task in `mix gatehouse.openspec.rule check` for a rule with it; verify `verification/FR-1023/S1` and `S2`; oracle: reading production paths from `source_dirs` reports S1's `test/**` rule. {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate prove-a-refactor-keeps-behaviour --strict`.
