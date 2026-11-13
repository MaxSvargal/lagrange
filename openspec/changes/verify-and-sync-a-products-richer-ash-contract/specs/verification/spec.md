## ADDED Requirements

Reason (`testing/FR-931`): a second product grades and renders its Ash
contracts with its own copy. These requirements let it drop that copy.

### Requirement: `verification/FR-1217` - the grader grades the keys a product's contracts state

The contract grader SHALL grade these keys and SHALL NOT report them as
ungraded:

- at the contract level, `non_goals` (a list of a string or of
  `{what, paths}`), `escape_hatches` (a list of `{what, why, at}`) and
  `coverage_keys` (a list of strings);
- at the resource level, `removed` (a list of criterion ids relative to
  the resource, each a claim that the fact is absent), `relationships`
  (`name`, `type`, `destination`, `source_attribute`,
  `destination_attribute`), `state_machine` (`attribute`,
  `initial_states`, `states`, and `transitions` of `action`, `from`, `to`)
  and `data_layer`;
- `primary_key?` and constraint `min` and `max` on an attribute,
  constraint `min` and `max` on an argument, `nils_distinct?` and `where`
  on an identity, and `primary?`, `manual?`, `upsert?` and
  `upsert_identity` on an action.

Unordered lists (`states`, `initial_states`, `from`, `to`) SHALL be
compared as sets, a number as its normalized decimal text, and a `where`
expression as its canonical quoted form. The prose keys `reason`, `why`,
`what` and `note` SHALL be accepted at every level and never graded.

#### Scenario: a contract in the wider vocabulary grades {#verification/FR-1217/S1}
- **GIVEN** a fixture domain whose resource has a relationship, a state machine with one transition and a manual action
- **WHEN** a contract that states each of them, with `non_goals`, `escape_hatches` naming the manual action and `note:` on an action, is graded
- **THEN** the grader exits 0 and `ungraded_keys` is empty

#### Scenario: a declared removal not yet done {#verification/FR-1217/S2}
- **WHEN** a resource's `removed:` lists `attribute:legacy_code` and the fixture still declares it
- **THEN** the grader exits 1 and names `resource:<M>/attribute:legacy_code` as still declared

#### Scenario: a declared transition the DSL lacks {#verification/FR-1217/S3}
- **WHEN** a contract declares the transition `{action: approve, from: draft, to: approved}` and the fixture's state machine has no transition for `approve`
- **THEN** the grader exits 1 and names `resource:<M>/transition:approve:draft`

### Requirement: `verification/FR-1218` - the facts cover relationships, state machines, policies and embedded resources

`Gatehouse.OpenSpec.AshVerify.Facts` SHALL hold, for each resource:
each relationship as `relationship:<name>`; with a state machine, a
`state_machine` fact (`attribute`, `initial_states`, `states`) and each
transition as `transition:<action>:<from states joined by +>` with its
`to` states; each policy as `policy:<n>`, numbered from 1 in declared
order, with its description; and, with `false` or `nil` where the DSL
sets none, `data_layer` on the resource, `primary_key` and constraint
`min` and `max` on an attribute, `nils_distinct` and `where` on an
identity, and `primary`, `manual`, `upsert` and `upsert_identity` on an
action. A resource reached through the type of an attribute or an action
argument, an array unwrapped to its item, that is an embedded resource
SHALL be read the same way, once, as a resource of the domain that
reaches it. The `/policies` count fact SHALL stay, and creep SHALL NOT
report a `policy:<n>` fact, since a contract grades policies by
`minimum`.

#### Scenario: a state machine's transitions are facts {#verification/FR-1218/S1}
- **GIVEN** a fixture resource with the states `draft` and `approved` and the transition `approve` from `draft` to `approved`
- **WHEN** the facts are read
- **THEN** they hold `resource:<M>/state_machine` with both states and `resource:<M>/transition:approve:draft` with `to` `[approved]`

