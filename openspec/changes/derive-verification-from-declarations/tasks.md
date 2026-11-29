## 1. Anatomy and inventory, report-only (stage 1, lands alone)

- [x] 1.1 Write `testing/FR-1267/S1` to `S3` first in `packages/lagrange_test_kit/test/lagrange_test_kit/kit_test.exs` over a fixture extension; red while no behaviour exists. Then add `LagrangeTestKit.Kit` (callbacks of design decision 1), discovery among loaded modules, `use LagrangeTestKit.Laws, domains:` and the kits check. Verify the test file. {tokens: 70000}
  Fault-injection plan: discovery returns only the first kit found, and then the part check skips `mutant`.
  Caught-by plan: `kit_test.exs` S1 (a second kit's laws do not run) and S3.
  Verified 2026-11-29 by lane tkfinish-1129 on 178: `lagrange-lane-gate lagrange step:affected` ran `test/lagrange_test_kit/kit_test.exs` and `test/mix/tasks/lagrange_test_kit.inventory_test.exs`: `lagrange_test_kit: Result: 8 passed` (S1 to S3 and the two tests `use LagrangeTestKit.Laws` generates), `affected: passed`; `precommit-step:package_surface` passed. Fault lines reasoned from the assertions, not injected in this lane.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/kit.ex -- kits/1 (`:41`) keeps only the first kit found
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/kit_test.exs:8 (testing/FR-1267/S1), the SecondLawKit test and the two-kit list
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/kit.ex -- the law part check (`:169`) skips `mutant`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/kit_test.exs:39 (testing/FR-1267/S3)
- [x] 1.2 Write `testing/FR-1268/S1` to `S3` first in `packages/lagrange_test_kit/test/mix/tasks/lagrange_test_kit.inventory_test.exs`; then add `mix lagrange_test_kit.inventory` with per-declaration counts and the `inventory: :gate` setting. Verify the test file. {tokens: 50000}
  Fault-injection plan: a fact with a `custom` reason counts as uncovered, and then gate mode exits 0.
  Caught-by plan: `lagrange_test_kit.inventory_test.exs` S2 and S3.
  Verified 2026-11-29 by lane tkfinish-1129 on 178 in the same `step:affected` run (`lagrange_test_kit: Result: 8 passed`). Fault lines reasoned from the assertions, not injected in this lane.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/kit.ex -- inventory/2 (`:106`) reads a custom entry as uncovered
  Caught-by: packages/lagrange_test_kit/test/mix/tasks/lagrange_test_kit.inventory_test.exs:20 (testing/FR-1268/S2), the `1 custom` count
  Fault-injection: packages/lagrange_test_kit/lib/mix/tasks/lagrange_test_kit.inventory.ex -- the gate check (`:39`) never raises
  Caught-by: packages/lagrange_test_kit/test/mix/tasks/lagrange_test_kit.inventory_test.exs:29 (testing/FR-1268/S3)
- [ ] 1.3 Add `Lagrange.Resource.TestKit.Kit` in `packages/lagrange_resource/test_kit/` over the derivations that run today (`verification/FR-013`, `FR-014`, `FR-016`, `FR-018`, `FR-059`, `testing/FR-038`, `FR-296`, `FR-1086`), each law with its requirement and a mutant, and record the inventory's counts on Lagrange's fixtures in design.md Context as `MEASURED <date>`. Verify `mix test` in `packages/lagrange_resource` and the inventory task on its fixtures. {tokens: 60000}
  Fault-injection plan: one law is registered with the wrong requirement id.
  Caught-by plan: the kits check of 1.1 resolving each requirement id against `openspec/specs`.

## 2. Harness: one scope, one world

- [ ] 2.1 Write `testing/FR-1269/S1` to `S3` first in `packages/lagrange_test_kit/test/lagrange_test_kit/scope_case_test.exs`; then build `Lagrange.Scope` from tags in the kit's `DataCase` and accept `scope:` in `Seed` and the examples runner. Verify the test file. {tokens: 50000}
  Fault-injection plan: the tag's actor kind is ignored and the default used, and then `:system` keeps authorization on.
  Caught-by plan: `scope_case_test.exs` S1 and S3.
- [ ] 2.2 Write `testing/FR-1270/S1` to `S3` first in `packages/lagrange_test_kit/test/lagrange_test_kit/world_test.exs`; then build the product module's world into the tier's template under a digest of the product module, accounts and tenancy resources and migrations, and refuse writes to the world's tenants. Needs the sibling's product module. Verify the test file. {tokens: 80000}
  Fault-injection plan: the digest leaves out the product module, and then the write guard is removed.
  Caught-by plan: `world_test.exs` S2 and S3.

## 3. Proof

- [ ] 3.1 Write `verification/FR-1240/S1` and `S2` first in `packages/lagrange_resource/test/lagrange/resource/kit_mutants_test.exs`; then add the mutant runner that applies each law's declaration edit to a fixture and expects the law red. Verify the test file. {tokens: 60000}
  Fault-injection plan: the runner checks only that the law passes on the fixture.
  Caught-by plan: `kit_mutants_test.exs` S2.
- [ ] 3.2 Write `verification/FR-1241/S1` first in `packages/gatehouse/test/gatehouse/mutation_kit_partitions_test.exs`; then make each package's `test_kit/` a partition of the mutation ceiling step. Verify the test file. {tokens: 30000}
  Fault-injection plan: the partition list leaves out `test_kit/`.
  Caught-by plan: `mutation_kit_partitions_test.exs` S1.

## 4. Contracts on actions

- [ ] 4.1 Write `verification/FR-1247/S1` to `S3` first in `packages/lagrange_resource/test/lagrange/resource/verification_requires_test.exs`; then add `requires` to `Lagrange.Resource.Verification` with a before-action change through `Lagrange.Verification.Runtime`, and pass the record before to `ensures`. Verify the test file and `mix test` in `packages/lagrange_resource`. {tokens: 60000}
  Fault-injection plan: `requires` runs after the action's changes, and then the caller's line is dropped from the failure.
  Caught-by plan: `verification_requires_test.exs` S2.
- [ ] 4.2 Write `verification/FR-005/S3` and `S4` first in `packages/lagrange_resource/test/lagrange/verification/production_mode_test.exs`, keeping S1 and S2 green; then add `:refuse` with per-contract overrides and blame to `Lagrange.Verification.Runtime`, and force `:assert` in dev and test. Verify the test file. {tokens: 50000}
  Fault-injection plan: `:refuse` returns the error after the transaction commits, and then dev reads the production mode.
  Caught-by plan: `production_mode_test.exs` S3 (a row is written) and S4.
- [ ] 4.3 Write `verification/FR-1248/S1` to `S3` first in `packages/lagrange_resource/test/lagrange/resource/contract_property_test.exs`; then filter the derived property's draws by `requires`, hold `ensures` and the invariants whose `after` names the action, and fail on an empty filter. Verify the test file. {tokens: 50000}
  Fault-injection plan: an empty filter passes, and then invariants are not checked.
  Caught-by plan: `contract_property_test.exs` S2 and S3.

## 5. Rows and new derivations

- [ ] 5.1 Write `verification/FR-1246/S1` and `S2` first in `packages/lagrange_engine/test/lagrange/test_kit/examples_draw_test.exs`; then add `draw/1` to table rows, run drawn rows under the gate's profile and print a shrunk literal row. Verify the test file. {tokens: 60000}
  Fault-injection plan: the printed row keeps the generator, not the shrunk value.
  Caught-by plan: `examples_draw_test.exs` S2.
- [ ] 5.2 Write `verification/FR-1242/S1` to `S3` first in `packages/lagrange_resource/test/lagrange/resource/matrix_pairs_test.exs`; then add the deterministic pairwise builder and use it for precommit's real calls of the sibling's matrix. Needs the sibling's matrix. Verify the test file. {tokens: 50000}
  Fault-injection plan: the builder drops the last dimension, and then it seeds from the clock.
  Caught-by plan: `matrix_pairs_test.exs` S1 and S3.
- [ ] 5.3 Write `verification/FR-1243/S1` to `S3` first in `packages/lagrange_resource/test/lagrange/resource/identity_round_trip_test.exs`; then derive identity collision tests and attribute round-trip properties in the resource kit, each with its mutant. Verify the test file. {tokens: 50000}
  Fault-injection plan: the collision test writes the second record in another tenant.
  Caught-by plan: `identity_round_trip_test.exs` S1 and S2.
- [ ] 5.4 Write `verification/FR-1244/S1` to `S3` first in `packages/lagrange_engine/test/lagrange/engine/declared_laws_test.exs`; then add `commutes`, `conserves` and `compensates` and their derived properties. Needs `declare-invariants-once` for the shared reference shape. Verify the test file. {tokens: 80000}
  Fault-injection plan: `commutes` compares one order with itself, and then `conserves` reads the measure after both sides.
  Caught-by plan: `declared_laws_test.exs` S1 and S2.
- [ ] 5.5 Write `verification/FR-1245/S1` and `S2` first in `packages/lagrange_resource/test/lagrange/resource/golden_form_test.exs`; then add the `golden` entity and its check, and its re-record through `mix fix`. Verify the test file. {tokens: 40000}
  Fault-injection plan: volatile fields are blanked in the golden file only.
  Caught-by plan: `golden_form_test.exs` S2.

## 6. Examples in code

- [ ] 6.1 Write `verification/FR-1249/S1` and `S2` first in `packages/gatehouse/test/gatehouse/dsl_examples_test.exs`; then add the step and add `examples:` to every public entity and section under `packages/` (83 today). Verify the test file and the step on the tree. {tokens: 90000}
  Fault-injection plan: the step walks entities but not sections.
  Caught-by plan: a section fixture in `dsl_examples_test.exs` S1.
- [ ] 6.2 Write `verification/FR-1250/S1` and `S2` first in `packages/gatehouse/test/gatehouse/usage_rules_generated_test.exs`; then write the generated part into each DSL package's `usage-rules.md` between markers and wire `mix fix`. Verify the test file and `mix usage_rules.sync --check`. {tokens: 50000}
  Fault-injection plan: regeneration rewrites the whole file.
  Caught-by plan: `usage_rules_generated_test.exs` S2.
- [ ] 6.3 Write `verification/FR-1251/S1` and `S2` first in `packages/gatehouse/test/gatehouse/doctest_purity_test.exs`; then add the purity and coverage checks over xref. Verify the test file and the step on the tree. {tokens: 50000}
  Fault-injection plan: the purity check reads only the documented function, not its module's private calls.
  Caught-by plan: a fixture in S1 that reaches the repo through a private function.

## 7. Fitness functions

- [ ] 7.1 Write `verification/FR-1252/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/domain_boundary_test.exs`; then make the generator and the product preset write domain boundaries with exports from the code interface. Verify the test file. {tokens: 60000}
  Fault-injection plan: exports list every resource of the domain.
  Caught-by plan: `domain_boundary_test.exs` S1.
- [ ] 7.2 Write `verification/FR-1253/S1` to `S3` first in `packages/gatehouse/test/gatehouse/rule_checks_test.exs`; then add the rule-line step, name resolution and the `unchecked_rules.ceiling` ledger seeded with today's counts. Verify the test file and the step on the tree. {tokens: 60000}
  Fault-injection plan: an unknown check name is accepted.
  Caught-by plan: `rule_checks_test.exs` S2.
- [ ] 7.3 Write `verification/FR-1254/S1` first in `packages/lagrange_gen/test/lagrange_gen/fresh_entity_gates_test.exs`; then make `mix lagrange_gen.gen.entity` write the verification section, the companion and the kit `use`. Verify the test file (heavy: a generated product). {tokens: 70000}
  Fault-injection plan: the generator omits the companion.
  Caught-by plan: `fresh_entity_gates_test.exs` S1 (the inventory reports uncovered outcomes).

## 8. Lanes never overlap

- [ ] 8.1 Write `coding-loop/FR-402/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/claim_derivation_test.exs`; then add `path:` and `req:` locks to `Lagrange.Loop.Locks` and write the lock list with the claim ref. Verify the test file and `locks_test.exs`. {tokens: 50000}
  Fault-injection plan: paths conflict only when equal, and then added requirements are claimed.
  Caught-by plan: `claim_derivation_test.exs` S1 and S3.
- [ ] 8.2 Write `coding-loop/FR-403/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/claim_check_test.exs`; then add `Claims.check/2` and call it from `claim`, the watch and the lane start command. Verify the test file and `claims_test.exs`. {tokens: 50000}
  Fault-injection plan: `claim` writes the ref before the check, and then a lapsed claim refuses.
  Caught-by plan: `claim_check_test.exs` S1 (a ref for B exists) and S3.

## 9. Selection and ratchets

- [ ] 9.1 Write `testing/FR-1271/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/affected_declaration_test.exs`; then tag derived tests by subject key and select them from the diff's closure. Record `MEASURED <date>` per design.md's method before and after on RESHER. Verify the test file. {tokens: 60000}
  Fault-injection plan: selection by file, not by subject key.
  Caught-by plan: `affected_declaration_test.exs` S1.
- [ ] 9.2 Write `testing/FR-1272/S1` to `S3` first in `packages/lagrange_test_kit/test/mix/tasks/lagrange_test_kit.hand_lines_test.exs`; then widen the sibling's per-resource `hand_lines.ceiling` key to inventory declarations and add the `gate_tool` row. Needs the sibling's task. Verify the test file. {tokens: 50000}
  Fault-injection plan: a green run raises a row, and then the `# change:` tail is ignored.
  Caught-by plan: `lagrange_test_kit.hand_lines_test.exs` S2 and S3.

## 10. Gates

- [ ] 10.1 Run `mix precommit`, `openspec validate derive-verification-from-declarations --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
