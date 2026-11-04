## 1. Rebuild a moved dependency at the start

- [x] 1.1 Copy prebuilt dependencies and builds whole in `Schema.prewarm_command/0`, and delete a merged manifest; verify `sandbox/FR-303/S1`, `sandbox/FR-303/S2`; oracle: a mix project built at 0.7.6 of a git dependency, its lock moved to 0.8.4, with a prebuilt set at 0.8.4, then started.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/schema.ex -- `rm -f "$m"` became `true`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/prewarm_rebuild_test.exs -- "a build already merged with the prebuilt one rebuilds at the start"
  Result: before the change, both scenarios failed with `does not match the requirement ">= 0.8.4 and < 1.0.0-0", got "0.7.6"`. Putting the old `cp -an` merge back ahead of the loop passed all three tests, because the manifest check heals what the merge leaves.
- [x] 1.2 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0.
- [x] 1.3 Restore saved manifests after `mix deps.get` in `MixCommand.command/2` only when no dependency's `.hex` or git `HEAD` moved; verify `sandbox/FR-303/S3`; oracle: a mix project whose path-free parent dependency expands a macro of a git dependency, built at 0.7.6, its lock moved to 0.8.4 with the old checkout left in `deps`, then started, then `Mid.v()` read.
  Fault-injection: packages/lagrange_hosting/test/lagrange/hosting/prewarm_rebuild_test.exs -- `MixCommand.command("mix deps.get")` became `"mix deps.get"`
  Caught-by: none; the scenario passed, so the stale parent is the restore's
  Result: before the change, S3 read "0.7.6" from `Mid.v()`. A dependency's own restored manifest carries its lock entry, so Mix already rebuilt the dependency itself; its parents' manifests carried theirs unchanged.

## 2. Settle an application that cannot serve

- [x] 2.1 Settle the record in `ApplicationLiveness.hold/1` on an exited or silent application; verify `sandbox/FR-304/S1`, `sandbox/FR-304/S2`, `sandbox/FR-304/S4`; oracle: the start workers against the mechanism double, whose probe and log read answer as an exited or a silent application.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/application_liveness.ex -- the `{:error, :exited}` clause of `await/3` removed
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/application_failure_test.exs -- "an application that exits after its start settles failed with its log"
  Result: settling with `:timeout` instead of `:resource_cap` failed S1, S2 and S3.
- [x] 2.2 Fold a tenant-cause `failed` record over running compute into `state: :failed` in `GatewayBackend`; verify `sandbox/FR-304/S3`; oracle: `sandbox_report/1` after S1's start.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/gateway_backend.ex -- `gateway_state(state, recorded, failure_reason)` became `gateway_state(state)`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/application_failure_test.exs -- "the gateway reports a settled application failure as a fault"
- [x] 2.3 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0.
- [x] 2.4 Count nothing running as an exit only on two polls in a row; verify `sandbox/FR-304/S5`; oracle: the start worker against the mechanism double, whose first poll after the start reads no process while the address starts listening.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/application_liveness.ex -- the first missed poll answered `{:error, :exited}`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/application_failure_test.exs -- "one poll that finds nothing running does not settle a start failed"
- [x] 2.5 Record the outcome as `:application_failed` once `ash_sandbox` ships it in its closed set; oracle: S1, S2 and S4 assert the cause.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/application_liveness.ex -- the settle's `reason: :application_failed` became `:resource_cap`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/application_failure_test.exs -- "an application that exits after its start settles failed with its log"
  Result: S1, S2 and S4 failed. With `classify(:not_answering)` in `RestartApplication` put back to `:resource_cap`, S2 failed on its operation record.
