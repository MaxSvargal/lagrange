## 1. Rehearsals

- [x] 1.1 `LagrangeHost.Molecule.run/4` names its container per run, lets Docker pick the ssh port and removes only its own container; every scenario and the docker tests use it. Verify: test keyed `deployment/FR-098/S4`; oracle: the docker calls the fake runner records.
  - Decided 2026-10-29: the name is `lagrange-molecule-<scenario>-<os pid>-<unique>`; the port comes from `docker port NAME 22/tcp` after `-p 127.0.0.1::22`, unless `:port` is passed. The docker tests run async.
  - Decided 2026-10-29: the scenarios' inventory alias `axonn-lima` stays: the connection goes by `LIMA_SSH_PORT`, and the alias is only a name inside each run.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/molecule.ex -- removed the fixed `axonn-lima` instead of the run's container
  Caught-by: packages/lagrange_host/test/host_logs_test.exs -- deployment/FR-098/S4 -- two runs use their own container and port

## 2. Kernel roles

- [ ] 2.1 The accounts role creates build and cutover accounts and writes `/etc/<product>/accounts.env`; storage, alerting, confinement, drift and firewall read a defaulted `axonn_accounts`. Verify: the kernel-only scenario's verify.
- [ ] 2.2 Manifest `vars:` reach `extensions.yml`, read without `Code.eval_file`. Verify: test keyed `deployment/FR-098/S2`.
- [ ] 2.3 Hosting's env asserts, capability check, slot ask, wait-ready ask and caddy ask lines run only when hosting's vars turn them on. Verify: the `products` scenario without the three maintenance lines; the hosting playbook test.
- [ ] 2.4 `release.sh` probes a sandbox only when the probe unit exists, and checks the edge ask only when `AXONN_EDGE_ASK` is set. Verify: `release_probe_test.exs`.
- [ ] 2.5 `axonn_alert_escrow` has a default. Verify: the kernel-only scenario converges without it.
- [ ] 2.6 The objects sync and the backup key's read grant cover every product's bucket; the deploy silence covers every product. Verify: test keyed `deployment/FR-098/S5`.

## 3. Deploy and starter

- [ ] 3.1 `priv/bin/deploy.sh` and `host.deploy`'s fallback to it. Verify: test keyed `deployment/FR-098/S3`.
- [ ] 3.2 The starter writes `config/prod.exs` with `Swoosh.ApiClient.Req`. Verify: `Ops.Starter` check.

## 4. Kernel-only scenario

- [ ] 4.1 A molecule scenario for a product modelled on Reelsberry: converge, idempotence, verify. Verify: test keyed `deployment/FR-098/S1`.
- [ ] 4.2 The gateway AppArmor unit in the molecule image, or an Operator bullet. Verify: the `gateway` scenario.
- [ ] 4.3 The `products`, `names` and `backups` scenarios and the lagrange_host and lagrange_hosting suites pass. Verify: their runs.
