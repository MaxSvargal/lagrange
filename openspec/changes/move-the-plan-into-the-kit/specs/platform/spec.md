## ADDED Requirements

### Requirement: `platform/FR-366` - the plan's vocabulary is stated once in the kit

`lagrange_gen` SHALL state the plan's vocabulary in one module: its keys
with a description of each, and the closed sets of scopes, field types,
relation kinds and operation kinds, as a JSON Schema a platform can hand an
agent. Every reader of these sets in the kit (the recipe check, the recipes,
the resource builder, the operation generator) SHALL take them from that
module and keep no list of its own. A recipe value outside the vocabulary
MAY be refused to the agent, with each unknown value named; no value
accepted before this requirement SHALL be refused.

#### Scenario: the schema and the check agree {#platform/FR-366/S1}
- **WHEN** the vocabulary's schema is read
- **THEN** it lists the scopes, field types, relation kinds and operation kinds as closed sets, and every key carries a description
- **AND** a plan using any listed value passes the check
- **AND** a plan using a value not listed is refused, naming the entity, the field and the value

#### Scenario: every field type is buildable {#platform/FR-366/S2}
- **WHEN** the vocabulary's field types are compared with the resource builder's type mapping and the sample values
- **THEN** each field type has a mapping and a sample value, and the mapping holds no type the vocabulary lacks

### Requirement: `platform/FR-367` - a plan is parsed once into structs and written back unchanged

`LagrangeGen.Plan.new/1` SHALL parse every entity, field, relation,
operation and page of a plan into a struct, filling each default once, and
`LagrangeGen.Plan.to_map/1` SHALL write the same JSON the plan was read
from. A key the kit does not know SHALL be kept and written back. A known
key holding a value of the wrong type MUST NOT stop parsing: it SHALL take
its default, and the repair SHALL be reported as a sentence naming the
entry and the key.

#### Scenario: a plan round-trips with its unknown keys {#platform/FR-367/S1}
- **GIVEN** a `plan.json` whose entities carry a key the kit does not know
- **WHEN** it is parsed with `new/1` and written with `to_map/1`
- **THEN** the JSON is byte-identical to the input, the unknown key included

#### Scenario: a wrongly typed key is repaired, not raised {#platform/FR-367/S2}
- **WHEN** a plan's entity has `fields` given as a string
- **THEN** parsing returns the entity with no fields and a repaired sentence naming the entity and `fields`, and the rest of the plan is parsed

### Requirement: `platform/FR-368` - the plan's rules are kit functions that repair and report

The recipe check and the repairs of a plan (`check/2`, `sufficient/1`,
`owned/1`, `readable/3`, `normalize/1`) SHALL be functions of
`LagrangeGen.Plan` over the parsed plan. Each repair SHALL return the
repaired plan and one sentence per repair, and a plan no rule changes SHALL
come back equal with no sentence. No rule SHALL raise on a malformed entry.

#### Scenario: a repair names what it changed {#platform/FR-368/S1}
- **WHEN** a plan whose operation names an input its entity lacks is repaired
- **THEN** the result holds the repaired plan and a sentence naming the operation and the input
- **AND** repairing the result again changes nothing and adds no sentence

#### Scenario: the check names every unknown value {#platform/FR-368/S2}
- **WHEN** a plan with two fields of unknown types and a malformed relation entry is checked
- **THEN** the check returns one problem per unknown value, each naming the entity, the field and the value, and does not raise

### Requirement: `platform/FR-369` - generated operations share one support module

The helpers every generated `<Web>.Operations` repeats SHALL live in one
generated module, `<Web>.Operations.Support`, written from the kit's base
when an application is created, and by `LagrangeGen.Base` for an
application that lacks it. A scaffold call SHALL render only the operation
list and the `run/3` clauses. An existing support module SHALL NOT be
overwritten.

#### Scenario: a new application carries the support module {#platform/FR-369/S1}
- **WHEN** an application with two operations is generated
- **THEN** `<Web>.Operations.Support` holds the helpers and `<Web>.Operations` defines none of them
- **AND** rendering the same plan twice gives byte-identical files

#### Scenario: an older application gains it without losing its own {#platform/FR-369/S2}
- **GIVEN** an application generated before the support module existed, and another whose support module a person edited
- **WHEN** a scaffold call runs on each
- **THEN** the first gains the support module and compiles, and the second's support module is unchanged

