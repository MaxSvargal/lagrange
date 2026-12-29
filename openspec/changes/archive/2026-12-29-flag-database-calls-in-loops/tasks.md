## 1. The rule (`testing/FR-12194`)

- [x] 1.1 Write `testing/FR-12194/S1`..`S3` in `packages/gatehouse/test/gatehouse/source_rules/db_in_loop_test.exs`, then add `Gatehouse.SourceRules.DbInLoop`, its `usage-rules.md` entry and `api.snapshot` rows. {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/source_rules/db_in_loop_test.exs` green (4 tests, lane lgnplus1-1219).
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/db_in_loop.ex -- bind only by `=`, not `<-`
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/db_in_loop_test.exs -- "with then summed" not named

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `openspec validate flag-database-calls-in-loops --strict`, `mix openspec.check` and `mix precommit`. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
