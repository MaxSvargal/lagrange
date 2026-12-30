## 1. The landing (`landing/FR-010`, `landing/FR-011`)

- [x] 1.1 Set the hooks in every landing command and run the commit hook's guards over the range; `landing/FR-010/S1` and `S2` in `packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs`. {tokens: 20000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/hotfix_land.ex:512 -- the landing no longer installs the hooks of the clone
  Caught-by: packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs:144 -- a landing in a fresh clone sets the hooks of the clone
- [x] 1.2 Answer a dry run per branch, leave a red branch out and hold a branch by patch id; `landing/FR-011/S1` to `S3` in the same file. {tokens: 40000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/hotfix_land.ex -- the branch that turns the batch red is kept in it
  Caught-by: packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs:196 -- a red branch stays out and the others land

## 2. The loop (`coding-loop/FR-12435`, `coding-loop/FR-12434`)

- [x] 2.1 Name the run in each commit a landing makes, heal each such commit, and keep one item; `coding-loop/FR-12435/S1` to `S3` in `packages/lagrange_loop/test/lagrange/loop/heal_unpushed_test.exs`. {tokens: 30000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the heal asks for a `Change:` trailer again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/heal_unpushed_test.exs -- a landing's own commit heals
- [x] 2.2 Read the session's record before a run counts as silent; `coding-loop/FR-12434/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/silent_run_test.exs`. {tokens: 20000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:1739 -- the session record is not read
  Caught-by: packages/lagrange_loop/test/lagrange/loop/silent_run_test.exs -- a long turn that writes opens no item

## 3. The tree check (`verification/FR-12276`)

- [x] 3.1 Take the newer base; `verification/FR-12276/S1` in `packages/gatehouse_openspec/test/gatehouse/open_spec/pre_push_tree_check_test.exs`. {tokens: 10000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.tree_check.ex:85 -- the base is always the upstream
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/pre_push_tree_check_test.exs:122 -- the scope base is the newer of the ref and its upstream

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `openspec validate land-without-hand-written-steps --strict` and `mix gatehouse.openspec.check`; each exits 0. {tokens: 3000} {tier: standard}
