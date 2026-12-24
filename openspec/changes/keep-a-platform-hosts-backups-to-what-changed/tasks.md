## 1. Smaller WAL and differentials

- [ ] 1.1 Write `deployment/FR-2218/S1` and `S2` in `packages/lagrange_host/test/backups_size_test.exs`, rendering `cluster.conf.j2` and `pgbackrest.conf.j2` through `priv/bin/render.sh`; both are red before the templates change. Then add `wal_compression = zstd` under the backups branch of `cluster.conf.j2` and `repo1-bundle=y`, `repo1-block=y` to `pgbackrest.conf.j2`. Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/backups_size_test.exs` passes both. {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/databases/templates/cluster.conf.j2 -- moved `wal_compression = zstd` out of the backups branch; S1's backups-off render fails.
  Caught-by: deployment/FR-2218/S1

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
- [ ] 2.2 Converge `axonn-prod` and check `SHOW wal_compression` and the next differential's size in `pgbackrest info`. {no-behavior: production confirmation; no logic} {tier: standard}
