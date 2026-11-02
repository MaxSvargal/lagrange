## 1. The provisioner role

- [x] 1.1 Feed `lagrange_provisioner_role` from the name table through `derive/7` and write one key per variable; verify `deployment/FR-199/S1`, `S2`, `S3`; oracle: a real ansible render holds `LAGRANGE_TENANT_DB_USERNAME=shop_provisioner` with no host variable.

## 2. The release environment

- [x] 2.1 Add `lagrange_env_differences`, name every conflict at once and report rows from the role; verify `deployment/FR-198/S1`, `S2`, `S3`; oracle: a check over two conflicts exits 2 naming both and printing no value.
- [x] 2.2 Report the ready unit in `lagrange-status`; verify `deployment/FR-198/S4`; oracle: an inactive unit fails with `mix host.logs <product>-ready.service` as its next command.

## 3. The check's verdict

- [x] 3.1 Add the `lagrange_check` callback and `LagrangeHost.CheckReport`; verify `deployment/FR-197/S1`, `S2`; oracle: `ansible-playbook` exits 0 with `failed=0` and `mix host.converge --check` raises.
- [x] 3.2 Make the refusals run for real; verify `deployment/FR-197/S3`, `deployment/FR-094/S8`; oracle: later roles do not run.
- [x] 3.3 Remove what a fresh container shows, the empty-stdin hang and the serving account read-back; verify `deployment/FR-096/S4`, `deployment/FR-197/S2`; oracle: a real `--check --diff` on a fresh container reaches the last role with no counted failure.

## 4. The registry role

- [x] 4.1 Delete the role and all that names it; verify `deployment/FR-196/S1`; oracle: `git grep` over the packages finds no `registry` role.
