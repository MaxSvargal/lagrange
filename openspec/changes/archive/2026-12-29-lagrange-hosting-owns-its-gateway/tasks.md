## 1. Generic points in lagrange_host

- [x] 1.1 Add the `after_build` phase to `deploy.sh`'s step loop; verify `deployment/FR-274/S1` and `S2` in `deploy_steps_test.exs` with stub steps; oracle: without the phase, S1's step never runs.
  Fault-injection: packages/lagrange_host/priv/bin/deploy.sh -- removed the `run_steps after_build` call from `deploy.sh`.
  Caught-by: packages/lagrange_host/test/deploy_steps_test.exs -- `deploy_steps_test.exs` FR-274/S1 (the after line missing) and S2 (exit 0, activate ran).
- [x] 1.2 Read `deploy: [commands: …]` in `LagrangeHost.Playbook`, add `mix host.run`, make `mix host.gateway` call it, drop `:gateway` from `host_command/2`; verify `deployment/FR-275/S1` and `S2` and the existing `host.gateway` dry-run tests; oracle: a duplicate command name across two fixture manifests is accepted.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/playbook.ex -- dropped the duplicate-name check in `Playbook.steps/1`.
  Caught-by: packages/lagrange_host/test/host_run_test.exs -- `host_run_test.exs` "a command two manifests declare is refused" (no ArgumentError).
  Note: the `host_command(:gateway)` test and the `host.gateway` line of `host_without_scripts_test.exs` went with the clause; `host_run_test.exs` covers the alias.
- [x] 1.3 Read `Logs.units/1` from the manifests' `lagrange_descriptor_units`; verify `deployment/FR-276/S1`; oracle: the hard-coded unit makes the second case fail.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/logs.ex -- put `ex-sandbox-gateway.service` back as a fixed entry in `Logs.units/2`.
  Caught-by: packages/lagrange_host/test/host_run_test.exs -- `host_run_test.exs` FR-276/S1, both cases.

## 2. The gateway moves to lagrange_hosting

- [x] 2.1 Move `gateway.sh` and `gateway-switch.sh` to `lagrange_hosting/priv/bin` and declare `commands: %{"gateway" => …}`; move `host_gateway_test.exs`; verify `deployment/FR-266`, `FR-233/S1` in hosting's suite; oracle: the moved test fails against an unchanged `host_command(:gateway)` path.
  Moved: `test/lagrange/hosting/host_gateway_test.exs`; `deploy_gateway_upgrade_test.exs` went too, as `gateway_upgrade_test.exs`.
  Fault-injection: packages/lagrange_hosting/priv/bin/gateway-switch.sh -- pointed `gateway-switch.sh` at a wrong `lagrange_host/priv/bin`.
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/host_gateway_test.exs -- `host_gateway_test.exs`, all five switch tests, and `gateway_upgrade_test.exs` FR-268/S1, S2.
- [x] 2.2 Move `build_gateway`, `smoke_gateway` and `record_wire` into `lagrange_hosting/priv/bin/gateway-build.sh`, declared `after_build`; move `release_gateway_wire_test.exs` and the gateway half of `release_build_test.exs`; verify `deployment/FR-091`, `FR-222` in hosting's suite; oracle: a release built without the step has no `GATEWAY_WIRE`.
  Moved into `gateway_build_test.exs`; `deploy.sh` recomputes the digest after the step (design D2).
  Fault-injection: packages/lagrange_hosting/priv/bin/gateway-build.sh -- dropped the step's `record_wire "$RELEASE" client_version`; separately, dropped the digest recompute.
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/gateway_build_test.exs -- `gateway_build_test.exs` (no `GATEWAY_WIRE`); `deploy_steps_test.exs` FR-274/S1 (activate got `digest-1`).
- [x] 2.3 Remove `gateway_serves` from `release.sh`; `gateway-upgrade.sh` now sources hosting's `gateway.sh` and drops `LAGRANGE_HOST_BIN`; verify `deployment/FR-268/S1`, `S2` and the rollback refusal; oracle: a rollback to an incompatible release goes through without the step.
  `release_gateway_wire_test.exs` is gone: FR-222/S1–S4 are keyed in `gateway_upgrade_test.exs` against the step, and the rollback runs it (`deploy_steps_test.exs` FR-273/S1, S2).
  Fault-injection: packages/lagrange_hosting/priv/bin/gateway-upgrade.sh -- made `gateway-upgrade.sh` skip the wire comparison.
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/gateway_upgrade_test.exs -- `gateway_upgrade_test.exs` FR-222/S1 (exit 0, nothing refused).

## 3. Guard

- [x] 3.1 Add `host_names_no_package_test.exs` (design D5); verify `deployment/FR-276/S2`; oracle: re-adding `ex-sandbox-gateway.service` to `logs.ex` fails it.
  The test reads `lib/**/*.ex` and `priv/bin/*` itself, not `git grep`, so it runs from a hex checkout too. `ex_sandbox`/`ex-sandbox` is allowed nowhere; `gateway` is allowed in five files, each with its reason, and a second test fails a row with no hit left.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/logs.ex -- re-added `ex-sandbox-gateway.service` to `Logs.units/2`.
  Caught-by: packages/lagrange_host/test/host_names_no_package_test.exs -- `host_names_no_package_test.exs`, naming `lib/lagrange_host/logs.ex:38`.

## 4. Gates

- [x] 4.1 `mix precommit`, the `lagrange_host` and `lagrange_hosting` suites, and `mix openspec.check` green. {no-behavior: gate run only}
  Evidence: lagrange_host suite 621/622 (`host-suite2`); the one failure, `slot_rpc_test.exs:19` "the slot node never started", is a peer-node start timeout and passed on rerun (2/2). `mix precommit` green before c7bbca07a and 45688586a. lagrange_hosting suite 538/540, both failures fixed or green on rerun; `mix openspec.check` green.

## 5. On staging (operator)

- [x] 5.1 After Axonn takes the pin, `mix host.deploy` and `mix host.gateway` from the Axonn checkout; verify the deploy log shows the hosting steps, `readlink /opt/axonn/gateway/current` names the locked release, and `lagrange-status` is all `ok`. {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
  {person: person/001-deploy-axonn-and-read-the-hosting-steps.md}
