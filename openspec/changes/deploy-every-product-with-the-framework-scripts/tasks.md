## 1. Gateway switch

- [x] 1.1 Replace `current` with `mv -Tf` and read it back before the restart in `priv/bin/gateway-switch.sh`; verify `deployment/FR-266/S1` and `S2` with a test that runs the script against a temporary gateway root and stub `systemctl`/launch commands; oracle: with `mv -f` S1 leaves `current` on the old release.
  Fault-injection: packages/lagrange_host/priv/bin/gateway-switch.sh -- the `perl` rename became `mv -f current.new current`
  Caught-by: packages/lagrange_host/test/host_gateway_test.exs -- a current link to an older release directory is replaced, not entered

## 2. Executable scripts

- [x] 2.1 Test that every script `host_command/2,3`, `host.graders` and `host.pg_upgrade` run is executable; verify `deployment/FR-269/S1`; oracle: `git update-index --chmod=-x priv/bin/gateway-switch.sh` fails it.
  Fault-injection: `chmod -x packages/lagrange_host/priv/bin/gateway-switch.sh`
  Caught-by: packages/lagrange_host/test/host_scripts_executable_test.exs -- every script with a shebang under priv/bin is executable

## 3. A product with no host scripts

- [ ] 3.1 Move the pre-build converge into `priv/bin/deploy.sh --push`, reading `release_roles:` from `ops/host.exs` (default: today's Axonn list); verify a `--push` against a fixture product logs the converge before the bundle build, and that a failed converge stops it; oracle: without the step, no converge line.
- [ ] 3.2 Move the browser-inputs check into `deploy.sh --host`; verify `deployment/FR-267/S2` with a fixture whose `.inputs` differ; oracle: without the check, the activate stub runs.
- [ ] 3.3 Add `priv/bin/graders.sh` from Axonn's `ops/host/graders.sh` with the product from `LAGRANGE_PRODUCT`, and let `mix host.graders` prefer a product's own; verify `deployment/FR-267/S1` on a fixture product with no `ops/host`; oracle: on main `host.graders` fails with a missing file.

## 4. Gateway upgrade inside the deploy

- [ ] 4.1 Add `deploy_held` to `deploy-lock.sh` and let `gateway-switch.sh` run under a held lock; verify with `deploy_lock_test.exs`; oracle: without it the nested switch is refused as "another deploy runs".
- [ ] 4.2 Compare wire versions after the build and switch the gateway before the activate in `deploy.sh --host`; verify `deployment/FR-268/S1` and `S2` with stubbed release and gateway directories; oracle: without the switch, S1 stops at the cutover's wire refusal.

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
