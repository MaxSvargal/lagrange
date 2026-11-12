## 1. Migrations at the start

- [x] 1.1 `MaterializedApp.start_script/2` and `slot_script/3` take `migrate:`; `start/1` and `start/2` set it when the environment's last finished deployment is `:live` and none is in flight. The scripts come from `Lagrange.Hosting.StartRepair`. Each start path migrates once, a release start under `MIX_ENV=prod`, under `timeout 300` (exit 124 counts as failed) and a `flock` on the workspace where the host has one; a failed migration leaves its output in `_build/.lagrange-migrate-failed` and the server starts. `ApplicationLiveness.hold/1`, for a start that migrated, reads and removes the note through `StartRepair.record_migration_failure/1` and writes one `migration_failed` start record, redacted and capped at 4000 characters. A start whose deployments cannot be read logs that and does not migrate. Verify: `sandbox/FR-316/S1` to `S4` in `packages/lagrange_hosting/test/lagrange/hosting/start_migrations_test.exs` and `materialized_app_self_repair_test.exs` pass.

## 2. A dependency build that failed

- [x] 2.1 The start scripts run the server's launch, and the compile before a migration, through a shell step that, reading only the output before the server's boot line, removes `_build/*/lib/<dep>` for the dependency the failure names and runs once more. Verify: `sandbox/FR-317/S1` and `S2` in `materialized_app_self_repair_test.exs` pass.

## 3. The prebuilt set's completion marker

- [x] 3.1 `prewarm-build.sh` writes `.complete` after the set is checked and pruned, before the swap; `Schema.prewarm_command/0` copies only a set whose marker matches its lock and whose lock matches the workspace's, and says when the set is missing; the role's read-back requires the marker. Verify: `sandbox/FR-318/S1` and `S2` in `prewarm_complete_test.exs` pass, including a run of `prewarm-build.sh` against stubs, and `prewarm_rebuild_test.exs` passes with `--include slow`.

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate repair-a-hosted-app-at-its-start --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
