## 1. Gateway switch

- [x] 1.1 Replace `current` with `mv -Tf` and read it back before the restart in `priv/bin/gateway-switch.sh`; verify `deployment/FR-266/S1` and `S2` with a test that runs the script against a temporary gateway root and stub `systemctl`/launch commands; oracle: with `mv -f` S1 leaves `current` on the old release.
  Fault-injection: packages/lagrange_host/priv/bin/gateway-switch.sh -- the `perl` rename became `mv -f current.new current`
  Caught-by: packages/lagrange_host/test/host_gateway_test.exs -- a current link to an older release directory is replaced, not entered

## 2. Executable scripts

- [x] 2.1 Test that every script `host_command/2,3`, `host.graders` and `host.pg_upgrade` run is executable; verify `deployment/FR-269/S1`; oracle: `git update-index --chmod=-x priv/bin/gateway-switch.sh` fails it.
  Fault-injection: `chmod -x packages/lagrange_host/priv/bin/gateway-switch.sh`
  Caught-by: packages/lagrange_host/test/host_scripts_executable_test.exs -- every script with a shebang under priv/bin is executable

## 3. A product with no host scripts

- [x] 3.1 Converge before the build in `priv/bin/deploy.sh --push`: tags from `push_tags:` or `runtime`, passed by `mix host.deploy`; tag the kernel's `toolchain` role `runtime`; verify `deployment/FR-267/S2` and `S3` in `host_deploy_test.exs` with a stub `mix`; oracle: without the step, no converge call is logged.
  Fault-injection: packages/lagrange_host/priv/bin/deploy.sh -- the `LAGRANGE_PUSH_TAGS` converge block removed
  Caught-by: packages/lagrange_host/test/host_deploy_test.exs -- the runtime roles converge on the named host before the push (3 of 7 failed)
- [x] 3.2 Drop the browser-inputs check from the draft (D2); nothing to verify.
- [x] 3.3 Add `priv/bin/graders.sh` from Axonn's `ops/host/graders.sh` with the product from `LAGRANGE_PRODUCT`, and let `mix host.graders` prefer a product's own; verify `deployment/FR-267/S1` on a fixture product with no `ops/host`; oracle: on main `host.graders` fails with a missing file.
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.graders.ex -- runs `ops/host/graders.sh` under the product root, as on main
  Caught-by: packages/lagrange_host/test/host_without_scripts_test.exs -- graders runs the framework's graders.sh for the product

## 4. Deploy steps

- [ ] 4.1 Read `deploy: [before_cutover: …]` from the roles manifests in `LagrangeHost.Playbook`'s order and pass them as `LAGRANGE_DEPLOY_STEPS` from `mix host.deploy` and `mix host.rollback`; verify with a dry-run report test; oracle: an extension's step missing from the dry-run line.
- [ ] 4.2 Run the steps in `deploy.sh --host` before the activate and in `--rollback` before the switch, and let `deploy-lock.sh` honour `LAGRANGE_DEPLOY_HELD`; verify `deployment/FR-273/S1`–`S3` with stub release and step scripts; oracle: S2's activate stub runs without the step loop.
- [ ] 4.3 Add `lagrange_hosting/priv/bin/gateway-upgrade.sh` and declare it in hosting's `roles.exs`; remove the gateway block from `deploy.sh`; verify `deployment/FR-268/S1` and `S2` with stub release and gateway directories; oracle: without the step, S1 stops at the cutover's wire refusal.

## 5. Converge guards

- [ ] 5.1 Cover the guest guard; verify `deployment/FR-270/S1` and `S2` through the platform role's check-mode fixture; oracle: reverting dea092e90 fails S1.
- [ ] 5.2 Add `lagrange_sandbox_ceiling` and `lagrange_pgb_sandbox_pool_size` (pgbouncer `pool_size=` per sandbox database) and the budget assertion; verify `deployment/FR-271/S1` and `S2`; oracle: without the assertion, S1 passes.

## 6. Health check

- [ ] 6.1 Reproduce `eaddrinuse` with `bin/<product> rpc` against a release started with the serving env, and record the cause in this design's D6.
- [ ] 6.2 Give the health client its own port in `priv/bin/host-health.sh`; verify `deployment/FR-272/S1` in the reproduction from 6.1; oracle: without the override, the reproduction answers `eaddrinuse`.

## 7. Gates

- [ ] 7.1 `mix precommit` and the `lagrange_host` suite green.

## 8. On staging (operator)

- [ ] 8.1 After Axonn takes the pin and drops its scripts, run `mix host.deploy` and then `mix host.gateway` from the Axonn checkout. Verify that `readlink /opt/axonn/gateway/current` names the locked release, `lagrange-status` is all `ok`, and the tenants cluster logs no reserved-slot refusals.
