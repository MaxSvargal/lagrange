## 2. The vocabulary and the plan structs (D1, D2; Axonn `kit-core-layer` 2.1, 2.2)

- [ ] 2.1 Write `platform/FR-366/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/plan/vocabulary_test.exs`; red while no `LagrangeGen.Plan.Vocabulary` exists. Then add the module by design D1: the schema as a map literal with a description on every key, `schema/0`, `scopes/0`, `field_types/0` (the ten `LagrangeGen.Recipes` accepts), `relation_kinds/0`, `operation_kinds/0`, and `traits/0` with `requires` and `conflicts` columns (rows filled in 6.2). Make `LagrangeGen.Plan.scopes/0`, `LagrangeGen.Recipes`, the `LagrangeGen.Resources` type map check and `lagrange_gen.gen.operation`'s kinds read it, and delete their own lists. Oracle: a type dropped from the vocabulary but kept in the `Resources` map fails S2; a recipe naming a type outside the vocabulary is refused by name in S1. {tokens: 50000} {tier: standard}
  Verify: `mix test test/lagrange_gen/plan/vocabulary_test.exs test/lagrange_gen/recipes_test.exs test/lagrange_gen/plan_test.exs` passes in `packages/lagrange_gen`; it holds `platform/FR-366/S1` and `S2`.
  Fault-injection plan: packages/lagrange_gen/lib/lagrange_gen/plan/vocabulary.ex -- `datetime` left out of `field_types/0`: S2 fails on the `Resources` mapping
  Caught-by plan: `vocabulary_test.exs` `platform/FR-366/S2`
- [ ] 2.2 Write `platform/FR-367/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/plan/structs_test.exs`; red while entries are maps. Then parse entries into `Plan.Entity`, `Plan.Field`, `Plan.Relation`, `Plan.Operation` and `Plan.Page` in `LagrangeGen.Plan.new/1` by design D2, unknown keys in `extra`, a wrongly typed known key repaired to its default with a sentence; `to_map/1`, `merge/2` and `patch/2` keep their output. Move `LagrangeGen.Build`, `Traits`, `Resources`, `Operations`, `PageData`, `Forms`, `Seeds` and the other builders to struct fields, reaching every caller. Oracle: `to_map(new(map))` equals the input bytes for every golden's plan and every recipe in `priv/recipes`; an `extra` that is dropped fails S1. {after: 2.1} {tokens: 120000} {tier: standard}
  Verify: `mix test test/lagrange_gen/plan/structs_test.exs` and `mix test` over `test/lagrange_gen` pass in `packages/lagrange_gen`, with no diff to an existing test file; it holds `platform/FR-367/S1` and `S2`.
  Fault-injection plan: packages/lagrange_gen/lib/lagrange_gen/plan.ex -- `to_map/1` drops `extra`: S1 fails on the unknown key
  Caught-by plan: `structs_test.exs` `platform/FR-367/S1`

## 3. Plan rules in the kit (D8; Axonn 3.1)

- [ ] 3.1 Write `platform/FR-368/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/plan/rules_test.exs`; red while the functions are missing. Then port `check/2`, `sufficient/1`, `owned/1`, `readable/3` and `normalize/1` from Axonn's `apps/axonn/lib/axonn/build/app_plan.ex` (read at the Axonn checkout) into `LagrangeGen.Plan` by design D8, with their validation and messages, over structs, returning `{plan, repaired}`; `check/2` walks `Vocabulary.schema/0`. Oracle: each repair is idempotent (S1's second pass adds no sentence); a check that stops at the first problem fails S2. {after: 2.2} {tokens: 70000} {tier: standard}
  Verify: `mix test test/lagrange_gen/plan/rules_test.exs test/lagrange_gen/plan_test.exs` passes in `packages/lagrange_gen`; it holds `platform/FR-368/S1` and `S2`.
  Fault-injection plan: packages/lagrange_gen/lib/lagrange_gen/plan.ex -- `check/2` returns only the first problem: S2 fails on the second unknown type
  Caught-by plan: `rules_test.exs` `platform/FR-368/S2`