### Requirement: `platform/FR-370` - every scope is enforced by Ash policies from one scope pass

The kit SHALL give every generated resource one named action per plan
operation and SHALL enforce every scope, `visitor` included, with Ash
policies over the `<Web>.Who` actor, added by one scope pass that is the
only builder reading an entity's scope. A visitor resource SHALL keep its
code interface names. A write to a seeded sample SHALL copy the sample to
the visitor before the write, inside the write's transaction, and a refused
write SHALL copy nothing. One generated `<Web>.Operations` and one page data
source SHALL serve every scope, and a refused write SHALL show a person the
same sentence as before.

#### Scenario: a visitor resource is authorized by policies {#platform/FR-370/S1}
- **WHEN** a plan with a visitor-scoped entity is rendered
- **THEN** its resource declares `Ash.Policy.Authorizer`, one named action per operation, and the code interface names it had before

#### Scenario: another visitor's row is refused and a sample is adopted {#platform/FR-370/S2}
- **GIVEN** a compiled visitor-scoped sample with a seeded row and another visitor's row
- **WHEN** a visitor updates the other visitor's row, and then updates the seeded row
- **THEN** the first write is refused with "That record is not yours to change." and copies nothing
- **AND** the second write lands on a copy owned by the visitor, and the seeded row is unchanged

#### Scenario: one dispatcher for every scope {#platform/FR-370/S3}
- **WHEN** plans with a public, a visitor, an account and an organization entity are rendered
- **THEN** each `<Web>.Operations` calls the entity's named action with `actor: who` in every `run/3` clause and defines no `reach?`, `adopt` or `adopted`

### Requirement: `platform/FR-371` - the kit checks invariants on the core plan before it emits

After the scope pass and before any file is emitted, the kit SHALL check
the core plan's invariants: an owned entity has an authorizer and a read
policy, a write action has an actor change or an actor policy, a relation
that reads ends at an owned entity, and an operation's inputs are fields or
`belongs_to` names of its entity. A broken invariant MUST NOT stop the
build: the operation it names SHALL be skipped and reported with the plan
and the entity, and the rest SHALL be built. For every plan drawn from the
vocabulary, the kit's suite SHALL find no broken invariant, every emitted
Elixir file SHALL parse, and rendering twice SHALL give the same bytes.

#### Scenario: a broken invariant skips its operation and builds the rest {#platform/FR-371/S1}
- **GIVEN** a core plan whose one write action has neither an actor change nor an actor policy
- **WHEN** it is built
- **THEN** the build reports that operation as skipped with the entity and the broken invariant, and emits every other operation

#### Scenario: plans drawn from the vocabulary hold the invariants {#platform/FR-371/S2}
- **WHEN** plans are drawn from the vocabulary with every scope, field type, relation kind, operation kind, wider read and trait
- **THEN** each passes the invariants, each emitted `.ex` and `.exs` file parses, rendering twice gives byte-identical files, and `to_map(new(map))` round-trips

### Requirement: `platform/FR-372` - a trait states what it requires and conflicts with

Each trait the kit builds SHALL declare, as data in the vocabulary, what it
requires and what it conflicts with. A trait whose requirement is missing,
or that conflicts with a trait earlier in the table, SHALL be set aside
with a repaired sentence naming the trait and the reason, and the rest of
the plan SHALL be built. A trait's expansion SHALL add only entities,
fields, relations and actions, and SHALL NOT add a policy.

#### Scenario: a trait without its requirement is set aside {#platform/FR-372/S1}
- **WHEN** an entity carries `stages` with no choice field to move along
- **THEN** the entity is built without the trait, and the repaired sentences name `stages`, the entity and the missing field

#### Scenario: a conflicting trait is set aside {#platform/FR-372/S2}
- **GIVEN** a trait table row that conflicts with an earlier trait
- **WHEN** an entity carries both
- **THEN** the earlier trait is built, the later one is set aside, and the repaired sentences name both

#### Scenario: a trait's expansion adds no policy {#platform/FR-372/S3}
- **WHEN** each trait in the table is expanded on an entity of each scope
- **THEN** the expansion adds no policy, and the policies of the result are those the scope pass adds
