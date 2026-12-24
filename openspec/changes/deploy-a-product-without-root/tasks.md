## 1. Host roles

- [x] 1.1 List every `before_cutover` step in Axonn's and Reelsberry's manifests and the root operations each calls; record them in design.md, Risks. {no-behavior: survey}
- [x] 1.2 Write `deployment/FR-1499/S1`, `deployment/FR-1499/S2`, `deployment/FR-1499/S3`, `deployment/FR-1500/S1` and `deployment/FR-1500/S2` in `packages/lagrange_host/test/deploy_without_root_test.exs`, running the scripts against stub `sudo` and account wrappers that fail any root call, and add the same checks with a deployer user without root to the push-deploy Molecule scenario's verify play. Verify they fail on the current scripts.
  - Verified: 7 of 7 fail on the scripts before 1.3 and 2.1. Not done: no push-deploy Molecule scenario exists to extend; open in the hand-back.
- [x] 1.3 Accounts role: the deployer group and its sudoers (D1), the build and lock directories (D2), the root-owned bin and its `REVISION` (D3), `root_ops:` in the cutover rule (D4). Verify a second converge reports no change.
  - Verified: `ansible-lint --profile production roles/accounts` passes; the sudoers render and the playbook's `root_ops` pass `FR-1500/S2`. Not done: no converge was run, so the second-converge check is open.
  - Fault-injection: `cutover.sudoers.j2` without `lagrange_cutover_root_ops`; `playbook.ex` without `root_ops`
  - Caught-by: `deploy_without_root_test.exs` FR-1500/S2 (render, playbook)

## 2. Scripts

- [x] 2.1 `deploy.sh`: the push half without root calls and with D5; the host half as the cutover account, `release.sh build` through `sudo -u` the build account, steps as the cutover account. `deploy-lock.sh` on D2's directory, the record naming the ssh user. Verify 1.2 passes.
  - Fault-injection: `deploy.sh` and `deploy-lock.sh` as on the base
  - Caught-by: `deploy_without_root_test.exs` FR-1499/S1, S2, S3, FR-1500/S1, S2
- [x] 2.2 `host.deploy` and `host.rollback`: the remote command and the messages. Verify their unit tests and `FR-1499/S2`.
  - Fault-injection: `host_command/3` as on the base
  - Caught-by: FR-1499/S2, `host_report_test.exs`, `host_without_scripts_test.exs`
- [x] 2.3 `root_steps:` (D6): the playbook key, the step directories and the cutover sudoers grant; `gateway-upgrade.sh` calls the installed `gateway-switch.sh` through `sudo -n` with arguments when it is not root, and the switch checks `SUDO_USER`. Verify a test with a stub `sudo` that refuses every other root call.
  - Verified: `gateway_upgrade_test.exs` FR-1500/S3 fails on the base ("runs as root on the host") and passes after; the sudoers render and the playbook carry `root_steps`.
  - Fault-injection: `gateway-upgrade.sh` calling the switch directly; `gateway-switch.sh` without the `SUDO_USER` check
  - Caught-by: `gateway_upgrade_test.exs` FR-1500/S3 (both tests), `deploy_without_root_test.exs` FR-1500/S2

## 3. Products (after the pin)

- [ ] 3.1 Reelsberry: take the pin; the admin converges; the second operator deploys. Verify `deploys.log` names that operator. {no-behavior: deploy run} {tier: standard}
- [ ] 3.2 Axonn: take the pin, declare `root_ops:` from 1.1, converge and deploy. {no-behavior: deploy run} {tier: standard}
  2026-11-27: Axonn 17a2cabb6 (pin 922e19a16) converged and deployed as `axonn-deploy`; the gateway step switched to 1.14.0-5e1f5eb48a34, and sudo's journal shows only the granted ops and the `gateway-switch.sh` root step. The deploy exited 3 on pgbouncer drift and cold-starting sites, outside this change; open until a deploy exits 0.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `mix openspec.check`. Verify both exit 0. {no-behavior: gate run only} {tier: standard}
