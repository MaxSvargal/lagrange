## Context

See proposal.md, Why. Decisions D1 to D8 are Axonn's `kit-core-layer`
decisions (approved 2026-10-12), with `AxonnKit` read as `LagrangeGen` and
the kit's paths under `packages/lagrange_gen`. The current shape:

```
  recipe / plan.json --> LagrangeGen.Plan.new/1 (plan struct, entries as string-keyed maps)
                              |  Traits.expand/1 (maps in, maps out)
                              v
                         LagrangeGen.Build (atom-keyed operation map, a third shape)
                              |
        +---------------------+------------------------+-------------------------+
        v                     v                        v                         v
  Resources (visitor)   Operations (visitor)     PageData.source/4         Base (priv/base)
  Resources.Scoped      Operations.Scoped        PageData.source/5
  (account, org)        (account, org)
```

- A visitor's ownership is enforced in the generated dispatcher (`reach?`,
  `adopt`, `adopted`) over `defaults [create: :*, update: :*]`. An
  account's or organization's is enforced by Ash policies on one named
  action per operation (`Resources.Scoped`, `Operations.Scoped`).
- The two generated `operations.ex` share their helpers and footer text
  (`LagrangeGen.Operations.body/0`); the footers differ by one
  `Ash.Error.Forbidden` clause.
- Closed sets: `Plan.@scopes`, `Recipes.@field_types` (ten), the
  `Resources` type map, and the operation kinds in
  `lagrange_gen.gen.operation`.

## Goals / Non-Goals

**Goals:** a new trait or shape in Axonn's `kit-builds-domains` is written
once in the kit and works in every scope. The plan's vocabulary has one
source the platform reads. Every existing kit test file passes without
being edited.

**Non-Goals:** see proposal.md. At the design level also: no migration in
a generated application, and no change to a refusal sentence a person sees.

## Decisions

### D1. The vocabulary is plain data in the kit

`LagrangeGen.Plan.Vocabulary` holds a JSON Schema as an Elixir map
literal: `type`, `enum`, `required`, and a `description` on every key
naming the Ash construct it compiles to (for example `scope` -> "who owns
a row: Ash policies and, for organization, attribute multitenancy"). It
holds the trait table (D4). Functions read from it: `schema/0`,
`scopes/0`, `field_types/0`, `relation_kinds/0`, `operation_kinds/0`,
`traits/0`.

| consumer | today | after |
| --- | --- | --- |
| `LagrangeGen.Plan.scopes/0` | `@scopes` | `Vocabulary.scopes/0` |
| `LagrangeGen.Recipes` | `@field_types` (ten) | `Vocabulary.field_types/0` |
| `LagrangeGen.Resources` type map | its own keys | unchanged map; the agreement test checks its keys equal the vocabulary's types |
| `lagrange_gen.gen.operation` kinds | `~w(create update delete)` | `Vocabulary.operation_kinds/0` |
| recipe check | Axonn's `AppPlan` lists | `LagrangeGen.Plan.check/2` walking the schema (D8) |
| Axonn `scaffold` `recipe` schema | Axonn's `AppPlan.schema/0` | delegates to `Vocabulary.schema/0` after a pin bump (Axonn half) |

The field types are the ten `Recipes` accepts today, so no plan accepted
today is refused. The schema carries no `additionalProperties: false` and
no new required key, as Axonn's 1.2 decided: unknown keys go to `extra`
(D2).

Alternatives. A Spark DSL: rejected, since no person writes plans. `jsv`
or `ex_json_schema`: neither is in `deps/`; the check needs `enum`,
`required` and `type`, and its messages name the entity and field. A walk
over the same map does both with no new dependency.

### D2. Parse once into structs at the boundary

`LagrangeGen.Plan.new/1` keeps its signature and parses each entry into
`Plan.Entity`, `Plan.Field`, `Plan.Relation`, `Plan.Operation` and
`Plan.Page`, filling every default once (table from
`LagrangeApp.Naming.table/1`, `fields: []`, `scope: "visitor"`).
`to_map/1` writes the same JSON as today, so `plan.json` keeps its bytes.
`merge/2`, `patch/2` and `"source": "agent"` keep their semantics. Unknown
keys an agent wrote are kept in each struct's `extra` map and written
back. A wrong type in a known key is repaired to the default with a
`repaired` sentence, never raised.

`Build`'s atom-keyed operation map is replaced by `Plan.Operation` plus
the entity it resolves to. `Traits.expand/1` takes and returns structs.

Alternative: keep maps and add accessors. Rejected: accessors hide the
fallbacks without removing them, and a typo in a key stays a silent `nil`.

### D3. One pipeline, scope applied last

```
  parse (D2) -> desugar traits (D4) -> scope -> check invariants (D5) -> emit
```

- **Every resource gets named actions.** One create, update or destroy
  per plan operation, for every scope, as `Resources.Scoped` does now. The
  visitor resource's code interface keeps its names (`create_<entity>`,
  `list_<table>_for_visitor`, ...) as defines over the named actions, so
  code the Coder wrote against them still compiles.
