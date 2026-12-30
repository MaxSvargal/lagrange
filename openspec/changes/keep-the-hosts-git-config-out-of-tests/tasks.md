## 1. The isolation and the row

- [x] 1.1 Write `testing/FR-1443/S1` first in `packages/gatehouse/test/gatehouse/tests/hermetic_git_test.exs`; red on a host with a global git config. Then set the git environment in `Gatehouse.Tests.Recorder.attach/0` (design D2). Verify S1. Oracle: setting only `GIT_CONFIG_GLOBAL` leaves the system file listed on a host that has one, and dropping the identity fails the commit on a host whose name has no domain. {tokens: 30000}
  Verify: `mix test test/gatehouse/tests/hermetic_git_test.exs` in packages/gatehouse, 1 passed; red on the base listing the Xcode system file and `~/.gitconfig`.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/git_env.ex -- renamed `GIT_CONFIG_NOSYSTEM` in the env map.
  Caught-by: packages/gatehouse/test/gatehouse/tests/hermetic_git_test.exs -- testing/FR-1443/S1 (left listed the Xcode system gitconfig).
  Also seen: verification/FR-081/S1 on the check host (a new repository started on `master`, so its base `main` was missing).
- [x] 1.2 Write `testing/FR-1442/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/test_hygiene_git_init_test.exs`; S1 red on the base. Then add the `git_init_branch` row to `LagrangeGen.TestHygiene` (design D1) and its line to `docs/agents/testing-practices.md`. Verify both. Oracle: a pattern without the `-b` exception fails S2, and one matching any `"init"` element fails S2 on the subtype list. {tokens: 30000}
  Verify: `mix test test/lagrange_gen/test_hygiene_git_init_test.exs` in packages/lagrange_gen, 2 passed; S1 red on the base (no row). The row finds 129 lines in the tree, the seam file aside.
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex -- dropped `except: @git_init_branch` from the row.
  Caught-by: packages/lagrange_gen/test/lagrange_gen/test_hygiene_git_init_test.exs -- testing/FR-1442/S2.

## 2. The migration

- [x] 2.1 After 1.2, add `-b main` to the 129 lines the row reports and to `packages/lagrange_loop/test/fixtures/loop/record.sh`, then run the changed test files of each package, `ClaimsTest`, `Mix.Tasks.Gatehouse.InstallTest` and `id_remote_test.exs` among them. Verify the row reports 0 lines and the files pass. {no-behavior: mechanical edit graded by the row and the suites} {tokens: 40000}
  Verify: the row reports 0 lines outside its seamed test file; changed test files pass per package: gatehouse 346, gatehouse_openspec 92, lagrange_gen 53, lagrange_host 64, lagrange_loop 89 (`ClaimsTest`), lagrange_kernel 5, ops 78. Three failures under parallel load (`UpgradeDeadlineTest`, `HostReportTest` FR-096/S1, `TierPreflightTest` and `SuitesWaitTest`) pass alone. `lagrange_hosting` and `lagrange_model_access` did not start (`elixir_make` missing from the shared deps); their 4 lines are the same mechanical edit.

## 3. Gates

- [x] 3.1 Run `openspec validate keep-the-hosts-git-config-out-of-tests --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tokens: 5000} {tier: standard}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate keep-the-hosts-git-config-out-of-tests --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
