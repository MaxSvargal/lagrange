## 1. Host roles

- [ ] 1.1 List every `before_cutover` step in Axonn's and Reelsberry's manifests and the root operations each calls; record them in design.md, Risks. {no-behavior: survey}
- [ ] 1.2 Write `deployment/FR-1499/S1`, `deployment/FR-1499/S2`, `deployment/FR-1499/S3`, `deployment/FR-1500/S1` and `deployment/FR-1500/S2` in `packages/lagrange_host/test/deploy_without_root_test.exs`, running the scripts against stub `sudo` and account wrappers that fail any root call, and add the same checks with a deployer user without root to the push-deploy Molecule scenario's verify play. Verify they fail on the current scripts.
- [ ] 1.3 Accounts role: the deployer group and its sudoers (D1), the build and lock directories (D2), the root-owned bin and its `REVISION` (D3), `root_ops:` in the cutover rule (D4). Verify a second converge reports no change.

## 2. Scripts

- [ ] 2.1 `deploy.sh`: the push half without root calls and with D5; the host half as the cutover account, `release.sh build` through `sudo -u` the build account, steps as the cutover account. `deploy-lock.sh` on D2's directory, the record naming the ssh user. Verify 1.2 passes.
- [ ] 2.2 `host.deploy` and `host.rollback`: the remote command and the messages. Verify their unit tests and `FR-1499/S2`.

## 3. Products (after the pin)

- [ ] 3.1 Reelsberry: take the pin; the admin converges; the second operator deploys. Verify `deploys.log` names that operator. {no-behavior: deploy run}
- [ ] 3.2 Axonn: take the pin, declare `root_ops:` from 1.1, converge and deploy. {no-behavior: deploy run}

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `mix openspec.check`. Verify both exit 0. {no-behavior: gate run only}
