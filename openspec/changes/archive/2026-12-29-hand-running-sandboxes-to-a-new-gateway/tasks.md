## 1. The alert (ship now)

- [x] 1.1 Add the `deploy.degraded` observation to `product-alert` `check_rows`, reading the last row of `deploys.log`; verify `deployment/FR-224/S1` to `S4` in `test_product_alert.py` with fixture logs; oracle: on `main` the S1 fixture fires nothing.
  Written, not run (lane in no-check mode): `DeployDegraded` in `test_product_alert.py`, keyed from `packages/lagrange_host/test/alerting_deploy_degraded_test.exs`. The observation is a `warning`: the platform keeps serving, and a cutover with no launch already raises the critical `sandbox-launch`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/alerting/files/product-alert -- `check_rows` reads no last deploy row, so `deploy.degraded` is never observed
  Caught-by: packages/lagrange_host/test/alerting_deploy_degraded_test.exs -- "a switch step that failed its probe fires naming the sha and the gateway unit"

## 2. Adoption

- [x] 2.1 Add `Lagrange.Hosting.Extension.adopt_gateway/1` over a fake gateway mechanism; verify `deployment/FR-225/S1` and `S2`; oracle: with the owed start removed, S1 reports `moved 0 of 3`.
  Written, not run (lane in no-check mode): `Lagrange.Hosting.GatewayAdoption` stops every running sandbox the platform's own mechanism launched (`Lifecycle.stop_sandbox/2` with `reason: :moved`, which raises no stop notification), starts the gateway client and `Beam.Links` under its own supervisor, then relaunches each through an owed start, one at a time. All stop before the client starts, so its `hello` pass never finds one running beside its relaunch. Test: `packages/lagrange_hosting/test/lagrange/hosting/gateway_adopt_test.exs`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/gateway_adoption.ex -- `relaunch/2` queues no owed start (the `request` call dropped)
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/gateway_adopt_test.exs -- "three platform-launched sandboxes all run through the started gateway" (`moved 0 of 3`)
- [x] 2.2 Add `gateway_adopt` to `gateway.sh`; verify `deployment/FR-225/S3` with a stub release command and a failing probe; oracle: the stub records no call.
  Written, not run (lane in no-check mode): `gateway_adopt SOCKET` pipes `adopt_gateway/1` to `host-eval.sh` (`LAGRANGE_HOST_EVAL`, else `HOST_BIN`'s), prints the `moved M of N` line and fails when M is below N or the release does not answer. Test: `packages/lagrange_host/test/gateway_adopt_script_test.exs`, "gateway_adopt"; the failing-probe case is in 2.3's tests against `gateway-switch.sh`.
  Fault-injection: packages/lagrange_hosting/priv/bin/gateway.sh -- `gateway_adopt` no longer compares M with N
  Caught-by: packages/lagrange_host/test/gateway_adopt_script_test.exs -- "fails and names the sandbox that did not move"
- [x] 2.3 In `packages/lagrange_host/priv/bin/gateway-switch.sh`, which `encapsulate-the-sandbox-libraries` adds and whose task 5.1 deletes Axonn's `ops/host/deploy.sh --gateway`, call `gateway_adopt` in the branch that now prints the next-deploy line, and write `degraded` when it moves fewer than it found. Land it in whichever of the two changes merges second. Verify `deployment/FR-225/S3` against `gateway-switch.sh` with a stub release command and a failing probe; oracle: the stub records no call.
  Written, not run (lane in no-check mode): the script lives at `packages/lagrange_hosting/priv/bin/gateway-switch.sh`, where `encapsulate-the-sandbox-libraries` put it. With no gateway running before and a passing probe it calls `gateway_adopt` on the serving account's socket, says the `moved M of N` line, and writes `degraded` when the call fails or moves fewer than it found. Test: `packages/lagrange_host/test/gateway_adopt_script_test.exs`, "gateway-switch.sh with no gateway running before".
  Fault-injection: packages/lagrange_hosting/priv/bin/gateway-switch.sh -- `gateway_adopt` called before the probe
  Caught-by: packages/lagrange_host/test/gateway_adopt_script_test.exs -- "a gateway that fails its probe is handed no sandbox"

## 3. On the shared host (operator)

- [x] 3.1 At the next gateway switch, read the step's `moved M of N` line and `deploys.log`; verify the count matches `running_sandboxes` before the switch. {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
