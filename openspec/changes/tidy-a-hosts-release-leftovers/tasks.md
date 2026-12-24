## 1. The tidy

- [ ] 1.1 Write `deployment/FR-2046/S1` to `S3` first in `packages/lagrange_host/test/release_tidy_test.exs`, with the temp layout and stubbed `systemctl` of `release_rollback_depth_test.exs`, driving `release.sh tidy` over a layout with staged and sealed releases and a build tree; red on the base, where no `tidy` command exists. Then add `cmd_tidy` by design D2, D3 and D5 (`valid_sha`, the sealed-twin check, the kept envs from `setting BUILD_ENVS` defaulting to `prod test`, the build lock) and add `tidy` to the usage header. Verify S1 to S3 and `mix test test/release_tidy_test.exs test/release_script_test.exs test/release_rollback_depth_test.exs`. Oracle: the directory listing after `tidy`; removing a staged copy with no sealed twin fails S1. {tokens: 35000} {tier: standard}
  Fault-injection plan: drop the sealed-twin check; S1 fails on `releases/D`.
- [ ] 1.2 After 1.1, write `deployment/FR-2046/S4` first in `packages/lagrange_host/test/deploy_tidy_test.exs`, running `deploy.sh` against stub `release.sh` and `sudo`, as existing deploy tests do; red while `deploy.sh` never tidies. Then call `in_build ... release.sh tidy` after a good cutover with `|| say WARNING`, by design D2 and D4. Verify S4 and the existing `host_deploy_*_test.exs`. Oracle: the stub's call log and `deploy.sh`'s exit status. {tokens: 25000} {tier: standard}
  Fault-injection plan: remove `|| say WARNING`; S4 fails on the exit status.
- [ ] 1.3 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate tidy-a-hosts-release-leftovers --strict`. Verify each exits 0. {tokens: 5000} {tier: standard}

## 2. Hosts

- [ ] 2.1 {orchestrator: deploy Reelsberry and Axonn on host 130 and read `/opt/<product>` sizes} Verify `releases/` holds no sealed twin, the build trees hold only kept envs, and the free space rose. {no-behavior: reading the deployed host} {tokens: 3000} {tier: standard}
