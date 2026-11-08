## 1. Generic points in lagrange_host

- [x] 1.1 Add the `after_build` phase to `deploy.sh`'s step loop; verify `deployment/FR-274/S1` and `S2` in `deploy_steps_test.exs` with stub steps; oracle: without the phase, S1's step never runs.
  Fault-injection: removed the `run_steps after_build` call from `deploy.sh`.
  Caught-by: `deploy_steps_test.exs` FR-274/S1 (the after line missing) and S2 (exit 0, activate ran).
- [x] 1.2 Read `deploy: [commands: …]` in `LagrangeHost.Playbook`, add `mix host.run`, make `mix host.gateway` call it, drop `:gateway` from `host_command/2`; verify `deployment/FR-275/S1` and `S2` and the existing `host.gateway` dry-run tests; oracle: a duplicate command name across two fixture manifests is accepted.
  Fault-injection: dropped the duplicate-name check in `Playbook.steps/1`.
  Caught-by: `host_run_test.exs` "a command two manifests declare is refused" (no ArgumentError).
  Note: the `host_command(:gateway)` test and the `host.gateway` line of `host_without_scripts_test.exs` went with the clause; `host_run_test.exs` covers the alias.
- [x] 1.3 Read `Logs.units/1` from the manifests' `lagrange_descriptor_units`; verify `deployment/FR-276/S1`; oracle: the hard-coded unit makes the second case fail.
  Fault-injection: put `ex-sandbox-gateway.service` back as a fixed entry in `Logs.units/2`.
  Caught-by: `host_run_test.exs` FR-276/S1, both cases.

## 2. The gateway moves to lagrange_hosting

- [ ] 2.1 Move `gateway.sh` and `gateway-switch.sh` to `lagrange_hosting/priv/bin` and declare `commands: %{"gateway" => …}`; move `host_gateway_test.exs`; verify `deployment/FR-266`, `FR-233/S1` in hosting's suite; oracle: the moved test fails against an unchanged `host_command(:gateway)` path.
- [ ] 2.2 Move `build_gateway`, `smoke_gateway` and `record_wire` into `lagrange_hosting/priv/bin/gateway-build.sh`, declared `after_build`; move `release_gateway_wire_test.exs` and the gateway half of `release_build_test.exs`; verify `deployment/FR-091`, `FR-222` in hosting's suite; oracle: a release built without the step has no `GATEWAY_WIRE`.
- [ ] 2.3 Remove `gateway_serves` from `release.sh`; `gateway-upgrade.sh` now sources hosting's `gateway.sh` and drops `LAGRANGE_HOST_BIN`; verify `deployment/FR-268/S1`, `S2` and the rollback refusal; oracle: a rollback to an incompatible release goes through without the step.

## 3. Guard

- [ ] 3.1 Add `host_names_no_package_test.exs` (design D5); verify `deployment/FR-276/S2`; oracle: re-adding `ex-sandbox-gateway.service` to `logs.ex` fails it.

## 4. Gates

- [ ] 4.1 `mix precommit`, the `lagrange_host` and `lagrange_hosting` suites, and `mix openspec.check` green.

## 5. On staging (operator)

- [ ] 5.1 After Axonn takes the pin, `mix host.deploy` and `mix host.gateway` from the Axonn checkout; verify the deploy log shows the hosting steps, `readlink /opt/axonn/gateway/current` names the locked release, and `lagrange-status` is all `ok`.
