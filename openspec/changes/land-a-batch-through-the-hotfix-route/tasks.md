## 1. The batch (`landing/FR-009`)

- [x] 1.1 Extend `Gatehouse.HotfixLand` with named branches, the lock, the regenerate, format and OpenSpec steps, the retry and the queued check; `landing/FR-009/S1` to `S3` in `packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs` over real repositories. {tokens: 60000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/hotfix_land_batch_test.exs test/gatehouse/hotfix_land_test.exs`.
  Fault-injection: packages/gatehouse/lib/gatehouse/hotfix_land.ex:479 -- a conflicting branch was not kept among the skipped
  Caught-by: packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs:51 -- the batch reported success with a branch left out (landing/FR-009/S1)
  Fault-injection: packages/gatehouse/lib/gatehouse/hotfix_land.ex:209 -- a main that moved was not merged again
  Caught-by: packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs:84 -- the landing ended with exit 11 (landing/FR-009/S2)
  Fault-injection: packages/gatehouse/lib/gatehouse/hotfix_land.ex:189 -- a second landing did not wait for the lock
  Caught-by: packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs:115 -- the second batch ran (landing/FR-009/S3)

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate land-a-batch-through-the-hotfix-route --strict`; each exits 0. {tokens: 10000} {tier: standard}
