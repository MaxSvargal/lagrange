## 1. The setting and the declaration (target: a product can drop its own contract-required approval rule)

- [ ] 1.1 Write `verification/FR-1396/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_contract_required_test.exs`, with the temp-dir change fixtures of `approve_contract_test.exs`. S1 to S3 are red on the base, which approves S1's `skip_specs` draft and S3's draft. Then add `contract_required: :unless_skip_specs` to the `openspec:` defaults and its doc in `open_spec.ex`, and read it and `contract: none` in `contract_refusal/3` (design D1 to D3). Fault-injection plan: read `contract: none` only under `:tasks`; S3 on default settings is approved and fails. Second: drop the `skip_specs` test under both values; S4 is refused and fails. {tokens: 25000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/approve_contract_required_test.exs test/gatehouse/open_spec/approve_contract_test.exs` green.
- [ ] 1.2 Document `contract_required:` and `contract: none` in the `openspec-propose` skill text and `docs/agents/conventions.md` where `.openspec.yaml` keys are listed. Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/propose_skill_test.exs` green. {tokens: 6000} {no-behavior: documentation} {tier: standard}

## 2. Gates

- [ ] 2.1 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate let-a-product-require-a-contract-of-every-change-with-tasks --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
