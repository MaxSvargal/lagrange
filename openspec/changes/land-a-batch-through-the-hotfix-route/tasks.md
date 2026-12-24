## 1. The batch (`landing/FR-009`)

- [ ] 1.1 Extend `Gatehouse.HotfixLand` with named branches, the lock, the regenerate, format and OpenSpec steps, the retry and the queued check; `landing/FR-009/S1` to `S3` in `packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs` over real repositories. {tokens: 60000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/hotfix_land_batch_test.exs test/gatehouse/hotfix_land_test.exs`.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate land-a-batch-through-the-hotfix-route --strict`; each exits 0. {tokens: 10000} {tier: standard}
