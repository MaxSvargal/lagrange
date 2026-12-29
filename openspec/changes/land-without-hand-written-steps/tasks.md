## 1. The landing (`landing/FR-010`, `landing/FR-011`)

- [ ] 1.1 Set the hooks in every landing command and run the commit hook's guards over the range; `landing/FR-010/S1` and `S2` in `packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs`. {tokens: 20000} {tier: standard}
- [ ] 1.2 Answer a dry run per branch, leave a red branch out and hold a branch by patch id; `landing/FR-011/S1` to `S3` in the same file. {tokens: 40000} {tier: standard}

## 2. The loop (`coding-loop/FR-12417`, `coding-loop/FR-12416`)

- [ ] 2.1 Name the run in each commit a landing makes, heal each such commit, and keep one item; `coding-loop/FR-12417/S1` to `S3` in `packages/lagrange_loop/test/lagrange/loop/heal_unpushed_test.exs`. {tokens: 30000} {tier: standard}
- [ ] 2.2 Read the session's record before a run counts as silent; `coding-loop/FR-12416/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/silent_run_test.exs`. {tokens: 20000} {tier: standard}

## 3. The tree check (`verification/FR-10637`)

- [ ] 3.1 Take the newer base; `verification/FR-10637/S1` in `packages/gatehouse_openspec/test/gatehouse/open_spec/pre_push_tree_check_test.exs`. {tokens: 10000} {tier: standard}

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `openspec validate land-without-hand-written-steps --strict` and `mix gatehouse.openspec.check`; each exits 0. {tokens: 3000} {tier: standard}