- **The visitor is an Ash actor.** The generated `<Web>.Who` carries
  `visitor_id` and `user`, and becomes the actor for every scope. A
  visitor resource gets `Ash.Policy.Authorizer` and policies:
  - read: `is_nil(visitor_id)` (seeded samples) or `visitor_id ==
    ^actor(:visitor_id)`, plus `user_id == ^actor(:user_id)` when it
    `follows` the account;
  - update and destroy: the same, with a sample copied to the visitor
    first by `AdoptSample`, a `before_action` change, which replaces the
    dispatcher's `adopt` and `adopted`; a refused write copies nothing;
  - create: `authorize_if always()`, with `visitor_id` set from the actor
    by a change.
- **One scope pass.** `LagrangeGen.Scope.apply/2` adds the actor change,
  the policies and multitenancy for an entity's scope and wider read. It
  is the only builder that reads `scope`. Traits run before it and never
  see scope. `Resources.Scoped` and `Operations.Scoped` fold into
  `Resources` and `Operations` through it.
- **One dispatcher.** The generated `<Web>.Operations` is one module for
  every application. Each `run/3` clause calls the named action with
  `actor: who` and maps `Ash.Error.Forbidden` to today's sentences: "That
  record is not yours to change." for update and delete, the explained
  reason or sign-in sentence otherwise. One `PageData.source` reads
  through the same actor.

Alternative: keep the visitor in the dispatcher and teach each trait both
paths. Rejected: that is the traits-times-scopes cost. Alternative: a
visitor multitenancy via `context`. Rejected: a visitor's samples are
shared rows, which tenancy would hide.

### D4. Traits declare requires and conflicts, as data

The vocabulary's trait table has one row per trait: the keys it reads,
what it `requires` (a field of a type, an item, a scope), what it
`conflicts` with, and the desugar function in `LagrangeGen.Traits`. It
starts with the kit's four traits (`stages`, `notes`, `assignee`,
`files`); Axonn's `kit-builds-domains` adds rows.

- A trait whose requirement is missing, or that conflicts with a trait
  earlier in the table, is set aside. It goes in the plan's `repaired`
  sentences with the reason, and the rest is built.
- A desugared trait adds only core constructs: entities, fields,
  relations, actions with `changes` and `validations`. Never policies:
  those are D3's scope pass. The desugar output type has no policy field.

### D5. Invariants on the core plan

After the scope pass, `LagrangeGen.Plan.Invariants.check/1` runs on the
structs, before any text is emitted, and returns the plan with the faults
it found:

- every entity whose scope is not `public` has an authorizer and a read
  policy;
- every write action has an actor change or an actor policy;
- every `from` value of a move is one of its field's `values` (vacuous
  until moves exist);
- every relation that `reads` ends at an entity with an owner;
- every operation's inputs are fields or `belongs_to` names of its entity.

A broken invariant is a kit fault, not a plan fault. The build logs it
with the plan and the entity, skips the operation it names and reports it
with the other skips (`Plan.skip/2`), so the rest builds. The kit's suites
fail on it: the property (D6) and the scenario tests assert the fault
list is empty. There is no mode switch and no `Application` env read.

### D6. Tests generated from the vocabulary