#### Scenario: an embedded resource is read through an array attribute {#verification/FR-1218/S2}
- **GIVEN** a fixture resource with an attribute of type `{:array, <E>}`, where `<E>` is an embedded resource in no domain
- **WHEN** the facts are read
- **THEN** they hold the attributes of `<E>` under `resource:<E>/`, and only once when two attributes reach it

#### Scenario: each policy is a fact {#verification/FR-1218/S3}
- **GIVEN** a fixture resource with two policies
- **WHEN** the facts are read
- **THEN** they hold `policy:1` and `policy:2` with their descriptions and the `/policies` count 2

### Requirement: `verification/FR-1219` - a product names the facts its extensions add

The grader SHALL read `openspec: [ash_verify: [implicit:]]`, a list of
modules of the behaviour `Gatehouse.OpenSpec.AshVerify.Implicit`, each
answering for a resource and its facts the criterion ids its extensions
add. An id that names a resource alone SHALL cover every fact of that
resource. Creep SHALL leave out every id a listed module answers, on the
side of the DSL and of the baseline, and the grader SHALL still grade an
implicit id the contract declares. The package SHALL ship
`Gatehouse.OpenSpec.AshVerify.Implicit.Ash`, answering the primary key
attributes, the `inserted_at` and `updated_at` timestamps, the state
machine attribute and the source attribute of each `belongs_to`. With
no setting the list SHALL be empty.

#### Scenario: an extension's attribute is not creep {#verification/FR-1219/S1}
- **GIVEN** a fixture extension that adds `tenant_id` to every resource, and a contract that does not name it
- **WHEN** the grader runs with no `implicit:` setting, then with a fixture module answering `attribute:tenant_id`
- **THEN** it exits 2 naming `tenant_id` the first time and 0 the second

#### Scenario: a declared implicit fact is still graded {#verification/FR-1219/S2}
- **WHEN** the contract declares `tenant_id` with a type the DSL does not give it, and the fixture module answers it as implicit
- **THEN** the grader exits 1 and names `resource:<M>/attribute:tenant_id`

#### Scenario: a whole implied resource is not creep {#verification/FR-1219/S3}
- **WHEN** a fixture module answers `resource:<M>.Version` for `<M>`, and `<M>.Version` is in the DSL and in no baseline or contract
- **THEN** no fact of `<M>.Version` is in `scope_creep`

### Requirement: `verification/FR-1220` - creep covers changes, removals, non-goals and escape hatches

Besides an added fact, scope creep SHALL report, each item with a `kind`:

- `modified`: a fact whose properties differ from the baseline's, on the
  keys both sides hold, that the contract does not declare;
- `removed`: a baseline fact absent from the DSL that no `removed:`, no
  entry's `operation: removed` and no resource's `operation: removed`
  declares;
- `non_goal`: a path changed since the base ref (`--base`, by default the
  merge base with `main`) that matches a `non_goals[].paths` glob, where
  `*` matches within one path segment and `**` any number of directories;
- `escape_hatch`: a manual action, a `modify_query`, an anonymous
  function in a change, validation, preparation or calculation, or a
  generic action run by an anonymous function, on a resource the change
  touches, at an id no `escape_hatches[].at` names. A resource is touched
  when the contract names it or a fact of it is in the delta.

The rule for another change's claims SHALL hold for `modified` and
`removed` as for an added fact. A `non_goals` entry with no `paths`, an
`escape_hatches` entry with no `at`, and an `at` that names no escape
hatch SHALL be listed under `notes` and SHALL NOT change the exit code.

#### Scenario: an undeclared change of a fact {#verification/FR-1220/S1}
- **WHEN** the baseline holds an attribute with `allow_nil` true, the DSL has it false and the contract does not name it
- **THEN** the grader exits 2 with an item of kind `modified` that shows both values

