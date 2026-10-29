## 1. Rehearsals

- [x] 1.1 `LagrangeHost.Molecule.run/4` names its container per run, lets Docker pick the ssh port and removes only its own container; every scenario and the docker tests use it. Verify: test keyed `deployment/FR-098/S4`; oracle: the docker calls the fake runner records.
  - Decided 2026-10-29: the name is `lagrange-molecule-<scenario>-<os pid>-<unique>`; the port comes from `docker port NAME 22/tcp` after `-p 127.0.0.1::22`, unless `:port` is passed. The docker tests run async.
  - Decided 2026-10-29: the scenarios' inventory alias `axonn-lima` stays: the connection goes by `LIMA_SSH_PORT`, and the alias is only a name inside each run.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/molecule.ex -- removed the fixed `axonn-lima` instead of the run's container
  Caught-by: packages/lagrange_host/test/host_logs_test.exs -- deployment/FR-098/S4 -- two runs use their own container and port

## 2. Kernel roles

- [x] 2.1 The accounts role creates build and cutover accounts and writes `/etc/<product>/accounts.env`; storage, alerting, confinement, drift and firewall read a defaulted `axonn_accounts`. Verify: the kernel-only scenario's verify.
  - Decided 2026-10-29: per-product roles read `lagrange_product_accounts` (the inventory's `axonn_accounts` for the first product, else `<p>`, `<p>-ci`, `<p>-deploy`); host-wide roles default `axonn_accounts` the same way.
  - Decided 2026-10-29: the accounts role also writes `/etc/sudoers.d/<p>-cutover`, limited to the product's unit operations and `reload caddy.service`, validated by `visudo`. The storage role's serving-link copy chowns to the cutover account by name.
  - Operator: axonn drops its `runtime` role's `accounts_env` task and its own cutover sudoers when it takes this pin.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/accounts/defaults/main.yml -- dropped the build account from `axonn_service_accounts`
  Caught-by: packages/lagrange_host/test/host_kernel_only_molecule_test.exs -- deployment/FR-098/S1 -- a kernel-only product converges twice to no change, with its serve, build and cutover accounts
- [x] 2.2 Manifest `vars:` reach `extensions.yml`, read without `Code.eval_file`. Verify: test keyed `deployment/FR-098/S2`.
  - Decided 2026-10-29: `roles.exs` is parsed with `Code.string_to_quoted!/2` and accepted as literals only (maps, lists, tuples, strings, atoms, numbers, aliases, `~w`); anything else raises naming the file. Each var is written as one JSON line, which YAML reads as the same value.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/playbook.ex -- `extensions.yml` written from the parts alone
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/host_playbook_test.exs -- deployment/FR-098/S2 -- only a product with hosting turns on hosting's checks
- [x] 2.3 Hosting's env asserts, capability check, slot ask, wait-ready ask and caddy ask lines run only when hosting's vars turn them on. Verify: the `products` scenario without the three maintenance lines; the hosting playbook test.
  - Decided 2026-10-29: the kernel gates are `lagrange_release_env_required` (lines the env file must carry), `axonn_platform_capabilities` and `lagrange_slot_ready_ask`, each defaulted off in the platform role; hosting's manifest sets all three to today's values. The capability check's slice is `<product>.slice`.
  - Decided 2026-10-29: a slot is ready when `/_axonn/serving` answers 200; with an ask set, the wait-ready unit polls the ask and accepts any HTTP answer, as before.
  - Operator: axonn regenerates `group_vars/all/extensions.yml` (`mix lagrange.host.playbook`) when it takes this pin, or its converge stops checking the maintenance lines.
  Fault-injection: packages/lagrange_hosting/priv/ansible/roles/roles.exs -- removed the manifest's `vars:` (same oracle as 2.2: the derived file loses the three gates)
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/host_playbook_test.exs -- deployment/FR-098/S2 -- only a product with hosting turns on hosting's checks
- [x] 2.4 `release.sh` probes a sandbox only when the probe unit exists, and checks the edge ask only when `AXONN_EDGE_ASK` is set. Verify: `release_probe_test.exs`.
  - Decided 2026-10-29: the probe is gated on `systemctl cat axonn-probe@.service`, which only hosting's `builder_platform` installs. `AXONN_EDGE_ASK` comes from the environment or `product.env`; the slot's ask is `READY_ASK` in the slot env, written only when `lagrange_slot_ready_ask` is set.
  - Decided 2026-10-29: the deploy marker is `/run/axonn-deploy/<product>/active`; the alert reads the newest of every product's marker.
  Fault-injection: packages/lagrange_host/priv/bin/release.sh -- removed the probe unit guard
  Caught-by: packages/lagrange_host/test/release_probe_test.exs -- deployment/FR-098: a host without the probe unit -- the deploy switches without probing a sandbox
- [x] 2.5 `axonn_alert_escrow` has a default. Verify: the alerting role's defaults.
  - Decided 2026-10-29: the default is `{{ axonn_repo_root }}/ops/secrets/platform.sops.yaml`, the file the accounts role's restore already reads; `axonn_alert_deploy_user` is gone, since every product's cutover account gets its own marker directory.
  - Operator: the healthchecks task reads the escrow, so it runs only against a host with the operator's SOPS key; not run here.
- [x] 2.6 The objects sync and the backup key's read grant cover every product's bucket; the deploy silence covers every product. Verify: test keyed `deployment/FR-098/S5`.
  - Decided 2026-10-29: `axonn_backup_object_buckets` lists the first product's bucket, then `<p>-assets` for each other product. The first keeps `crypt:objects` (restore and drill unchanged); another goes to `crypt:objects-<bucket>`. A bucket the backup key does not see is skipped and logged, so a product without objects does not fail the sync; a listing that fails still does.
  - Decided 2026-10-29: the objects role still creates the first product's bucket only; a product that keeps objects creates its own, and the grant covers each bucket that exists.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/backups/templates/axonn-objects-sync.j2 -- synced only the first bucket
  Caught-by: ops/test/platform/backups_container_test.exs -- deployment/FR-098/S5 -- every product's objects are synced

## 3. Deploy and starter

- [x] 3.1 `priv/bin/deploy.sh` and `host.deploy`'s fallback to it. Verify: test keyed `deployment/FR-098/S3`.
  - Decided 2026-10-29: `host.deploy` and `host.rollback` run the product's `ops/host/deploy.sh` when it exists, else Lagrange's with `LAGRANGE_PRODUCT` set; on the host the script is the build checkout's `deps/lagrange/packages/lagrange_host/priv/bin/deploy.sh`, run as `sudo -n env LAGRANGE_PRODUCT=<p> ...`. It builds as the build account (in `<p>-build.slice` when that exists) and activates as the cutover account, both read from `/etc/<p>/accounts.env`.
  - Operator: a real deploy of a kernel-only product with the generic script, and the ssh account's sudoers entry for it; not run here (no real host).
  Fault-injection: packages/lagrange_host/lib/lagrange_host.ex -- ran Lagrange's script without `LAGRANGE_PRODUCT`
  Caught-by: packages/lagrange_host/test/host_report_test.exs -- deployment/FR-098/S3 -- a product without a deploy script deploys with Lagrange's
- [x] 3.2 The starter writes `config/prod.exs` with `Swoosh.ApiClient.Req`. Verify: `Ops.Starter` check.
  Fault-injection: packages/lagrange_kernel/priv/templates/starter/config/prod.exs.eex -- removed
  Caught-by: packages/lagrange_kernel/test/mix/tasks/lagrange_kernel_install_test.exs -- writes the declaration, boot, repo, Note and the summarize pipeline

## 4. Kernel-only scenario

- [x] 4.1 A molecule scenario for a product modelled on Reelsberry: converge, idempotence, verify. Verify: test keyed `deployment/FR-098/S1`.
  - Decided 2026-10-29: the `kernel_only` scenario converges product `reels` with the accounts role, the storage release layout and the platform env with an env template carrying only `LAGRANGE_PRODUCT`; `proc_hidepid` is skipped, as in `products`, since a container cannot remount `/proc`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/accounts/defaults/main.yml -- dropped the build account from `axonn_service_accounts`
  Caught-by: packages/lagrange_host/test/host_kernel_only_molecule_test.exs -- deployment/FR-098/S1 -- a kernel-only product converges twice to no change, with its serve, build and cutover accounts
- [x] 4.2 The gateway AppArmor unit in the molecule image, or an Operator bullet. Verify: the `gateway` scenario.
  - Decided 2026-10-29: not added. Docker's kernel here carries no AppArmor (`/sys/module/apparmor` is absent in the image), so with the unit installed the role's read-back that both profiles are loaded would still fail.
  - Operator: run the `gateway` scenario on a Lima VM or an Ubuntu host with AppArmor.
- [x] 4.3 The `products`, `names` and `backups` scenarios and the lagrange_host and lagrange_hosting suites pass. Verify: their runs.
  - Decided 2026-10-29: run 2026-10-29: `products`, `names` and `kernel_only` side by side, each passed; the backups container test 14 passed; lagrange_host 67 passed; lagrange_hosting 127 passed.
  - Decided 2026-10-29: the alerting role's `test_the_platform_env_carries_the_operator_chat_id_from_the_escrow_secret` reads axonn's `ops/ansible/templates/axonn.env.j2`, absent in Lagrange; it fails on main too and is left alone.