- **Property (`stream_data`, kit suite).** A generator draws plans from
  `Vocabulary.schema/0`: entities with every scope, field type and
  relation kind, operations of every kind, wider reads and traits. For
  every plan: parse -> pipeline -> no invariant fault, every emitted `.ex`
  and `.exs` parses with `Code.string_to_quoted/1`, rendering twice gives
  the same bytes, and `to_map(new(map))` round-trips.
- **Pairwise (kit suite, compile tier).** A checked-in table in
  `packages/lagrange_gen/test/support/pairwise.exs` covers every pair of
  scope (4) x render (`plain`, `live`) x wider read (none, public,
  relation) x `follows` (on, off) x traits. Each row is rendered and its
  modules compiled under a unique namespace, as `scoped_isolation_test.exs`
  compiles its sample. The table is fixed, so a failure names a row.
  Axonn probes the same rows in Docker.
- **Vocabulary agreement.** A kit test checks that every enum value is
  accepted by `check/2`, every value outside is refused by name, and every
  field type has a `Resources` mapping and a `Samples` value.

### D7. Stable generated code is written once

The helpers in the generated `operations.ex` (input reading, `flat`,
`ignored`, `given`, `outcome`, `messages`, `sentence`, `problem`,
`label`, `kept`) go to `<Web>.Operations.Support`, written from
`priv/base` when the application is created and by `LagrangeGen.Base` for
an application that lacks it. An existing support file is never
overwritten. A scaffold call then renders only the operation list and the
`run/3` clauses. Materialized and generated operations stay the same text
(Axonn `design/FR-330/S1`), since both render the same clauses.

### D8. Plan rules move into the kit

`check/2`, `sufficient/1`, `owned/1`, `readable/3` and `normalize/1`
become `LagrangeGen.Plan` functions over structs, ported from Axonn's
`Axonn.Build.AppPlan` with their validation and messages, returning
`{plan, repaired}`; `check/2` returns `:ok` or the problems, each naming
the entity, the field and the value. None raises on a malformed entry.
Axonn's `validate/2` and `apply_patch/2` keep their signatures and the
workspace I/O, and delegate after a pin bump (Axonn half).

## Forward review

### Related changes

- Axonn `kit-core-layer`: required; this change is its kit half, and
  Axonn's 2.1 and 3.1 delegate after a pin bump.
- Axonn `kit-builds-domains`: follows; adds trait rows and shapes on
  this layer.
- `generate-scoped-resources-with-tenant-isolation`: kept; the scope pass
  writes the same `Lagrange.Resource` block for an organization entity.

### Options

Two-way door: each phase reverts alone, and generated text follows on
the next scaffold call with no migration.
Rejected: a Spark DSL, a JSON Schema library, a visitor tenancy (D1, D3).

### Load and time budget

Build time per plan grows by one struct parse and one invariant walk,
linear in entries. The property adds seconds to the kit suite; the
pairwise rows compile in-process.

### Complexity

O(entries x traits) for desugaring, O(entries) for the scope pass and
the invariants.

### Resource bounds

None new at runtime in a generated application. The pairwise table is
fixed in size.

### Recursion and re-entry

Repairs are idempotent (`platform/FR-368/S1`); a second build of the same
plan gives the same bytes (`platform/FR-371/S2`).

### Failure and degraded mode

A malformed entry is repaired with a sentence, a set-aside trait and a
broken invariant are reported, and the rest is built.

### Security and tenancy

A visitor's ownership moves from dispatcher checks to Ash policies on
the same actor; the existing "another visitor's row" tests and
`platform/FR-370/S2` are the oracle. Organization multitenancy and the
`tenant_isolation` block are unchanged.

### Public interface

New public modules `LagrangeGen.Plan.Vocabulary`, `LagrangeGen.Scope`,
`LagrangeGen.Plan.Invariants` and the `Plan.*` structs; `Plan.new/1` and
`to_map/1` keep their signatures. Generated code keeps every visitor code
interface name and refusal sentence.

### Observability

Repaired and set-aside sentences and skipped operations reach the plan's
report, which Axonn hands the Coder.

### Second and third step

Axonn's `kit-builds-domains` adds traits as table rows; a third product
generating from a plan reads the same vocabulary.

