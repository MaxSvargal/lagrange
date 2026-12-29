## 1. The pin

- [x] 1.1 Move `ex_sandbox` to `tag: "v1.12.3"` in `lagrange_hosting`, `lagrange_browser` and `lagrange_model_access` and run `mix deps.update ex_sandbox`; verify `mix.lock` names 0d155f54 and the gateway suites pass. Superseded on main: the three packages already declare `tag: "v1.13.0"` (b8584726), so the rescue merge of 2026-11-22 keeps main's pin and lock. {no-behavior: a pin, since superseded}

## 2. The cutover follows the lock

- [x] 2.1 Add `priv/bin/gateway-plan.exs` (`id`, `target`, `wire`, `compatible`, `plan`) and make `gateway.sh`'s functions call it; verify `deployment/FR-222/S3` and the `2 1` default through `gateway.sh`.
  Fault-injection: packages/lagrange_hosting/priv/bin/gateway-plan.exs -- a directory with no wire record reads as speaking none
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/gateway_upgrade_test.exs -- "a release that records no version reads as 2 1"
- [x] 2.2 Write `GATEWAY_ID` in `gateway-build.sh`; verify `deployment/FR-342/S3` in `gateway_build_test.exs`; oracle: without the line, S3 finds no file.
  Fault-injection: packages/lagrange_hosting/priv/bin/gateway-build.sh -- the GATEWAY_ID line is not written
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/gateway_build_test.exs -- "the release records the gateway release it locks"
- [x] 2.3 Make `gateway-upgrade.sh` act on `plan` and `gateway-switch.sh` take `target`; verify `deployment/FR-342/S1`, `S2`, `S4`, `FR-268/S1`, `S2` and `FR-222/S1`, `S4` in `gateway_upgrade_test.exs`, and `host_gateway_test.exs`; oracle: with `plan` keeping on a wire match, S1 records no restart.
  Fault-injection: packages/lagrange_hosting/priv/bin/gateway-plan.exs -- the plan keeps any running gateway instead of switching
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/gateway_upgrade_test.exs -- "a release the running gateway cannot speak switches the gateway first"

## 3. The status names the release

- [x] 3.1 Add the running and locked gateway release to `lagrange-status`'s `gateway` item, and `lagrange_gateway_root` to hosting's manifest vars and the platform role's defaults; verify `deployment/FR-343/S1` in `gateway_status_test.exs`; oracle: with the comparison removed, the first read is `ok`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/files/lagrange-status -- the running and locked gateway releases are not compared
  Caught-by: packages/lagrange_host/test/gateway_status_test.exs -- "the gateway item names the release it runs and fails when the serving one locks another"

## 4. Batched recovery

- [x] 4.1 Queue `BootRecovery`'s owed starts in batches after marking every lost row `starting`; verify `deployment/FR-344/S1` in `boot_recovery_batches_test.exs` and the existing boot recovery tests; oracle: with one batch for all, the third start is queued before the first two leave `starting`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/boot_recovery.ex -- every owed start goes in one batch
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/boot_recovery_batches_test.exs -- "three lost sandboxes start two, then one once the first two have left starting"

## 5. Override gate

- [x] 5.1 Add `Gatehouse.UpstreamPins`, the `:upstream_pins` step and its place in the `:product` preset; verify `testing/FR-1194/S1`, `S2` in `upstream_pins_test.exs` and `preset_test.exs`; oracle: with the reason comment ignored, S2 reports the override.
  Fault-injection: packages/gatehouse/lib/gatehouse/upstream_pins.ex -- the reason comment is ignored
  Caught-by: packages/gatehouse/test/gatehouse/upstream_pins_test.exs -- "a comment above the override names its reason and passes"

## 6. Review of b3ed197a6

- [x] 6.1 Boot recovery queues a failed start with the next batch and marks never-queued rows `failed`; one pass at a time per `hello`; verify `deployment/FR-344/S2` and the timeout test's timing in `boot_recovery_batches_test.exs`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/boot_recovery.ex -- a start that failed to queue is not sent with the next batch
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/boot_recovery_batches_test.exs -- "a start that fails to queue goes out again with the next batch"
- [x] 6.2 `gateway-switch.sh` checks the serving release's wire as well, restores the previous gateway on a failure after the link moves and waits on the database's `starting` count; `gateway-upgrade.sh` reports the stop; verify `deployment/FR-342/S5`, `S6` and `FR-222/S2`, `S3` in `gateway_upgrade_test.exs` and `host_gateway_test.exs`.
  Fault-injection: packages/lagrange_hosting/priv/bin/gateway-switch.sh -- no restore trap after the link moves
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/host_gateway_test.exs -- "a restart that fails puts the previous gateway back and restarts it"
- [x] 6.3 `gateway-plan.exs` reads no build checkout and names a missing `current`; `gateway.sh` names a missing `/usr/local/bin/elixir`; `gateway-build.sh` stops on a failed id or gateway build; verify in `gateway_upgrade_test.exs` and `gateway_build_test.exs`.
  Fault-injection: packages/lagrange_hosting/priv/bin/gateway-build.sh -- a gateway release that does not build lets the build succeed
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/gateway_build_test.exs -- "a gateway release that does not build stops the build"
- [x] 6.4 `lagrange-status` reads an empty gateway root as `ok` and warns while the deploy lock is held; verify `deployment/FR-343/S2` in `gateway_status_test.exs`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/files/lagrange-status -- a difference during a deploy is not read as a deploy in progress
  Caught-by: packages/lagrange_host/test/gateway_status_test.exs -- "a difference while a deploy holds the lock warns that a deploy is in progress"
- [x] 6.5 `UpstreamPins` takes lines from the AST, accepts only a comment trailing or directly above the override, never matches a bare git declaration and reports a file that does not parse; verify in `upstream_pins_test.exs`.
  Fault-injection: packages/gatehouse/lib/gatehouse/upstream_pins.ex -- a comment anywhere above the override names its reason
  Caught-by: packages/gatehouse/test/gatehouse/upstream_pins_test.exs -- "a comment that belongs to another dependency or sits further up names no reason"
- [x] 6.6 A failed probe after the switch puts the previous gateway back, restarts and probes it and refuses the switch; the unit is disabled only when no previous gateway ran or it fails too; verify `deployment/FR-342/S7` in `host_gateway_test.exs`.
  Fault-injection: packages/lagrange_hosting/priv/bin/gateway-switch.sh -- a failed probe does not restart the previous gateway
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/host_gateway_test.exs -- "a failing probe puts the previous gateway back and refuses the switch"

## 7. On the host

- [x] 7.1 After Axonn takes the pin and drops its ex_sandbox override, `mix host.deploy`; verify the deploy log shows `gateway-upgrade` switching to the release's locked gateway (`1.13.0-b8584726f755` on main as of 2026-11-22), the gateway journal shows the recovery batches, and `mix host.status` reports `gateway ok ... runs` that same id. {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
