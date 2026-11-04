## 1. Reading

- [ ] 1.1 Read a bare requirement id in `Ids` and `ScenarioLinks` through the shared `@id_shape`; verify `verification/FR-999/S1`; oracle: a prose heading title does not match.
- [ ] 1.2 Add `openspec: [metadata:]` and read it in `Status` and the change loaders; verify `verification/FR-999/S2`; oracle: without the setting, `x-status:` is not read.
- [ ] 1.3 Add `tests: [key_tags:]` to `Gatehouse.Tests.SuiteChecks`; verify `verification/FR-999/S3`; oracle: the default stays `[:scenario, :subject]`.
- [ ] 1.4 Add `Gatehouse.OpenSpec.Metadata` over `yaml_elixir` (already in `mix.lock`), reading through the key map and writing one key in place, and `openspec: [proposed_contract:]`; move `Status` and `Tree` onto it; verify `verification/FR-1017/S1` and `S2`; oracle: writing the file back from the parsed map drops S1's comment.

## 2. Schemas

- [ ] 2.1 Make `mix gatehouse.openspec.schemas` link shipped schemas beside a product's schema directory and never replace it; verify `verification/FR-1000/S1`.

## 3. Empty input

- [ ] 3.1 Report `warned` with a count when a configured check reads nothing, in `Ids`, `Status`, `ScenarioLinks`, `SuiteChecks` and `DocRules`; verify `verification/FR-1001/S1`; oracle: an empty spec tree no longer prints `ok`.
- [ ] 3.2 Add `docs: [rule_words:]` to `Gatehouse.DocRules`; verify `verification/FR-1001/S2`.

## 4. Gates

- [ ] 4.1 Run `mix precommit` in Lagrange, axonn and Reelsberry, and `openspec validate read-a-products-openspec-dialect --strict`; oracle: neither product's gate output changes except for an empty-input `warned`.
