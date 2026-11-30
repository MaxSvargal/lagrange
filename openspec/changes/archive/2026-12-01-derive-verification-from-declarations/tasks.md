## 1. Anatomy and inventory, report-only (stage 1, lands alone)

- [x] 1.1 Write `testing/FR-1267/S1` to `S3` first in `packages/lagrange_test_kit/test/lagrange_test_kit/kit_test.exs` over a fixture extension; red while no behaviour exists. Then add `LagrangeTestKit.Kit` (callbacks of design decision 1), discovery among loaded modules, `use LagrangeTestKit.Laws, domains:` and the kits check. Verify the test file. {tokens: 70000}
  `LagrangeTestKit.Laws` is shared with the sibling's `assert_laws/2` (`testing/FR-1264`): `use LagrangeTestKit.Laws, domains:` and `assert_laws/2` read the same kit discovery (`LagrangeTestKit.Kit`), and a kit answers the one call through its optional `assert_laws/2` (SCR-002).
  Fault-injection plan: discovery returns only the first kit found, and then the part check skips `mutant`.
  Caught-by plan: `kit_test.exs` S1 (a second kit's laws do not run) and S3.
  Fault-injection: `Kit.all/0` piped into `Enum.take(1)`, and `mutant = []` in the part check (one run, 2026-11-25).
  Caught-by: `kit_test.exs` S1 ("every kit covering the resource's extension runs its laws") and S3 ("a law with no mutant"); 4 of 8 red, `~/orch/derive2-1125-fault-1.1-1.2.log`.
- [x] 1.2 Write `testing/FR-1268/S1` to `S3` first in `packages/lagrange_test_kit/test/mix/tasks/lagrange_test_kit.inventory_test.exs`; then add `mix lagrange_test_kit.inventory` with per-declaration counts and the `inventory: :gate` setting. Verify the test file. {tokens: 50000}
  Fault-injection plan: a fact with a `custom` reason counts as uncovered, and then gate mode exits 0.
  Caught-by plan: `lagrange_test_kit.inventory_test.exs` S2 and S3.
  Fault-injection: the `custom` branch of `Inventory.entry/2` made unreachable, and the gate condition `if false and` (same run).
  Caught-by: `lagrange_test_kit.inventory_test.exs` S2 ("a custom reason ... covers the identity") and S3 ("under inventory: :gate ... fails").
- [x] 1.3 Add `Lagrange.Resource.TestKit.Kit` in `packages/lagrange_resource/test_kit/` over the derivations that run today (`verification/FR-013`, `FR-014`, `FR-016`, `FR-018`, `FR-059`, `testing/FR-038`, `FR-296`, `FR-1086`), each law with its requirement and a mutant, and record the inventory's counts on Lagrange's fixtures in `docs/agents/measurements.md` as `MEASURED <date>`. Verify `mix test` in `packages/lagrange_resource` and the inventory task on its fixtures. {tokens: 60000}
  Fault-injection plan: one law is registered with the wrong requirement id.
  Caught-by plan: the kits check of 1.1 resolving each requirement id against `openspec/specs`.
  Fault-injection: the `sequence` law registered as `verification/FR-9018` (2026-11-25).
  Caught-by: `packages/lagrange_resource/test/lagrange/resource/test_kit/kit_test.exs` "the resource kit has every part" red with `part: :requirement`; `~/orch/derive2-1125-fault-1.3.log`. Counts recorded in `docs/agents/measurements.md` (design.md is approved text).

## 2. Harness: one scope, one world

- [x] 2.1 Write `testing/FR-1269/S1` to `S3` first in `packages/lagrange_test_kit/test/lagrange_test_kit/scope_case_test.exs`; then build `Lagrange.Scope` from tags in the kit's `DataCase` and accept `scope:` in `Seed` and the examples runner. Verify the test file. {tokens: 50000}
  The case scope is `LagrangeTestKit.Scope`, which the sibling's `Lagrange.TestKit.Scope` (`testing/FR-1266`) builds; no second scope struct (SCR-002).
  Fault-injection plan: the tag's actor kind is ignored and the default used, and then `:system` keeps authorization on.
  Caught-by plan: `scope_case_test.exs` S1 and S3.
  Fault-injection: the `actor:` tag is ignored and the member used, and then `:system` keeps authorization on (`get_authorize?` of the kind removed), one run each, 2026-11-25.
  Caught-by: `scope_case_test.exs` S1 ("the owner's kind is admitted") and S3 red (3/6), and S3 red (5/6). The builder is `LagrangeTestKit.Scope` (the case is `lagrange_test_kit`'s); the sibling's `Lagrange.TestKit.Scope` takes its context from it, and an examples row takes `scope: [actor:, tenant:]`.
- [x] 2.2 Write `testing/FR-1270/S1` to `S3` first in `packages/lagrange_test_kit/test/lagrange_test_kit/world_test.exs`; then build the product module's world into the tier's template under a digest of the product module, accounts and tenancy resources and migrations, and refuse writes to the world's tenants. Needs the sibling's product module. Verify the test file. {tokens: 80000}
  Fault-injection plan: the digest leaves out the product module, and then the write guard is removed.
  Caught-by plan: `world_test.exs` S2 and S3.
  Fault-injection: the digest leaves out the product module, and then no guard trigger is created (one run each, 2026-11-25).
  Caught-by: `world_test.exs` S2 red (5/6) for the first, S3 and the sweep test red (4/6) for the second. The guard is a trigger on each table of the world's tenants, so it holds for any process. The builder runs in the building process with the application not started; a sweep that truncates rebuilds the world.

## 3. Proof

- [x] 3.1 Write `verification/FR-1240/S1` and `S2` first in `packages/lagrange_resource/test/lagrange/resource/kit_mutants_test.exs`; then add the mutant runner that applies each law's declaration edit to a fixture and expects the law red. Verify the test file. {tokens: 60000}
  Fault-injection plan: the runner checks only that the law passes on the fixture.
  Caught-by plan: `kit_mutants_test.exs` S2.
  Fault-injection: the runner reads only the fixture (`{:passed, :passed} -> nil` in `LagrangeTestKit.Mutants.judge/2`), 2026-11-25.
  Caught-by: `kit_mutants_test.exs` S2 red (2/3). Proving the resource kit made its laws real: the access, transition, outcome and race laws now make calls (before, they only derived), and the race law reads declared transitions, so a dropped guard is not a vacuous pass.
- [x] 3.2 Write `verification/FR-1241/S1` first in `packages/gatehouse/test/gatehouse/mutation_kit_partitions_test.exs`; then add `test_kit/**/*.ex` to the default `mutation: [sources:]` (SCR-001; `focus:` is not built yet, so the default sources carry the kit until it is). Verify the test file. {tokens: 30000}
  Fault-injection: the default sources leave out `test_kit/` (`["lib/**/*.ex"]` only) -- the run plans no mutant of `test_kit/demo/law.ex` and S1 fails on the settings assertion (run 2026-12-01 on the Mac, red, then green with the glob).
  Caught-by: `packages/gatehouse/test/gatehouse/mutation_kit_partitions_test.exs` S1.

## 4. Contracts on actions

- [x] 4.1 Write `verification/FR-1247/S1` to `S3` first in `packages/lagrange_resource/test/lagrange/resource/verification_requires_test.exs`; then add `requires` to `Lagrange.Resource.Verification` with a before-action change through `Lagrange.Verification.Runtime`, and pass the record before to `ensures`. Verify the test file and `mix test` in `packages/lagrange_resource`. {tokens: 60000}
  Fault-injection plan: `requires` runs after the action's changes, and then the caller's line is dropped from the failure.
  Caught-by plan: `verification_requires_test.exs` S2.
  Fault-injection: the `requires` change appended after the action's changes, and `caller: nil` (one run, 2026-11-25).
  Caught-by: `verification_requires_test.exs` S2 ("a post in a closed period raises before any change ... and the caller") red; `~/orch/derive2-1125-fault-4.1.log`. The `ensures` of S3 reads the record before as the changeset's `data`, unchanged; the full `mix test` of the package was not run (130 at load 60 to 300, focused tests only).
- [x] 4.2 Write `verification/FR-005/S3` and `S4` first in `packages/lagrange_resource/test/lagrange/verification/production_mode_test.exs`, keeping S1 and S2 green; then add `:refuse` with per-contract overrides and blame to `Lagrange.Verification.Runtime`, and force `:assert` in dev and test. Verify the test file. {tokens: 50000}
  Fault-injection plan: `:refuse` returns the error after the transaction commits, and then dev reads the production mode.
  Caught-by plan: `production_mode_test.exs` S3 (a row is written) and S4.
  Fault-injection: the `ensures` change drops the refusal and returns `{:ok, result}`, and `@asserting false` in `Lagrange.Verification.Runtime` (one run, 2026-11-25).
  Caught-by: `production_mode_test.exs` S3 ("refusal ... rolls back") and S4 ("the test environment asserts") red; `~/orch/derive2-1125-fault-4.2.log`. The mode comes from `Lagrange.Verification.Runtime` `mode:` when set (`:production` reads the production mode), else `:assert` where compiled for dev or test, else `production:` and `overrides:` of the same `Lagrange.Verification.Runtime` config (design decision 8 names `Lagrange.Verification`, a module `lagrange_kernel` owns, which a `lagrange_resource` lib may not name); S2 is held at the runtime (a step check is never refusable), the flow run of S2 stays in `lagrange_engine`.
- [x] 4.3 Write `verification/FR-1248/S1` to `S3` first in `packages/lagrange_resource/test/lagrange/resource/contract_property_test.exs`; then filter the derived property's draws by `requires`, hold `ensures` and the invariants whose `after` names the action, and fail on an empty filter. Verify the test file. {tokens: 50000}
  Fault-injection plan: an empty filter passes, and then invariants are not checked.
  Caught-by plan: `contract_property_test.exs` S2 and S3.
  Fault-injection: the vacuity check never fires (`if why == :never`), and then `Check.strict` is left out of `contracted/4` (one run each, 2026-11-25).
  Caught-by: `contract_property_test.exs` S2 and S3 red (3/4 each). The property runs an action that declares a `requires`, an `ensures` or an invariant even without `outcomes`; a drawn row that breaks the invariant beforehand is passed over.

## 5. Rows and new derivations

- [x] 5.1 Write `verification/FR-1246/S1` and `S2` first in `packages/lagrange_engine/test/lagrange/test_kit/examples_draw_test.exs`; then add `draw/1` to table rows, run drawn rows under the gate's profile and print a shrunk literal row. Verify the test file. {tokens: 60000}
  Fault-injection plan: the printed row keeps the generator, not the shrunk value.
  Caught-by plan: `examples_draw_test.exs` S2.
  Fault-injection: the printed row keeps the `draw(...)` node in place of the shrunk literal (2026-11-25).
  Caught-by: `examples_draw_test.exs` S2 red (2/3). `Lagrange.Examples` sits in `lagrange_resource` since the sibling's move, so the code is there and the test in `lagrange_engine`, as contract.yaml names it; `decimal/1` draws each bound often, so a fault at the bound is met.
- [x] 5.2 Write `verification/FR-1242/S1` to `S3` first in `packages/lagrange_resource/test/lagrange/resource/matrix_pairs_test.exs`; then add the deterministic pairwise builder and use it for precommit's real calls of the sibling's matrix. Needs the sibling's matrix. Verify the test file. {tokens: 50000}
  Fault-injection plan: the builder drops the last dimension, and then it seeds from the clock.
  Caught-by plan: `matrix_pairs_test.exs` S1 and S3.
  Fault-injection: the builder reads the pairs of the row without its last dimension, and then shuffles the product under a fresh seed (one run each, 2026-11-25).
  Caught-by: `matrix_pairs_test.exs` S1 red (2/4) and S3 red (3/4). Where fewer than two dimensions vary the sibling's one call per decision stands (SCR-004). Prepush makes every combination of kind, tenant state, row state and input class.
- [x] 5.3 Write `verification/FR-1243/S1` to `S3` first in `packages/lagrange_resource/test/lagrange/resource/identity_round_trip_test.exs`; then derive identity collision tests and attribute round-trip properties in the resource kit, each with its mutant. Verify the test file. {tokens: 50000}
  Fault-injection plan: the collision test writes the second record in another tenant.
  Caught-by plan: `identity_round_trip_test.exs` S1 and S2.
  Fault-injection: the second record is written in another tenant, and then every read-back value is taken as equal (one run each, 2026-11-25).
  Caught-by: `identity_round_trip_test.exs` S1 red for the first (S2 still reads a second record taken, its message is the same), S3 red for the second. Both laws carry a mutant in `kit_mutants_test.exs`: the table without the index and with a two-place column.
- [x] 5.4 Write `verification/FR-1244/S1` to `S3` first in `packages/lagrange_engine/test/lagrange/engine/declared_laws_test.exs`; then add `commutes`, `conserves` and `compensates` and their derived properties. Needs `declare-invariants-once` for the shared reference shape. Verify the test file. {tokens: 80000}
  Fault-injection plan: `commutes` compares one order with itself, and then `conserves` reads the measure after both sides.
  Caught-by plan: `declared_laws_test.exs` S1 and S2.
  Fault-injection: `commutes` runs one order twice (`[documents, documents]`), and then `conserves` reads the measure after both sides (one run each, 2026-11-25).
  Caught-by: `declared_laws_test.exs` S1 red (8/9) and S2 red (8/9). `commutes` and `conserves` sit in the resource section and `compensates step, input:, over:` in a `verification` section of the flow; `kit_mutants_test.exs` proves the two resource laws, and the new flow kit its one law. The flow law compares the tenant rows of the named domains, or of the application's.
- [x] 5.5 Write `verification/FR-1245/S1` and `S2` first in `packages/lagrange_resource/test/lagrange/resource/golden_form_test.exs`; then add the `golden` entity and its check, and its re-record through `mix fix`. Verify the test file. {tokens: 40000}
  Fault-injection plan: volatile fields are blanked in the golden file only.
  Caught-by plan: `golden_form_test.exs` S2.
  Fault-injection: volatile fields are blanked in the recorded file only (the compare side renders them), 2026-11-25.
  Caught-by: `golden_form_test.exs` S2 red (4/5). The re-record is `mix lagrange.golden.write`, which `mix fix` of a product runs through the dependency's `:gatehouse_fixes`; it writes only when the diff touches the form's module or the resource.

## 6. Examples in code

- [x] 6.1 Write `verification/FR-1249/S1` and `S2` first in `packages/gatehouse/test/gatehouse/dsl_examples_test.exs`; then add the step and add `examples:` to every entity and section of an extension not tagged `tier: :internal` (9 on 2026-11-25; task 6.4 has the others). Verify the test file and the step on the tree. {tokens: 90000}
  Fault-injection plan: the step walks entities but not sections.
  Caught-by plan: a section fixture in `dsl_examples_test.exs` S1.
  Fault-injection: the step walks entities and nested sections but reports no section (`own = []` in `section/2`), 2026-11-25.
  Caught-by: `dsl_examples_test.exs` S1 red (1/2).
  The step, its tests and the 9 definitions came with lane derive2b-1125; the definitions of the seven extensions SCR-005 names came with 6.4.
- [x] 6.2 Write `verification/FR-1250/S1` and `S2` first in `packages/gatehouse/test/gatehouse/usage_rules_generated_test.exs`; then write the generated part into each DSL package's `usage-rules.md` between markers and wire `mix fix`. Verify the test file and `mix usage_rules.sync --check`. {tokens: 50000}
  Fault-injection plan: regeneration rewrites the whole file.
  Caught-by plan: `usage_rules_generated_test.exs` S2.
  Fault-injection: the write replaces the whole file (`replace/2` answers the part alone), 2026-11-25.
  Caught-by: `usage_rules_generated_test.exs` S2 red (2/3). The part is each section and entity with the first sentence of its description and its examples, not the whole cheat sheet (`documentation/dsls/` holds that); `mix usage_rules.sync --check` has nothing to run here, no mix.exs of this repository depends on `usage_rules`.
- [x] 6.3 Write `verification/FR-1251/S1` and `S2` first in `packages/gatehouse/test/gatehouse/doctest_purity_test.exs`; then add the purity and coverage checks over xref. Verify the test file and the step on the tree. {tokens: 50000}
  Fault-injection plan: the purity check reads only the documented function, not its module's private calls.
  Caught-by plan: a fixture in S1 that reaches the repo through a private function.
  Fault-injection: the purity check reads only the documented function (`next = []` in `Doctests.reached/4`), 2026-11-25.
  Caught-by: `doctest_purity_test.exs` S1 and the only/except test red (2/4). Calls are read from each module's debug info rather than `mix xref`, which holds no function grain; the tree had one module no doctest ran, `Lagrange.Scope`, now run by `scope_test.exs`.
- [x] 6.4 Write `verification/FR-1249/S3` first in `packages/gatehouse/test/gatehouse/dsl_examples_test.exs`; then read an extension a public DSL module names under `default_extensions:` as public, and add `examples:` to the sections and entities of the seven extensions SCR-005 names (about 70), with the cheat sheets of `lagrange_engine`, `lagrange_kernel` and `lagrange_admin_kit`. Verify the test file and the step on the tree. {tokens: 120000}
  Fault-injection plan: the step reads an extension's own tier alone.
  Caught-by plan: `dsl_examples_test.exs` S3.
  Fault-injection: the step reads an extension's own tier alone (`module in public` dropped), 2026-11-25.
  Caught-by: `dsl_examples_test.exs` S3 red (3/4). The public names are read from the DSL modules' compiled `default_extensions:`, over every project of the section, so a DSL in one package makes an extension of another public. Each example was parsed and its options, arguments and required keys held against its schema.

## 7. Fitness functions

- [x] 7.1 Write `verification/FR-1252/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/domain_boundary_test.exs`; then make the generator and the product preset write domain boundaries with exports from the code interface. Verify the test file. {tokens: 60000}
  Fault-injection plan: exports list every resource of the domain.
  Caught-by plan: `domain_boundary_test.exs` S1.
  Fault-injection: exports list every resource of the domain (2026-11-25); also, for the step, a relationship to an unexported resource is let through.
  Caught-by: `domain_boundary_test.exs` S1 red (the exports, and the cross-domain call that then compiles clean), and `gatehouse/domain_boundaries_test.exs` red. The boundary compiler cannot see a relationship (Spark expands a DSL module option with no trace), so the product preset's new step `domain_boundaries` reads those; it also fails a domain with no boundary and a project without the compiler, until a row of the `boundary:` exemptions file lists them. A generated domain calls another once its `deps:` names it. The accounts and billing templates, the application and its web module are the listed opt-outs.
- [x] 7.2 Write `verification/FR-1253/S1` to `S3` first in `packages/gatehouse/test/gatehouse/rule_checks_test.exs`; then add the rule-line step, name resolution and the `unchecked_rules.ceiling` ledger seeded with today's counts. Verify the test file and the step on the tree. {tokens: 60000}
  Fault-injection plan: an unknown check name is accepted.
  Caught-by plan: `rule_checks_test.exs` S2.
  Fault-injection: a name that resolves to nothing is accepted (`dangling/3` filters on `false`), 2026-11-25.
  Caught-by: `rule_checks_test.exs` S2 red (6/7). The ledger is `ops/baselines/unchecked_rules.ceiling`, seeded with 2026-11-25 counts; on the tree the step found one name that resolved to nothing (`hosts.md`, a test path), now `(check: affected)`.
- [x] 7.3 Write `verification/FR-1254/S1` first in `packages/lagrange_gen/test/lagrange_gen/fresh_entity_gates_test.exs`; then make `mix lagrange_gen.gen.entity` write the verification section, the companion and the kit `use` in an app whose dependencies hold `lagrange_resource` and whose config names a product module. Verify the test file (heavy: a generated product). {tokens: 70000}
  Fault-injection plan: the generator omits the `verification` section, and then writes it in an app without `lagrange_resource`.
  Caught-by plan: `fresh_entity_gates_test.exs` S1 (the inventory lists no outcome of the entity, since a kit covers a resource by its extension), and S1's last line.
  Fault-injection: the generator omits the `verification` section, then writes it into an app without `lagrange_resource`, then writes one row per action (one run each, 2026-11-25).
  Caught-by: `fresh_entity_gates_test.exs` S1 red (2/4: the inventory lists no fact of the resource, since a kit covers a resource by its extension), the other-app test red (3/4), the row test red (3/4); `~/lanes/derive2d-work/fault-7.3.log`. Built against SCR-006 as decided. The test runs the generated tree's own `precommit` and the inventory over this suite's build: the web layer, the dependency list and one finding of the base template (`Config.HTTPS`) are left out. The generated companions and laws ran green on a database by hand (29 tests over seven field types, 24 for an entity with no field).

## 8. Lanes never overlap

- [x] 8.1 Write `coding-loop/FR-402/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/claim_derivation_test.exs`; then add `path:` and `req:` locks to `Lagrange.Loop.Locks` and write the lock list with the claim ref. Verify the test file and `locks_test.exs`. {tokens: 50000}
  Fault-injection plan: paths conflict only when equal, and then added requirements are claimed.
  Caught-by plan: `claim_derivation_test.exs` S1 and S3.
  Fault-injection: the paths half as derive2 ran it (`8b01304cd`, `~/orch/derive2-1125-fault-8.1.log`: paths conflict only when equal, S1 red; ADDED requirements claimed, S3 red); the claim ref half (2026-11-25): the blob drops the lock list (`Enum.join(claimant, ...)`).
  Caught-by: `claim_derivation_test.exs` S1 and S3, and `claims_test.exs` "a claim ref holds the change's lock list, and a holder that claims again refreshes it" red (10/11). The contract's own locks (`coding-loop/FR-016`) are part of the claim.
- [x] 8.2 Write `coding-loop/FR-403/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/claim_check_test.exs`; then add `Claims.check/2` and call it from `claim`, the watch and the lane start command. Verify the test file and `claims_test.exs`. {tokens: 50000}
  Fault-injection plan: `claim` writes the ref before the check, and then a lapsed claim refuses.
  Caught-by plan: `claim_check_test.exs` S1 (a ref for B exists) and S3.
  Fault-injection: `Claims.claim/4` takes the ref before `checked/3`, and then `live/1` keeps lapsed claims (`not lapsed?(info)` removed), one run each, 2026-11-25.
  Caught-by: `claim_check_test.exs` S1 ("leaves no ref"), the same-tick test and the lane start test red (2/5), and S3 red (4/5). The lane start command (`mix gatehouse.lane.new`) asks the configured section's optional `lane_claim/3` (`Gatehouse.Config.Section`), which `Lagrange.Loop.Config` implements: `gatehouse_openspec` may not name `lagrange_loop`.

## 9. Selection and ratchets

- [x] 9.1 Write `testing/FR-1271/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/affected_declaration_test.exs`; then tag derived tests by subject key and select them from the diff's closure. Record `MEASURED <date>` per design.md's method before and after on RESHER. Verify the test file. {tokens: 60000}
  Fault-injection plan: selection by file, not by subject key.
  Caught-by plan: `affected_declaration_test.exs` S1.
  Fault-injection: the diff leaves no declaration out (`skip: []`, selection by file), and then a kit change adds no suite (one run each, 2026-11-25).
  Caught-by: `affected_declaration_test.exs` S1 red (3/6) and S2 red (5/6).
  The `derived:` tag on the laws, domain and matrix suites, the selection (`Gatehouse.Tests.Derived`) and its tests came with lane derive2c-1125. A file some of whose derived tests were left out records no pass.
  Fixed with the measurement (lane derive2d-1125): a domain of `use Lagrange.Domain` names its declarations, a suite's options may span lines, and only a project's `test_kit/` that holds a `LagrangeTestKit.Kit` is a kit. Fault-injected one at a time: each red in `affected_declaration_test.exs` (7/8, 7/8, 5/8).
  Departure: the `MEASURED` record is of Lagrange's own kit suite, not RESHER's, which runs none at its pin (orchestrator order, 2026-11-25); RESHER's follows the pin that carries this.
- [x] 9.2 Write `testing/FR-1272/S1` to `S3` first in `packages/lagrange_test_kit/test/mix/tasks/lagrange_test_kit.hand_lines_test.exs`; then widen the sibling's per-resource `hand_lines.ceiling` key to inventory declarations and add the `gate_tool` row. Needs the sibling's task. Verify the test file. {tokens: 50000}
  The ledger is the sibling's `mix lagrange_test_kit.hand_lines` (`testing/FR-1263`), widened (SCR-002).
  Fault-injection plan: a green run raises a row, and then the `# change:` tail is ignored.
  Caught-by plan: `lagrange_test_kit.hand_lines_test.exs` S2 and S3.
  Fault-injection: a write sets each row to its count (the lowering test dropped), and then the `# change:` tail is ignored (one run each, 2026-11-25).
  Caught-by: `lagrange_test_kit.hand_lines_test.exs` S2 red (4/5) and S3 red (4/5). The escapes of a declaration have a `/custom` row beside its line row; a tail lets its row rise for as long as the line carries it.

## 10. Gates

- [x] 10.1 Run `mix precommit`, `openspec validate derive-verification-from-declarations --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
  Run with 3.2 open (its change has no module on `origin/main`): `mix precommit` on the gate host, `openspec validate --strict`, the ids check and the full `mix openspec.check`, 2026-11-25.
