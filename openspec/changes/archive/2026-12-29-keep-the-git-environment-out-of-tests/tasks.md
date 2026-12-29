## 1. The test VM

- [x] 1.1 Write `testing/FR-9160/S1` first in `packages/gatehouse/test/gatehouse/tests/hermetic_git_test.exs`: a child VM under a caller's seven git location variables runs a path-less `git init --bare`; red on the base (the caller's `core.bare` turns `true`). Then add `Gatehouse.Tests.GitEnv.isolate/0` and call it from `Gatehouse.Tests.Recorder.attach/0`, moving the hermetic config of `testing/FR-1443` into it (design D1). Oracle: the same child run without `isolate/0` flips the caller to bare. {tokens: 40000} {tier: standard}
  Verify: `mix test test/gatehouse/tests/hermetic_git_test.exs test/gatehouse/base_ref_test.exs` in packages/gatehouse, 21 tests: base_ref_test passed, hermetic_git_test 2 passed after the oracle carried `GIT_DIR` alone (git refuses a bare init beside `GIT_WORK_TREE`); red on the base: the child printed all seven variables.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/git_env.ex -- `Gatehouse.Tests.GitEnv.isolate/0` deleted only the `GIT_CONFIG_*` variables, not `@location`.
  Caught-by: packages/gatehouse/test/gatehouse/tests/hermetic_git_test.exs -- testing/FR-9160/S1 (the child still saw all seven variables).

## 2. The source row

- [x] 2.1 Write `testing/FR-9161/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/test_hygiene_bare_init_test.exs`; S1 red on the base (no row). Then add the `git_init_bare_pathless` row (design D2), its seams in `ops/seams.exs`, its line in `docs/agents/testing-practices.md`, and the path in `packages/gatehouse/test/gatehouse/base_ref_test.exs:153`. Oracle: a pattern that accepts a quote as the end of the flags fails S2 on `"$remote"`. {tokens: 30000} {tier: standard}
  Verify: `mix test test/lagrange_gen/test_hygiene_bare_init_test.exs` in packages/lagrange_gen, 4 passed with `test_hygiene_git_init_test.exs`; S1 red on the base (no row); the row finds 0 (3253 test files read; its 8 hits are in the 4 seamed files) lines in the tree outside its seams.
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex -- removed the `--bare` lookahead from the list form of `@git_init_bare_pathless`.
  Caught-by: packages/lagrange_gen/test/lagrange_gen/test_hygiene_bare_init_test.exs -- testing/FR-9161/S2 (the non-bare `["init", "-q", "-b", "main"]` was reported).

## 3. The host

- [x] 3.1 Write `deployment/FR-2625/S1` and `S2` first in `packages/lagrange_host/test/loop_host_bare_checkout_test.exs`, each replaying the 2026-12-10 flip in a temporary directory; red on the base (no task, no `bare-ACCOUNT.txt`). Then add the repair and its naming task to `tasks/repo.yml` and `barecheckouts` to `lagrange-health-units` (design D3). {tokens: 40000} {tier: standard}
  Verify: `mix test test/loop_host_bare_checkout_test.exs` in packages/lagrange_host, 2 passed; red on the base.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units -- made `barecheckouts` print `repaired` without running the `git config` that repairs.
  Caught-by: packages/lagrange_host/test/loop_host_bare_checkout_test.exs -- deployment/FR-2625/S2 (`core.bare` still read `true`).
- [x] 3.2 Write `deployment/FR-2625/S3` first in `packages/lagrange_loop/test/lagrange/loop/health_pass/bare_checkout_test.exs`; red on the base (no module). Then add `Lagrange.Loop.HealthPass.BareCheckout` and wire it into `Lagrange.Loop.HealthPass`. {tokens: 20000} {tier: standard}
  Verify: `mix test test/lagrange/loop/health_pass/bare_checkout_test.exs` in packages/lagrange_loop, 2 passed; red on the base.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/bare_checkout.ex -- dropped the reason from an `unrepaired` finding's cause.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass/bare_checkout_test.exs -- deployment/FR-2625/S3.

## 4. Gates

- [x] 4.1 Run `openspec validate keep-the-git-environment-out-of-tests --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`, and converge the loop host role on 178. Verify each exits 0 and `/home/gate/loops/lagrange` reads `core.bare = false`. {no-behavior: gate runs and a converge} {tokens: 5000} {tier: gate} {no-behavior: moved to verify-finished-changes-on-their-hosts}
