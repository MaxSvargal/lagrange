## 1. The gates' mirror

- [ ] 1.1 After `declare-the-estate-and-check-every-connection` task 1.2, write `testing/FR-1234/S4` first in `packages/gatehouse/test/gatehouse/base_mirror_test.exs` over a temporary checkout with bare repositories as `server` and `origin` and an estate named by `LAGRANGE_ESTATE`; it is red on the base, where the upstream is used. Then resolve the mirror from `Gatehouse.Estate` in `Gatehouse.Base.mirror/2` (design D1) and name the source and the fallback reason in the base line. Verify S1 to S4 and the existing base tests. Oracle: an estate source that ignores a missing remote fails the second run of S4 with a `server` ref that does not exist; one that reads the upstream first passes S1 to S3 and fails S4. {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/base_mirror_test.exs test/gatehouse/base_mirror_ahead_test.exs test/gatehouse/gates_base_refresh_test.exs`
- [ ] 1.2 After 1.1, write `verification/FR-1186/S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_base_test.exs`; it is red on the base. Then let `mix gatehouse.lane.new` ask `Gatehouse.Base` for the mirror ref and print it with its source. Verify S1 to S3. Oracle: a lane cut from `@{upstream}` starts 12 commits behind in S3. {tokens: 20000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/lane_new_base_test.exs`

## 2. Handback and import

- [ ] 2.1 After 1.1 and the tasks of `import-a-pass-from-its-seat-and-find-the-agent-cli`, write `testing/FR-1285/S4` first in `packages/gatehouse/test/gatehouse/pass_import_seat_test.exs` with a fake `ssh` and an estate; it is red on the base, where an estate host name is not a target. Then resolve `--from-prepush` through the estate and add the seat search of design D3 to `Gatehouse.PassImport`. Verify S1 to S4. Oracle: a search that takes the first ledger holding the commit without the tree check imports a row of another tree; one SSH call per seat fails S4's call count. {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/pass_import_seat_test.exs test/gatehouse/pass_import_test.exs`
- [ ] 2.2 After 2.1, write `testing/FR-1211/S3` first in `packages/gatehouse/test/gatehouse/handback_test.exs` with a recording host seam; it is red on the base. Then take the host and seats in `Gatehouse.Handback.Host` from the estate, let `handback:` keys override, and honour `handback: false` (design D2). Verify S1 to S3 and FR-1285/S3. Oracle: merging the keys with the estate winning calls `op@host.test` in S3's second run; treating `false` as absent calls a host in the third. {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/handback_test.exs`

## 3. Ahead item

- [ ] 3.1 After 1.1 and the tasks of `wake-the-orchestrator-when-local-main-is-ahead-of-the-mirror`, write `coding-loop/FR-595/S4` first in `packages/lagrange_loop/test/lagrange/loop/base_ahead_test.exs`; it is red on the base, where no `handback:` means no item. Then take the mirror remote from `Gatehouse.Base`'s estate resolution in the ahead check. Verify S1 to S4. Oracle: reading `origin/main` from the upstream counts the wrong commits in S4. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/base_ahead_test.exs`

## 4. Consumers

- [ ] 4.1 After `declare-the-estate-and-check-every-connection` task 1.2, write `verification/FR-058/S6` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/consumers_test.exs` with a temporary pointer and host copy; it is red on the base, where `../gone` is read. Then derive consumer roots from the estate's pins in `Gatehouse.OpenSpec.Consumers` and pass over host-absent consumers under the host copy (design D4). Verify S1 to S6. Oracle: reading `consumer_roots:` as well as the estate prints `not checked: ../gone`; dropping the host-copy condition prints `not checked` in S6's second run. {tokens: 30000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/consumers_test.exs`

## 5. Loop CLI on the host

- [ ] 5.1 After `declare-the-estate-and-check-every-connection` task 2.1, write `deployment/FR-466/S1` to `S3` first in `packages/lagrange_host/test/loop_cli_wrapper_test.exs` with a temporary root, a stub `lagrange-as` and a stub `mix`; S1 is red on the base. Then add the environment file and `EnvironmentFile=` to the role and `Lagrange.Loop.ServiceUnit`, and the `lagrange-loop` script, its install task and its refusal (design D5). Verify S1 to S3 and the existing unit tests. Oracle: a wrapper that runs `mix` before changing directory prints the caller's directory in S1; a unit that keeps its `Environment=` lines fails S3. {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_cli_wrapper_test.exs test/loop_repo_env_test.exs`
- [ ] 5.2 After 5.1 and `declare-the-estate-and-check-every-connection` task 4.3, write `deployment/FR-466/S4` first in `packages/lagrange_host/test/platform_check_host_test.exs`; it is red on the base. Then add the `cli:HOST` row and its host-script readings. Verify S4. Oracle: a row that checks only the wrapper passes a host missing an environment file. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/platform_check_host_test.exs`

## 6. Lagrange's own configuration

- [ ] 6.1 After 2.2 and 4.1, and once the host repository's estate is converged and `mix lagrange.platform check --repo lagrange` on the orchestrator's workstation prints `ok upstream:lagrange` and `ok remote:lagrange`, remove `handback: [host:, path:]` and `openspec: [consumer_roots:]` from Lagrange's `.gatehouse.exs` (`handback: [remote:]` too when the estate's `remotes` names the same remote). Verify `mix gatehouse.openspec.check` prints the same consumer findings as before the removal and `mix lagrange.platform check --repo lagrange` prints no `address:lagrange` row. {no-behavior: configuration removal; the behaviour is covered by 2.2 and 4.1} {tier: standard}
  Verify: `mix gatehouse.openspec.check`; `mix lagrange.platform check --repo lagrange`

## 7. Gates

- [ ] 7.1 Run `mix precommit`, `openspec validate take-the-mirror-and-seat-from-the-estate --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`; oracle: each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
  Verify: the four commands exit 0
