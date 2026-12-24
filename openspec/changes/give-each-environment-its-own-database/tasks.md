## 1. The environment store

- [ ] 1.1 Write `sandbox/FR-1569/S1` to `S3` first in `packages/lagrange_hosting/test/lagrange/hosting/environment_database_test.exs` against the sandbox cluster the suite already starts; S1 and S2 are red today. Then widen the identifier and add an environment create in `packages/lagrange_hosting/lib/lagrange/hosting/data_store.ex`, call it from the environment path of `packages/lagrange_hosting/lib/lagrange/hosting/provision.ex`, and claim `env_` stores in `packages/lagrange_hosting/lib/lagrange/hosting/reap_storage.ex` (design D1, D2). Verify the file and `reap_storage_test.exs` pass. {tokens: 40000} {tier: standard}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/reap_storage.ex -- environment claims are not read: S2 fails with the live environment's store listed as an orphan
  Oracle: an identifier built from the sandbox id passes S1's create and fails its name assertion.

## 2. Roles

- [ ] 2.1 Write `sandbox/FR-1570/S1` to `S3` first in `packages/lagrange_hosting/test/lagrange/hosting/environment_roles_test.exs`; red today. Then create the migrator and row roles with their grants and default privileges, run the migrate phase as the migrator, and set the platform role's timeout and limit (design D3). Verify the file passes. {after: 1.1} {tokens: 40000}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/data_store.ex -- default privileges left out: S2 fails on a table created by a later migration
  Oracle: a row role that owns the tables passes S1's insert and fails S3's `CREATE TABLE` refusal.

## 3. Pools on demand

- [ ] 3.1 Write `sandbox/FR-1571/S1` and `S2` first in `packages/lagrange_hosting/test/lagrange/hosting/environment_pool_test.exs` with the idle period from config set to 100 ms; red today. Then add `Lagrange.Hosting.EnvironmentPool` (registry, dynamic supervisor, idle stop) under the hosting supervisor (design D4). Verify the file passes. {after: 1.1} {tokens: 25000} {tier: standard}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/environment_pool.ex -- the idle timer is not reset by a checkout: S2 fails with the pool stopped under steady use

## 4. Docs and gates

- [ ] 4.1 Name the store, its roles and the pool in `packages/lagrange_hosting/usage-rules.md`. Verify `openspec validate give-each-environment-its-own-database --strict` exits 0. {no-behavior: documentation} {tokens: 5000} {tier: standard}
- [ ] 4.2 Run the lane gate and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tokens: 5000} {tier: standard}