## 4. Stable generated code written once (D7; Axonn 4.1)

- [ ] 4.1 Write `platform/FR-369/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/operations_support_test.exs`; red while the helpers are in every `operations.ex`. Then move the helpers of `LagrangeGen.Operations.body/0` and the footers to `<Web>.Operations.Support` in `priv/base`, and make `LagrangeGen.Base` write it for an application that lacks it and never overwrite one, by design D7. Regenerate the goldens with the suite's golden task and review that the diff only moves helpers. Oracle: `operations_test.exs` and `scoped_build_test.exs` pass unchanged; a `Base` that rewrites an edited support module fails S2. {after: 2.2} {tokens: 60000} {tier: standard}
  Verify: `mix test test/lagrange_gen/operations_support_test.exs test/lagrange_gen/operations_test.exs test/lagrange_gen/scoped_build_test.exs test/lagrange_gen/templates_test.exs` passes in `packages/lagrange_gen`; it holds `platform/FR-369/S1` and `S2`.
  Fault-injection plan: packages/lagrange_gen/lib/lagrange_gen/base.ex -- the support module written unconditionally: S2 fails on the edited file
  Caught-by plan: `operations_support_test.exs` `platform/FR-369/S2`

## 5. The visitor as an Ash actor (D3; Axonn 5.1)

- [ ] 5.1 Write `platform/FR-370/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/scope_test.exs`, S2 compiling a visitor-scoped sample under a unique namespace as `scoped_isolation_test.exs` does; red while the visitor resource has no authorizer. Then add `LagrangeGen.Scope.apply/2` by design D3: named actions and policies for every scope, the actor change, `AdoptSample` as a `before_action` change, the visitor code interface kept as defines over the named actions; fold `Resources.Scoped` into `Resources` through it. Oracle: `scoped_build_test.exs`, `scoped_isolation_test.exs` and the generated "another visitor's row" operation tests pass unchanged; an `AdoptSample` run `after_action` fails S2 (a refused write copies). {after: 4.1} {tokens: 100000}
  Verify: `mix test test/lagrange_gen/scope_test.exs test/lagrange_gen/scoped_build_test.exs test/lagrange_gen/scoped_isolation_test.exs` passes in `packages/lagrange_gen`; it holds `platform/FR-370/S1` and `S2`.
  Fault-injection plan: packages/lagrange_gen/lib/lagrange_gen/scope.ex -- the update policy accepts any visitor: S2 fails, the other visitor's write lands
  Caught-by plan: `scope_test.exs` `platform/FR-370/S2`
- [ ] 5.2 Write `platform/FR-370/S3` first in `scope_test.exs`; red while two dispatchers exist. Then make the generated `<Web>.Operations` one module whose `run/3` clauses call named actions with `actor: who` and map `Ash.Error.Forbidden` to today's sentences, fold `Operations.Scoped` into `Operations` and `PageData.source/4` and `source/5` into one source reading through the actor, by design D3; regenerate and review the goldens. Oracle: `operations_test.exs`, `page_render_test.exs` and `members_pages_test.exs` pass unchanged, and the refusal sentences in the goldens do not change. {after: 5.1} {tokens: 90000}
  Verify: `mix test test/lagrange_gen/scope_test.exs test/lagrange_gen/operations_test.exs test/lagrange_gen/page_render_test.exs test/lagrange_gen/members_pages_test.exs` passes in `packages/lagrange_gen`; it holds `platform/FR-370/S3`.
  Fault-injection plan: packages/lagrange_gen/lib/lagrange_gen/operations.ex -- the visitor clause still emits `reach?`: S3 fails
  Caught-by plan: `scope_test.exs` `platform/FR-370/S3`

## 6. Invariants, traits and generated suites (D4, D5, D6; Axonn 6.1 to 6.3)