#### Scenario: an undeclared removal {#verification/FR-1220/S2}
- **WHEN** the baseline holds an action the DSL no longer has and the contract declares no removal
- **THEN** the grader exits 2 with an item of kind `removed`

#### Scenario: a changed path under a non-goal {#verification/FR-1220/S3}
- **WHEN** `non_goals` holds `paths: ["lib/**/billing/*.ex"]` and `lib/shop/billing/invoice.ex` changed since the base ref
- **THEN** the grader exits 2 with an item of kind `non_goal` naming the path and the pattern

#### Scenario: an escape hatch must be declared {#verification/FR-1220/S4}
- **GIVEN** a fixture resource the contract names, with a manual action `import`
- **WHEN** the contract has no `escape_hatches`, then has one with `at: resource:<M>/action:import`
- **THEN** the grader exits 2 with an item of kind `escape_hatch` the first time and 0 the second

### Requirement: `verification/FR-1221` - coverage keys are graded against the product's registry

The grader SHALL read `openspec: [ash_verify: [coverage_registry:]]`, a
module of the behaviour `Gatehouse.OpenSpec.AshVerify.CoverageRegistry`
answering, for the project root, `{:ok, keys}` or
`{:unavailable, reason}`. Each `coverage_keys` entry not in `keys` SHALL
be exit 3 and listed under `unknown_coverage_keys`. An `{:unavailable,
reason}` answer SHALL be listed under `notes` and SHALL grade no coverage
key. A contract stating `coverage_keys` with no `coverage_registry:` set
SHALL be exit 3 and list `coverage_keys` under `ungraded_keys`. The
package SHALL name no registry file.

#### Scenario: a key the registry lacks {#verification/FR-1221/S1}
- **WHEN** a contract lists `coverage_keys: ["sales.discount"]` and the fixture registry answers `{:ok, ["sales.price"]}`
- **THEN** the grader exits 3 and lists `sales.discount` under `unknown_coverage_keys`

#### Scenario: every key is known {#verification/FR-1221/S2}
- **WHEN** the fixture registry answers every key the contract lists, and nothing else fails
- **THEN** the grader exits 0

#### Scenario: no registry is set {#verification/FR-1221/S3}
- **WHEN** a contract lists `coverage_keys` and no `coverage_registry:` is set
- **THEN** the grader exits 3 and lists `coverage_keys` under `ungraded_keys`

### Requirement: `verification/FR-1222` - a derived region carries its checksum and a fact table

Each `ash-derived` region SHALL open with a line holding `sha256:` and
the lowercase hex SHA-256 of the region's text after that line. For each
resource it SHALL hold a table of every fact `verification/FR-1218`
reads for it, one row per criterion id in backticks with its properties
as JSON with sorted keys, `|` escaped, rows sorted by id, and a table of
the escape hatches `verification/FR-1220` finds, one row per id with its
kinds. `--check` SHALL report a region whose checksum does not match its
text as `edited`, apart from `stale`, and SHALL fail on either.
`Gatehouse.OpenSpec.AshSync.parse/1` SHALL return the facts a region's
tables hold, so that parsing a rendered region gives back the facts it
was rendered from.

#### Scenario: a region parses back to its facts {#verification/FR-1222/S1}
- **GIVEN** a fixture domain with a relationship, a state machine and two policies
- **WHEN** its region is rendered and then parsed
- **THEN** the parsed facts equal `Facts.state/1` of the domain

#### Scenario: a hand edit is named as one {#verification/FR-1222/S2}
- **WHEN** a row inside a region is changed by hand and the checksum line is not
- **THEN** `--check` fails and reports the file as `edited`, not `stale`

#### Scenario: escape hatches are listed per resource {#verification/FR-1222/S3}
- **GIVEN** a fixture resource with a manual action `import`
- **WHEN** its region is rendered
- **THEN** the escape-hatch table holds the row `resource:<M>/action:import` with the kind `manual`
