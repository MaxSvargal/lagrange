## 1. The pin

- [x] 1.1 Move `ex_sandbox` to `tag: "v1.12.3"` in `lagrange_hosting`, `lagrange_browser` and `lagrange_model_access` and run `mix deps.update ex_sandbox`; verify `mix.lock` names 0d155f54 and the gateway suites pass. Superseded on main: the three packages already declare `tag: "v1.13.0"` (b8584726), so the rescue merge of 2026-11-22 keeps main's pin and lock.

## 2. The cutover follows the lock

- [x] 2.1 Add `priv/bin/gateway-plan.exs` (`id`, `target`, `wire`, `compatible`, `plan`) and make `gateway.sh`'s functions call it; verify `deployment/FR-222/S3` and the `2 1` default through `gateway.sh`.
- [x] 2.2 Write `GATEWAY_ID` in `gateway-build.sh`; verify `deployment/FR-342/S3` in `gateway_build_test.exs`; oracle: without the line, S3 finds no file.
- [x] 2.3 Make `gateway-upgrade.sh` act on `plan` and `gateway-switch.sh` take `target`; verify `deployment/FR-342/S1`, `S2`, `S4`, `FR-268/S1`, `S2` and `FR-222/S1`, `S4` in `gateway_upgrade_test.exs`, and `host_gateway_test.exs`; oracle: with `plan` keeping on a wire match, S1 records no restart.

## 3. The status names the release

- [x] 3.1 Add the running and locked gateway release to `lagrange-status`'s `gateway` item, and `lagrange_gateway_root` to hosting's manifest vars and the platform role's defaults; verify `deployment/FR-343/S1` in `gateway_status_test.exs`; oracle: with the comparison removed, the first read is `ok`.

## 4. Batched recovery

- [x] 4.1 Queue `BootRecovery`'s owed starts in batches after marking every lost row `starting`; verify `deployment/FR-344/S1` in `boot_recovery_batches_test.exs` and the existing boot recovery tests; oracle: with one batch for all, the third start is queued before the first two leave `starting`.

## 5. Override gate

- [x] 5.1 Add `Gatehouse.UpstreamPins`, the `:upstream_pins` step and its place in the `:product` preset; verify `testing/FR-1194/S1`, `S2` in `upstream_pins_test.exs` and `preset_test.exs`; oracle: with the reason comment ignored, S2 reports the override.

## 6. Review of b3ed197a6

- [x] 6.1 Boot recovery queues a failed start with the next batch and marks never-queued rows `failed`; one pass at a time per `hello`; verify `deployment/FR-344/S2` and the timeout test's timing in `boot_recovery_batches_test.exs`.
- [x] 6.2 `gateway-switch.sh` checks the serving release's wire as well, restores the previous gateway on a failure after the link moves and waits on the database's `starting` count; `gateway-upgrade.sh` reports the stop; verify `deployment/FR-342/S5`, `S6` and `FR-222/S2`, `S3` in `gateway_upgrade_test.exs` and `host_gateway_test.exs`.
- [x] 6.3 `gateway-plan.exs` reads no build checkout and names a missing `current`; `gateway.sh` names a missing `/usr/local/bin/elixir`; `gateway-build.sh` stops on a failed id or gateway build; verify in `gateway_upgrade_test.exs` and `gateway_build_test.exs`.
- [x] 6.4 `lagrange-status` reads an empty gateway root as `ok` and warns while the deploy lock is held; verify `deployment/FR-343/S2` in `gateway_status_test.exs`.
- [x] 6.5 `UpstreamPins` takes lines from the AST, accepts only a comment trailing or directly above the override, never matches a bare git declaration and reports a file that does not parse; verify in `upstream_pins_test.exs`.
- [x] 6.6 A failed probe after the switch puts the previous gateway back, restarts and probes it and refuses the switch; the unit is disabled only when no previous gateway ran or it fails too; verify `deployment/FR-342/S7` in `host_gateway_test.exs`.

## 7. On the host

- [ ] 7.1 After Axonn takes the pin and drops its ex_sandbox override, `mix host.deploy`; verify the deploy log shows `gateway-upgrade` switching to the release's locked gateway (`1.13.0-b8584726f755` on main as of 2026-11-22), the gateway journal shows the recovery batches, and `mix host.status` reports `gateway ok ... runs` that same id.
