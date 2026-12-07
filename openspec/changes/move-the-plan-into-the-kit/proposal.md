## Why

This is the kit side of Axonn's `kit-core-layer`, approved in Axonn on
2026-10-12. Its group 1 landed in Axonn; groups 2 to 6 and the kit halves
of 7.1 and 7.2 are kit work, and eight Axonn loop runs wait on them
because no Lagrange change holds that work.

The kit splits on scope at the top of three builder pairs
(`LagrangeGen.Resources` and `Resources.Scoped`, `LagrangeGen.Operations`
and `Operations.Scoped`, `LagrangeGen.PageData.source/4` and `source/5`),
and enforces ownership two ways: a visitor's rows in the generated
dispatcher (`reach?`, `adopt`, `adopted`;
`packages/lagrange_gen/lib/lagrange_gen/operations.ex:41` and
`packages/lagrange_gen/lib/lagrange_gen/operations.ex:264-268`), a
signed-in person's rows in Ash policies. Each new trait then costs
traits times scopes, and neither half is tested against the other.

The plan's vocabulary is stated in several places that disagree.
`LagrangeGen.Plan` holds the scopes
(`packages/lagrange_gen/lib/lagrange_gen/plan.ex:195`),
`LagrangeGen.Recipes` ten field types
(`packages/lagrange_gen/lib/lagrange_gen/recipes.ex:13`), Axonn's
recipe check eight and its design reader five. Entries are string-keyed
maps read with fallbacks in every builder. The recipe check
and the repairs (`check`, `sufficient`, `owned`, `readable`,
`normalize`) live in Axonn although they are rules about the kit's plan.

## What Changes

- **One vocabulary.** `LagrangeGen.Plan.Vocabulary` holds the plan's JSON
  Schema as plain data: keys, types, a description on every key, and the
  closed sets (scopes, field types, relation kinds, operation kinds), with
  `schema/0`, `scopes/0`, `field_types/0`, `relation_kinds/0`,
  `operation_kinds/0`. It holds the trait table with each trait's
  `requires` and `conflicts`. `LagrangeGen.Recipes`, `LagrangeGen.Resources`
  and `LagrangeGen.Plan` read it; no other list is kept.
- **The plan is parsed once.** `LagrangeGen.Plan.new/1` parses entries into
  `Plan.Entity`, `Plan.Field`, `Plan.Relation`, `Plan.Operation` and
  `Plan.Page` structs, every default filled once and unknown keys kept in
  `extra`. `to_map/1` writes the same JSON, so `plan.json` keeps its bytes.
- **Plan rules in the kit.** `LagrangeGen.Plan.check/2`, `sufficient/1`,
  `owned/1`, `readable/3` and `normalize/1` work on the structs and return
  `{plan, repaired}`. Axonn's `Axonn.Build.AppPlan` keeps its signatures
  and the workspace I/O, and delegates after a pin bump.
- **Stable generated code written once.** The helpers every generated
  `operations.ex` repeats move to `<Web>.Operations.Support`, written from
  `priv/base` when an application is created and by `LagrangeGen.Base` for
  an application that lacks it.
- **One scope pass.** Every scope gets named actions and Ash policies from
  one builder, `LagrangeGen.Scope`. The visitor becomes an Ash actor;
  `AdoptSample`, a resource change, replaces the dispatcher's `adopt`. One
  `<Web>.Operations` and one `PageData` source serve every scope. The
  visitor resource's code interface keeps its names, and a person sees the
  same refusal sentences.
- **Invariants.** `LagrangeGen.Plan.Invariants.check/1` runs on the core
  plan after the scope pass, before any text is emitted. A broken
  invariant fails the kit's suites; in a build it is logged and the
  operation it names is skipped and reported, and the rest is built.
- **Traits declare requires and conflicts.** A trait whose requirement is
  missing, or that conflicts with another, is set aside with a `repaired`
  sentence naming it and the reason, for the kit's traits `stages`,
  `notes`, `assignee` and `files`.
- **Generated suites.** A `stream_data` property draws plans from the
  vocabulary and checks the invariants, that every emitted file parses and
  that rendering is deterministic. A checked-in pairwise table of scope,
  render, wider read, `follows` and traits is rendered and compiled in the
  kit's suite.
- New requirements `platform/FR-366` to `platform/FR-372`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-366` (one vocabulary), `platform/FR-367`
  (plan structs), `platform/FR-368` (plan rules), `platform/FR-369` (the
  support module), `platform/FR-370` (one scope pass), `platform/FR-371`
  (invariants and the property), `platform/FR-372` (trait requires and
  conflicts).

## Impact

- `packages/lagrange_gen`: new `LagrangeGen.Plan.Vocabulary`, the `Plan.*`
  structs, `LagrangeGen.Plan.Invariants`, `LagrangeGen.Scope`; `Plan`,
  `Recipes`, `Resources`, `Resources.Scoped`, `Operations`,
  `Operations.Scoped`, `PageData`, `Traits`, `Build` and `Base` read
  structs; the scope builder pairs merge; `priv/base` gains the support
  module; the goldens are regenerated; new property, pairwise and scenario
  tests.
- Generated applications: a visitor's writes are authorized by Ash
  policies instead of the dispatcher. An existing application regenerates
  through its next scaffold call, with no database migration.
- No dependency is added to a generated application. `stream_data`
  reaches the kit's tests through `lagrange_test_kit`.

## Consumers

- `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.plan.ex`: every
  application generated from a plan (`gen.plan`, `gen.entity`,
  `gen.operation`, `gen.organizations`).
  Cost: the regenerated `operations.ex` and resources on the next scaffold
  call. Escape hatch: pin the previous `lagrange_gen`; the generated
  application keeps compiling, since attributes and interface names stay.
- `../axonn-elixir/apps/axonn/lib/axonn/build/app_plan.ex`: Axonn's recipe
  check and repairs delegate to the kit after a pin bump, and
  `../axonn-elixir/apps/axonn/lib/axonn/design/materializer/app_plan.ex`
  reads types from the vocabulary.
  Cost: one pin bump and the delegation in `kit-core-layer`.
  Escape hatch: keep Axonn's own copy until the pin bump lands.
- Reelsberry, RESHER: none; neither generates from a plan.

## Non-Goals

- No new traits, moves, totals or other `kit-builds-domains` shapes. This
  change prepares the layer they land on; the trait table gains only the
  requires and conflicts columns for the four traits the kit has.
- No change to what a generated application does for a person. Every
  existing kit test file passes unchanged; a test that has to change is a
  sign of a behavior change, which is out of scope. Goldens are pinned
  output and are regenerated and reviewed.
- No new Ash extensions (`ash_paper_trail`, `ash_money`, `ash_archival`).
- No routing of probe faults to the kit or the Planner, and no Docker
  probe in this repository: the probe is Axonn's, and it probes the
  pairwise rows there.
- No new design annotations.
- No Spark DSL for the plan. No person writes plans; the vocabulary is
  plain data.
- No move from string templates to quoted code. Generated code stays the
  Coder's to read and edit.
- No change to the generated database schema and no refusal message a
  person sees.
- The Axonn halves (`Axonn.Build.AppPlan.schema/0` delegating, the
  materializer reading the kit's types) stay in `kit-core-layer`.

## Assumptions

- The vocabulary's field types are the ten `LagrangeGen.Recipes` accepts
  today (`string text integer decimal boolean date datetime choice file
  member`), the widest set, so no plan accepted today is refused.
- The pairwise rows are rendered and compiled in the kit's suite; the
  Docker probe of each row is Axonn's (`kit-core-layer` 6.3, Axonn half).
