## 1. The drill waits for the archive

- [x] 1.1 Add `wait_archived` to `product-restore-drill.j2` and call it after `pg_switch_wal()` with the restore point's LSN. Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/backups_drill_archive_wait_test.exs` passes `deployment/FR-254/S1` and `S2`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/backups/templates/product-restore-drill.j2 -- changed `last >= segment` to `True` in wait_archived
  Caught-by: packages/lagrange_host/test/backups_drill_archive_wait_test.exs -- "a segment that never arrives fails the drill naming it, within the bound"
- [ ] 1.2 Run the drill scenarios of `ops/test/platform/backups_container_test.exs` (`--include integration_docker`) on the dev server. Verify: `deployment/FR-042/S1`, `deployment/FR-042/S2` and `deployment/FR-094/S3` pass on repeated runs under write load. {no-behavior: end-to-end confirmation on Docker; no logic} {tier: standard}

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