### Grounding

`packages/lagrange_gen/lib/lagrange_gen/plan.ex:195-202`,
`packages/lagrange_gen/lib/lagrange_gen/recipes.ex:13`,
`packages/lagrange_gen/lib/lagrange_gen/operations.ex:264-268`,
`packages/lagrange_gen/lib/lagrange_gen/traits.ex:11-15`.

## Enforcement

| rule | mechanism |
| --- | --- |
| one vocabulary | `platform/FR-366/S1`, `S2`; task 7.2's `git grep` finds no closed list outside `Vocabulary` in `packages/lagrange_gen/lib` |
| structs round-trip | `platform/FR-367/S1`; the D6 property |
| no behavior change | every existing file under `packages/lagrange_gen/test/lagrange_gen` passes with no diff (task 7.1); goldens regenerated and their diff reviewed |
| scope applied once | `platform/FR-370/S3`; D5 invariants |
| traits never write policies | `platform/FR-372/S3`; the desugar output type has no policy field |
| invariants hold | `platform/FR-371/S1`, `S2` |

## Reuse record (Principle XI)

| candidate | where | outcome |
| --- | --- | --- |
| `LagrangeApp.Naming` | `lagrange_app` | pattern adopted: one shared derivation, for vocabulary as for names |
| `Plan.@scopes`, `Recipes.@field_types`, the `Resources` type map, `gen.operation` kinds | kit | merged into `Vocabulary` |
| Axonn `Axonn.Build.AppPlan` (`schema/0`, `validate/2`, repairs) | Axonn | ported into `LagrangeGen.Plan` with its messages |
| `Spark` (in deps) | dep | rejected (D1) |
| `jsv`, `ex_json_schema` | hex | not adopted (D1) |
| `stream_data` (through `lagrange_test_kit`; `naming_test.exs`) | dep | adopted (D6) |
| `Ash.Policy.Authorizer`, `relates_to_actor_via`, `actor_present` | Ash | adopted for every scope (D3) |
| `LagrangeGen.Resources.Scoped`, `LagrangeGen.Operations.Scoped` | kit | their per-action and policy builders become the only ones |
| `LagrangeGen.Base`, `priv/base` | kit | adopted for the support module (D7) |
| `Plan.skip/2`, `Plan.unusable_views/1` | kit | reused for set-aside and skip reporting (D4, D5) |
| `scoped_isolation_test.exs` compile-under-namespace | kit test | reused for the pairwise rows (D6) |
| Axonn's probe (`Axonn.Build.Proof.Checks.Probe`) | Axonn | not moved; probes the pairwise rows in Axonn |

## Risks / Trade-offs

- [Visitor policies refuse what the dispatcher allowed, or the reverse] ->
  `scoped_build_test.exs`, `operations_test.exs` and the generated
  operation tests' "another visitor's row" case are the oracle and are not
  edited.
- [Sample copy-on-write moves from the dispatcher into a change inside the
  write's transaction] -> it runs `before_action`, so a refused write
  copies nothing; `platform/FR-370/S2` grades it.
- [Applications built before this change call the old visitor code
  interface] -> D3 keeps every interface name; no attribute changes, so no
  migration.
- [Struct parsing refuses a hand-edited `plan.json`] -> unknown keys go to
  `extra`, a wrong type is repaired with a sentence (`platform/FR-367/S2`).
- [The pairwise tier is slow] -> rows compile in-process, not in Docker;
  the table stays small by construction (pairs, not the product).
- [A merge with `kit-builds-domains` work in flight] -> the phases land in
  order, each behind the kit suite.

## Migration Plan

The phases land in order, each behind the kit suite: vocabulary (D1);
structs (D2); plan rules (D8); support module (D7); one scope pass and one
dispatcher (D3); invariants, trait table, property and pairwise (D4 to
D6). Rollback is a revert of the phase. A generated application is
updated by its next scaffold call, with no database migration. Axonn bumps
its pin after D1 and D8 land and delegates (`kit-core-layer` 2.1, 3.1).

## Open Questions

- Whether the pairwise table should also vary organization roles with
  operation grants. It can be added as a column without changing the
  approach.
