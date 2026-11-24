## 1. Mark stale dependents

- [x] 1.1 Write `Gatehouse.StaleDependents` tests first: a dependency due a rebuild marks every build above it and nothing beside it; a build older than one rebuilt below it is marked, one newer above a marked build too; a stamp marks its build once a lock entry below moves. Then mark by removing `compile.elixir_scm` and stamp current builds. Oracle: marking only direct dependents keeps the first test red. {tokens: 30000}
  Verify: `mix test test/gatehouse/stale_dependents_test.exs` (in packages/gatehouse) passes.
- [x] 1.2 Run it from `Gatehouse.Gates.main/3` over the checkout and `packages/*` builds and from `Ops.Lanes.prepare/2` after `seed_builds/2`; drop the starter's `MIX_OS_DEPS_COMPILE_PARTITION_COUNT=1`. {tokens: 10000}
  Verify: in `packages/lagrange_admin_kit` with spark 2.7.10 over an ash built on 2.7.9, one mark then `mix compile --warnings-as-errors` builds with no `@_spark_dsl_opts` warning.

## 2. Gates

- [ ] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
