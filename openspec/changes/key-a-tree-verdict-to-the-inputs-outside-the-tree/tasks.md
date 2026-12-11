## 1. Key the tree verdict to its inputs (`gates/FR-1594`)

- [ ] 1.1 Test first: `gates/FR-1594/S1` to `S5` in `packages/gatehouse/test/gatehouse/verdict_inputs_test.exs` through `Gatehouse.Verdicts.record/2` and `fetch/3` on a temporary repository, the knob through the `:env` override; `S6` through `Gatehouse.Tests.CommitGateFixture`. S2 to S4 and S6 are red on the base. Then add the digest of design D1 to `packages/gatehouse/lib/gatehouse/verdicts.ex`, write it in `record/2` and compare it in `fetch/3` (D3, D4). Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/verdict_inputs_test.exs test/gatehouse/githooks_commit_gate_standing_test.exs test/gatehouse/passed_precommit_test.exs`. Fault-injection plan: drop `lock` from the digest; S2 and S6 fail. Second: drop `env`; S4 fails. Third: compare only rows that match, so an older matching row revives; no scenario reads that, D3 is held by S2. {tokens: 60000}

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs} Run `mix openspec.check`, `mix gatehouse.openspec.ids` and the lane's precommit. Verify each exits 0. {tokens: 8000}
