## 1. The check (target: no contract test breaks when its change is archived or promoted)

- [ ] 1.1 Write `testing/FR-1535/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/contract_test_paths_test.exs`, with a temp OpenSpec tree as `checks_test.exs` builds one. Red on the base: no check reports line 4. Then add `Gatehouse.OpenSpec.ContractTestPaths` to the default checks and the `tolerated_contract_paths: []` default with its doc in `open_spec.ex` (design D1, D2). Fault-injection plan: match `__DIR__` without the `..` test; S1 reports a line that does not climb and fails. Second: skip the stale-entry finding; S2 reports nothing and fails. {tokens: 18000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/contract_test_paths_test.exs test/gatehouse/open_spec/checks_test.exs` green.

## 2. Gates

- [ ] 2.1 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate refuse-a-contract-test-path-relative-to-its-own-file --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
