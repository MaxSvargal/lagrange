## 1. The refusal

- [ ] 1.1 Write `verification/FR-1187/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_contract_test.exs`; red while a change with tasks and no contract is approved. Then add the refusal to `Gatehouse.OpenSpec.Approve`, before the proposed-contract move, with its fix text and a friction row. Verify with `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/gatehouse/open_spec/approve_contract_test.exs`. Fault-injection plan: apply the refusal to `skip_specs: true` changes; S2 fails on the exempt draft. Oracle: a refusal that checks only `contract.yaml` passes S1 and fails S2's waiting `proposed/contract.yaml`. {tokens: 20000}

## 2. The skill

- [ ] 2.1 Write `verification/FR-1187/S3` first in `packages/gatehouse_openspec/test/propose_skill_test.exs`, reading the shipped skill text; red while the skill does not require the file. Then edit the `openspec-propose` skill under `packages/gatehouse_openspec/usage-rules/skills/openspec-propose` to write `proposed/contract.yaml`. Verify with `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/propose_skill_test.exs`. Fault-injection plan: delete the contract line from the skill; S3 fails. Oracle: a test that greps for the word "contract" anywhere passes with a stray mention and fails the check for the file path `proposed/contract.yaml`. {tokens: 15000}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate require-a-proposed-contract-to-approve --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