- [ ] 6.1 Write `platform/FR-371/S1` first in `packages/lagrange_gen/test/lagrange_gen/plan/invariants_test.exs`; red while nothing checks. Then add `LagrangeGen.Plan.Invariants.check/1` after the scope pass by design D5, the build logging a fault and skipping its operation through `Plan.skip/2`. Oracle: a core plan with an actor-less write reports exactly that operation skipped and emits the others; an invariant that raises fails S1. {after: 5.2} {tokens: 50000}
  Verify: `mix test test/lagrange_gen/plan/invariants_test.exs` passes in `packages/lagrange_gen`; it holds `platform/FR-371/S1`.
  Fault-injection plan: packages/lagrange_gen/lib/lagrange_gen/plan/invariants.ex -- the write-action invariant left out: S1 fails, nothing is skipped
  Caught-by plan: `invariants_test.exs` `platform/FR-371/S1`
- [ ] 6.2 Write `platform/FR-372/S1` to `S3` first in `packages/lagrange_gen/test/lagrange_gen/traits_requires_test.exs`; red while traits are dropped silently. Then fill the trait table's `requires` and `conflicts` for `stages`, `notes`, `assignee` and `files` and set a trait aside with a repaired sentence in `LagrangeGen.Traits` by design D4; the expansion's output type carries no policy. Oracle: `traits_test.exs` passes unchanged; a plan whose `stages` has no choice field builds without the trait and names it. {after: 6.1} {tokens: 50000}
  Verify: `mix test test/lagrange_gen/traits_requires_test.exs test/lagrange_gen/traits_test.exs` passes in `packages/lagrange_gen`; it holds `platform/FR-372/S1`, `S2` and `S3`.
  Fault-injection plan: packages/lagrange_gen/lib/lagrange_gen/traits.ex -- a set-aside trait adds no sentence: S1 fails
  Caught-by plan: `traits_requires_test.exs` `platform/FR-372/S1`
- [ ] 6.3 Write `platform/FR-371/S2` as a `stream_data` property in `packages/lagrange_gen/test/lagrange_gen/plan/property_test.exs` drawing plans from `Vocabulary.schema/0`, and the checked-in pairwise table in `packages/lagrange_gen/test/support/pairwise.exs` with a test rendering and compiling each row under a unique namespace, by design D6. Fix every fault they find in the kit, not in the test. Oracle: a generator that never draws an organization entity or a trait fails a coverage assertion in the property; a row that does not compile names the row. {after: 6.2} {tokens: 80000} {tier: standard}
  Verify: `mix test test/lagrange_gen/plan/property_test.exs test/lagrange_gen/pairwise_test.exs` passes in `packages/lagrange_gen`; it holds `platform/FR-371/S2`.
  Fault-injection plan: packages/lagrange_gen/lib/lagrange_gen/resources.ex -- render a map's keys in hash order: S2 fails on rendering twice
  Caught-by plan: `property_test.exs` `platform/FR-371/S2`

## 7. Closing checks (kit halves of Axonn 7.1, 7.2)

- [ ] 7.1 No existing kit test changed. {no-behavior: closing check} {after: 6.3} {tokens: 8000}
  Verify: `git diff --stat --diff-filter=MD server/main -- packages/lagrange_gen/test/lagrange_gen packages/lagrange_gen/test/promoted` is empty; the golden diff under `packages/lagrange_gen/test/golden` holds only the moved helpers and the visitor's policies.
- [ ] 7.2 No field type, scope, relation kind or operation kind list outside the vocabulary. {no-behavior: closing check} {after: 6.3} {tokens: 8000} {tier: standard}
  Verify: `git grep -nE '~w\((public visitor|string text|create update|belongs_to has_many)' -- packages/lagrange_gen/lib` finds none outside `lib/lagrange_gen/plan/vocabulary.ex`; `mise exec -- mix openspec.check` and `openspec validate move-the-plan-into-the-kit --strict` exit 0.
