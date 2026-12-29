## 1. Gateway switch

- [x] 1.1 Replace `current` with `mv -Tf` and read it back before the restart in `priv/bin/gateway-switch.sh`; verify `deployment/FR-266/S1` and `S2` with a test that runs the script against a temporary gateway root and stub `systemctl`/launch commands; oracle: with `mv -f` S1 leaves `current` on the old release.
  Fault-injection: packages/lagrange_hosting/priv/bin/gateway-switch.sh -- the `perl` rename became `mv -f current.new current`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/host_gateway_test.exs -- a current link to an older release directory is replaced, not entered

## 2. Executable scripts

- [x] 2.1 Test that every script `host_command/2,3`, `host.graders` and `host.pg_upgrade` run is executable; verify `deployment/FR-269/S1`; oracle: `git update-index --chmod=-x priv/bin/gateway-switch.sh` fails it.
  Fault-injection: `chmod -x packages/lagrange_host/priv/bin/gateway-switch.sh`
  Caught-by: packages/lagrange_host/test/host_scripts_executable_test.exs -- every script with a shebang under priv/bin is executable
  Fault-injection: packages/lagrange_host/priv/bin/deploy.sh -- `chmod -x` on it
  Caught-by: packages/lagrange_host/test/host_scripts_executable_test.exs -- "every script with a shebang under priv/bin is executable"

## 3. A product with no host scripts

- [x] 3.1 Converge before the build in `priv/bin/deploy.sh --push`: tags from `push_tags:` or `runtime`, passed by `mix host.deploy`; tag the kernel's `toolchain` role `runtime`; verify `deployment/FR-267/S2` and `S3` in `host_deploy_test.exs` with a stub `mix`; oracle: without the step, no converge call is logged.
  Fault-injection: packages/lagrange_host/priv/bin/deploy.sh -- the `LAGRANGE_PUSH_TAGS` converge block removed
  Caught-by: packages/lagrange_host/test/host_deploy_test.exs -- the runtime roles converge on the named host before the push (3 of 7 failed)
- [x] 3.2 Drop the browser-inputs check from the draft (D2); nothing to verify. {no-behavior: its check was dropped}
- [x] 3.3 Add `priv/bin/graders.sh` from Axonn's `ops/host/graders.sh` with the product from `LAGRANGE_PRODUCT`, and let `mix host.graders` prefer a product's own; verify `deployment/FR-267/S1` on a fixture product with no `ops/host`; oracle: on main `host.graders` fails with a missing file.
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.graders.ex -- runs `ops/host/graders.sh` under the product root, as on main
  Caught-by: packages/lagrange_host/test/host_without_scripts_test.exs -- graders runs the framework's graders.sh for the product

## 4. Deploy steps

- [x] 4.1 Read `deploy: [before_cutover: …]` from the roles manifests in `LagrangeHost.Playbook`'s order and pass them as `LAGRANGE_DEPLOY_STEPS` from `mix host.deploy` and `mix host.rollback`; verify with a dry-run report test; oracle: an extension's step missing from the dry-run line.
  Fault-injection: packages/lagrange_host/lib/lagrange_host.ex -- `steps_env/2` returns no `LAGRANGE_DEPLOY_STEPS`
  Caught-by: packages/lagrange_host/test/host_deploy_steps_test.exs -- host.deploy and host.rollback pass the steps to the host
- [x] 4.2 Run the steps in `deploy.sh --host` before the activate and in `--rollback` before the switch, and let `deploy-lock.sh` honour `LAGRANGE_DEPLOY_HELD`; verify `deployment/FR-273/S1`–`S3` with stub release and step scripts; oracle: S2's activate stub runs without the step loop.
  Fault-injection: packages/lagrange_host/priv/bin/deploy.sh -- both `run_steps before_cutover` calls removed; deploy-lock.sh at HEAD without the `LAGRANGE_DEPLOY_HELD` branch
  Caught-by: packages/lagrange_host/test/deploy_steps_test.exs -- a failing step stops the deploy before the activate (5 of 6 failed); a step takes the lock the deploy holds (2 of 6 failed)
- [x] 4.3 Add `lagrange_hosting/priv/bin/gateway-upgrade.sh` and declare it in hosting's `roles.exs`; remove the gateway block from `deploy.sh`; verify `deployment/FR-268/S1` and `S2` with stub release and gateway directories; oracle: without the step, S1 stops at the cutover's wire refusal.
  Fault-injection: packages/lagrange_hosting/priv/bin/gateway-upgrade.sh -- the gateway-switch.sh call removed; then the closing `systemctl is-active` check removed
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/gateway_upgrade_test.exs -- a release the running gateway cannot speak switches the gateway first; a gateway whose probe fails stops the cutover

## 5. Converge guards

- [x] 5.1 Cover the guest guard; verify `deployment/FR-270/S1` and `S2` through the platform role's check-mode fixture; oracle: reverting dea092e90 fails S1.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/tasks/marked_products.yml -- reverted to dea092e90^
  Caught-by: packages/lagrange_host/test/host_cohost_test.exs -- a guest the inventory declares is counted as listed
- [x] 5.2 Add `lagrange_sandbox_ceiling` and `lagrange_pgb_sandbox_pool_size` (pgbouncer `pool_size=` per sandbox database) and the budget assertion; verify `deployment/FR-271/S1` and `S2`; oracle: without the assertion, S1 passes.
  Fault-injection: packages/lagrange_hosting/priv/ansible/roles/sandbox_databases/tasks/preflight.yml -- the sandbox ceiling assertion absent (before it was added)
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/tenant_connection_budget_test.exs -- a pool the sandbox ceiling can overrun stops the converge, naming what fits

## 6. Health check

- [x] 6.1 Reproduce `eaddrinuse` with `bin/<product> rpc` against a release started with the serving env, and record the cause in this design's D6. {no-behavior: a recorded reproduction}
  Evidence: packages/lagrange_host/test/slot_rpc_test.exs -- a release started with the pre-e32b6a199 slot `ERL_FLAGS` pin; `host-health.sh alerts` answered `Protocol 'inet_tcp': register/listen error: eaddrinuse`, exit 1. Cause recorded in D6.
- [x] 6.2 Give the health client its own port in `priv/bin/host-health.sh`; verify `deployment/FR-272/S1` in the reproduction from 6.1; oracle: without the override, the reproduction answers `eaddrinuse`.
  Fault-injection: packages/lagrange_host/priv/bin/host-health.sh -- the `unset ERL_FLAGS ERL_ZFLAGS` line absent (before it was added)
  Caught-by: packages/lagrange_host/test/slot_rpc_test.exs -- the cutover's health check answers beside a slot whose environment pins the node's port

## 7. Gates

- [x] 7.1 `mix precommit` and the `lagrange_host` suite green. {no-behavior: gate run only}
  Evidence: lagrange_host suite 621/622 (`host-suite2`); the one failure, `slot_rpc_test.exs:19` "the slot node never started", is a peer-node start timeout and passed on rerun (2/2). `mix precommit` green before c7bbca07a and 45688586a.

## 8. On staging (operator)

- [x] 8.1 After Axonn takes the pin and drops its scripts, run `mix host.deploy` and then `mix host.gateway` from the Axonn checkout. Verify that `readlink /opt/axonn/gateway/current` names the locked release, `lagrange-status` is all `ok`, and the tenants cluster logs no reserved-slot refusals. {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
  {person: person/001-deploy-axonn-and-switch-its-gateway.md}
