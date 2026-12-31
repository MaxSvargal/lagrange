## 1. Facts

- [x] 1.1 Write `verification/FR-1218/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_facts_test.exs`, with fixture resources (a state machine, an embedded resource reached by `{:array, <E>}` from two attributes, two policies); red while `Facts` holds none of it. Add `ash_state_machine` as a test-only dependency of `gatehouse_openspec`. Then extend `packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/facts.ex` by spec FR-1218 and design D1, reading `AshStateMachine.Info` under `@compile {:no_warn_undefined, ...}`. Verify S1 to S3 with `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/gatehouse/open_spec/ash_verify_facts_test.exs` and the existing `ash_verify_claims_test.exs`. Fault-injection plan: key a transition by `to` instead of `from`; S1 fails on the id. Second: drop the seen set from the embedded closure; S2 fails on "only once". Oracle: a closure that reads attribute types but not argument types passes S2 and fails an argument-typed fixture row added to S2. {tokens: 35000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/facts.ex:182 -- a transition is keyed by its `to` states
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_facts_test.exs -- "the state machine and each transition are facts"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/facts.ex:42 -- the embedded closure keeps no seen set
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_facts_test.exs -- "an embedded resource is read once, through an array, a nested type or an argument"
- [x] 1.2 Add `packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/escape_hatches.ex` by design D5, and move `AshSync`'s inline note onto it; verify `ash_sync_test.exs` passes unchanged and a unit test in `ash_verify_facts_test.exs` lists a manual action, a `modify_query` and a resource-level inline change at each action it applies to. Fault-injection plan: skip resource-level steps; the resource-level row fails. Oracle: a reader that counts only `Ash.Resource.Change.Function` passes the change row and fails the inline validation row. {tokens: 20000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/escape_hatches.ex:49 -- resource-level changes are skipped
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_facts_test.exs -- "every hatch is listed, a resource-level step at each action it applies to"

## 2. Vocabulary and claims

- [x] 2.1 Write `verification/FR-1217/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_vocabulary_test.exs`; red while the keys are ungraded. Then extend `@graded` in `ash_verify/vocabulary.ex` and the claims in `ash_verify/claims.ex` (relationships, state machine, transitions, `removed:` expansion, the new Ash properties, number and `where` canonical forms, prose keys at every level). Verify S1 to S3 and the existing `ash_verify_claims_test.exs` and `ash_verify_test.exs`. Fault-injection plan: expand `removed:` with `present: true`; S2 fails on exit 1. Second: compare `states` as ordered lists; S1 fails when the fixture declares them in another order. Oracle: accepting `note` only on actions passes S1 and fails a `note:` on a scenario added to S1. {tokens: 40000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/claims.ex:154 -- a `removed:` id is claimed present
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_vocabulary_test.exs -- "a declared removal the DSL still holds is remaining work"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/claims.ex:120 -- `states` is compared as an ordered list
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_vocabulary_test.exs -- "a contract in the wider vocabulary grades 0 with no ungraded key"

## 3. Implicit facts

- [x] 3.1 Write `verification/FR-1219/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_implicit_test.exs`, with a fixture extension adding `tenant_id` and a fixture `Implicit` module; red while `implicit:` is not a setting. Then add the behaviour `Gatehouse.OpenSpec.AshVerify.Implicit`, `Gatehouse.OpenSpec.AshVerify.Implicit.Ash`, the `implicit:` key in `AshVerify.settings/1` (default `[]`), the filter of design D3 before `Creep.measure/4`, and an `implicit` list in the JSON. Verify S1 to S3 and `ash_verify_settings_test.exs`. Fault-injection plan: filter the DSL side only; S3 fails when the baseline holds a `<M>.Version` fact the DSL dropped. Second: filter claims too; S2 fails on exit 1. Oracle: a filter that matches whole resource ids only passes S3 and fails S1. {tokens: 30000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify.ex:95 -- an implicit fact's claim is left out too
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_implicit_test.exs -- "an implicit fact the contract declares is graded"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/creep.ex:72 -- a resource answered whole covers only itself
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_implicit_test.exs -- "a resource answered whole is not creep"

## 4. Creep

- [x] 4.1 Write `verification/FR-1220/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_creep_test.exs`; red while creep sees added facts only. Then extend `ash_verify/creep.ex` with `modified`, `removed`, `non_goal` and `escape_hatch` items and `notes`, add `--base REF` and the changed paths of design D7 to `mix gatehouse.openspec.ash_verify`, and add the new sections to `ash_verify/output.ex`. Verify S1 to S4, `ash_verify_test.exs` and `ash_verify_scenarios_test.exs`. Fault-injection plan: compare properties on the union of keys; S1 still passes and a baseline written before 1.1 (fewer keys) turns a kept fact into `modified`, which a row added to S1 catches. Second: let `*` cross a `/`; S3's negative row `lib/shop/billing/sub/x.ex` against `lib/*/billing/*.ex` fails. Oracle: an escape-hatch rule that skips untouched resources by contract name only passes S4 and fails a fixture where only a fact of the resource is in the delta. {tokens: 45000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/creep.ex:116 -- compares the union of the keys, not those the baseline holds
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_creep_test.exs -- "is judged on the keys the baseline holds too"
  Fault-injection: packages/gatehouse/lib/gatehouse/glob.ex:31 -- `*` crosses a `/`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_creep_test.exs -- "`*` stays within a segment and `**` crosses any number"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/creep.ex:85 -- the implicit filter reads added facts only
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_creep_test.exs -- "is no creep when a listed module answers it as implicit"

## 5. Coverage registry

- [x] 5.1 Write `verification/FR-1221/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_coverage_test.exs`, with a fixture registry module; red while `coverage_keys` is ungraded. Then add the behaviour `Gatehouse.OpenSpec.AshVerify.CoverageRegistry`, the `coverage_registry:` key and `unknown_coverage_keys` in `AshVerify.evaluate/5` and `Output`. Verify S1 to S3. Fault-injection plan: treat `{:unavailable, _}` as an empty key set; a row added to S1 for an unavailable registry fails on exit 3. Oracle: grading `coverage_keys` as satisfied with no registry set passes S2 and fails S3. {tokens: 20000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/coverage_registry.ex:19 -- an unavailable registry reads as an empty one
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_coverage_test.exs -- "an unavailable registry is a note and grades no key"

## 6. Sync

- [x] 6.1 Write `verification/FR-1222/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/ash_sync_table_test.exs`; red while the region has no checksum or tables. Then render the checksum line, the fact table and the escape-hatch table in `packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_sync.ex` by design D6, add `parse/1`, and report `edited` apart from `stale` in `run/3` and `report/2`. Regenerate Lagrange's own sidecars with `mix gatehouse.openspec.ash_sync` if any exists. Verify S1 to S3 and `ash_sync_test.exs`. Fault-injection plan: hash the whole file instead of the text after the checksum line; S2 fails on `edited`. Second: leave `|` unescaped; S1 fails on a fixture default holding `|`. Oracle: a parse that skips rows whose JSON holds `\|` passes S1 without that fixture and fails with it. {tokens: 40000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_sync/region.ex:19 -- the checksum covers its own line
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_sync_table_test.exs -- "a region that keeps its checksum and not the DSL is stale, prose outside is neither"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_sync/region.ex:55 -- `|` is left unescaped in a cell
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_sync_table_test.exs -- "a region parses back to the facts of its domain"

## 7. Template

- [ ] 7.1 Add the keys of `verification/FR-1217`, `implicit:` and `coverage_registry:` to `packages/gatehouse_openspec/priv/openspec/schemas/lagrange/templates/contract.yaml`; verify by reading it against `Vocabulary.graded/0`. {no-behavior: template text only} {tokens: 8000}

## 8. Consumers

- [ ] 8.1 Axonn: take the pin, run `mix gatehouse.openspec.ash_sync`, and grade each open change with `mix gatehouse.openspec.ash_verify <change> --format json`; record each new exit 2 under `modified` or `removed` in the hand-back, and fix none without its owner. Verify `mix prepush` in Axonn. {no-behavior: product pin and report} {tokens: 25000}
- [ ] 8.2 RESHER: take the pin; add its `Implicit` module (tenancy attribute and `belongs_to`, paper-trail versions relationship and `<M>.Version`, `archived_at`) and its `CoverageRegistry` module over `docs/coverage/registry.csv`; set `ash_verify: [implicit: [Gatehouse.OpenSpec.AshVerify.Implicit.Ash, <its module>], coverage_registry: <its module>]` and the `keys:` of `verification/FR-991` when that lands; rewrite its alias spellings by its SCR route (design.md, Open questions); add root aliases for `resher.contract.verify` and `openspec.ash.sync`; delete `tools/gates/contract.ex`, `contract_verify.ex`, `ash_model.ex`, `ash_sync.ex`, `tools/mix/tasks/resher.contract.verify.ex` and `openspec.ash.sync.ex` with their tests. Verify every open RESHER change grades with the exit code its own grader gave, and `mix prepush` in RESHER. {no-behavior: product pin and deletion} {tokens: 50000}

## 9. Gates

- [ ] 9.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate verify-and-sync-a-products-richer-ash-contract --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: gate}
