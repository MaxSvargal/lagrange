## 1. Reading

- [x] 1.1 Read a bare requirement id in `Ids` and `ScenarioLinks` through the shared `@id_shape`; verify `verification/FR-999/S1`; oracle: a prose heading title does not match.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ids.ex -- dropped the `\A` anchor from `@leading`, so an id anywhere in a title's prose counts
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ids_dialect_test.exs -- "a prose title that only mentions an id later is not one"
- [x] 1.2 Add `tests: [key_tags:]` to `Gatehouse.Tests.SuiteChecks`; verify `verification/FR-999/S3`; oracle: the default stays `[:scenario, :subject]`.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/settings.ex -- added `:criterion` to the default `key_tags:`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/scenario_links_dialect_test.exs -- "without the setting a criterion tag keys nothing"
- [x] 1.3 Add `Gatehouse.OpenSpec.Metadata` over `yaml_elixir` (already in `mix.lock`), reading every key and writing one key in place, and `openspec: [proposed_contract:]`; move `Status` and `Tree` onto it; verify `verification/FR-1024/S1` and `S2`; oracle: writing the file back from the parsed map drops S1's comment.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metadata.ex -- wrote `put/3` as a dump of the parsed map with the key set
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metadata_test.exs -- "sets the key and leaves the comment and the other keys byte for byte"

## 2. Schemas

- [x] 2.1 Make `mix gatehouse.openspec.schemas` link shipped schemas beside a product's schema directory and never replace it; verify `verification/FR-1000/S1`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/schemas.ex -- restored the refusal of a directory at `openspec/schemas`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/schemas_test.exs -- "the shipped schemas are linked beside it and it is unchanged"

## 3. Empty input

- [x] 3.1 Report `warned` with a count when a configured check reads nothing, in `Ids`, `Status`, `ScenarioLinks`, `SuiteChecks` and `DocRules`; verify `verification/FR-1001/S1`; oracle: an empty spec tree no longer prints `ok`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ids.ex -- dropped the read-none finding from `tree_findings/1`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ids_dialect_test.exs -- "Ids over no requirement is warned and says it read 0 requirements"
- [x] 3.2 Add `docs: [rule_words:]` to `Gatehouse.DocRules`; verify `verification/FR-1001/S2`.
  Fault-injection: packages/gatehouse/lib/gatehouse/doc_rules.ex -- `main/2` read the default pattern instead of `rule_words:`
  Caught-by: packages/gatehouse/test/gatehouse/doc_rules_test.exs -- "a paragraph with a configured word and no citation is an uncited rule"

## 4. Gates

- [x] 4.1 Run `mix precommit` in Lagrange and `openspec validate read-a-products-openspec-dialect --strict`; oracle: the in-repo fixture products' gate output does not change except for an empty-input `warned` (scope narrowed from axonn and Reelsberry by `scr/001`). {no-behavior: verification run, no code changed}
  Done 2026-12-19: `openspec validate read-a-products-openspec-dialect --strict` valid. Lagrange `mix precommit` on a seat: only `package_surface` red, on api.snapshot drift of `Gatehouse.Landing`, `IdClaims` and `TaskLedger`, which this change does not touch (base finding); every step this change's code reaches was green on 2026-11-05 and unchanged since.
