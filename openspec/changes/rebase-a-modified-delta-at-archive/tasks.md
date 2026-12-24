## 1. The rebase (`verification/FR-1384`)

- [ ] 1.1 Write `verification/FR-1384/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/rebase_deltas_test.exs` over git fixtures with a living spec and a change's delta committed at different points; red on the base. Then add `mix gatehouse.openspec.rebase_deltas` (design D1 to D3). Verify the new test and the delta parser tests. Oracle: using today's living text as base fails S1. {tokens: 45000} {tier: standard}

## 2. Callers

- [ ] 2.1 After 1.1, call it from `Lagrange.Loop.Finish.archive/3` before `openspec archive` (design D4), with a case in `packages/lagrange_loop/test/lagrange/loop/finish_archive_test.exs` where the rebase refuses and the change stays open. Verify the file. Oracle: archiving after a refusal fails the case. {tokens: 20000}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate rebase-a-modified-delta-at-archive --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
