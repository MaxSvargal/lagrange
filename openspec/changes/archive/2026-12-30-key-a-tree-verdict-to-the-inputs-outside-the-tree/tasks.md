## 1. Key the tree verdict to its inputs (`gates/FR-1594`)

- [x] 1.1 Test first: `gates/FR-1594/S1` to `S5` in `packages/gatehouse/test/gatehouse/verdict_inputs_test.exs` through `Gatehouse.Verdicts.record/2` and `fetch/3` on a temporary repository, the knob through the `:env` override; `S6` through `Gatehouse.Tests.CommitGateFixture`. S2 to S4 and S6 are red on the base. Then add the digest of design D1 to `packages/gatehouse/lib/gatehouse/verdicts.ex`, write it in `record/2` and compare it in `fetch/3` (D3, D4). Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/verdict_inputs_test.exs test/gatehouse/githooks_commit_gate_standing_test.exs test/gatehouse/passed_precommit_test.exs`. Fault-injection plan: drop `lock` from the digest; S2 fails. Second: drop `settings`; S3 and S6 fail. Third: drop `env`; S4 fails. {tokens: 60000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/verdicts.ex:128 -- dropped `lock`, `settings` and `env` from the digest, one at a time
  Caught-by: packages/gatehouse/test/gatehouse/verdict_inputs_test.exs:38 -- S2 failed without `lock`, S3 and S6 without `settings`, S4 without `env`
  Notes: S3 and S6 varied `base`, which the later fork check also reads, so a missing `settings` went unseen; they now vary `table`. Injected on 2026-12-30.

## 2. Gates

- [x] 2.1 {no-behavior: gate runs} Run `mix openspec.check`, `mix gatehouse.openspec.ids` and the lane's precommit. Verify each exits 0. {tokens: 8000} {tier: gate}
