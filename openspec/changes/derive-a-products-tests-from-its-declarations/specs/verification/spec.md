## ADDED Requirements

### Requirement: `verification/FR-1233` - a product's derived examples use its own tenants and actors

The derived examples of `verification/FR-013`, `FR-014`, `FR-016`, `FR-018` and `FR-059` SHALL run in a product that depends on `lagrange_resource` and not on `lagrange_engine`. A product module the product names once SHALL supply three things: a fresh tenant, an actor of a named kind in a tenant, and a tenant put into a named state. With no product module, the platform's accounts SHALL be used as today. A base example SHALL use the actor kind the product module names as its member. An actor kind or tenant state that a callback cannot build SHALL fail the suite, naming the kind and the callback.

#### Scenario: a product's own member runs the base {#verification/FR-1233/S1}
- **GIVEN** a fixture product whose tenants and users are its own resources, a product module naming `:clerk` as its member, and a resource with one create action
- **WHEN** a domain suite runs over that resource
- **THEN** the base example passes as a `:clerk` of a fresh product tenant, and the derived `another_tenant` example is refused

#### Scenario: no product module keeps the platform's accounts {#verification/FR-1233/S2}
- **GIVEN** a platform package with no product module
- **WHEN** its domain suite runs
- **THEN** every base example's actor is the platform's member, as before this change

#### Scenario: an actor kind that cannot be built fails by name {#verification/FR-1233/S3}
- **GIVEN** a product module whose actor callback raises for `:auditor`
- **WHEN** a suite that names `:auditor` runs
- **THEN** it fails naming `:auditor` and the actor callback

### Requirement: `verification/FR-1234` - every action is checked against every actor kind and tenant state, and the decisions are pinned

For each action in a domain suite, the kit SHALL derive one cell for each actor kind and tenant state the product module names. Each cell SHALL be decided by `Ash.can?`, and a real call with the base example's input SHALL agree with it: allowed means the call does not return a forbidden error, and refused means it returns a forbidden error with no row written. A cell whose `Ash.can?` and real call disagree SHALL fail, naming the cell and both answers. Each run SHALL compare every decision with a committed matrix file, one row per action, actor kind and tenant state, and SHALL fail on a cell that is missing from the file or differs from it. Writing the file SHALL be refused while a row turns from refuse to allow without a `# change:` tail. A written example for a cell SHALL replace that cell's derived example.

#### Scenario: a loosened policy fails against the pinned row {#verification/FR-1234/S1}
- **GIVEN** a matrix file whose row for `{Note, :update}`, `:viewer`, `:active` says `refuse`
- **WHEN** the update policy is changed to authorize every actor and the suite runs
- **THEN** that cell fails naming the row, the file and the new decision `allow`

#### Scenario: a check and a call that disagree fail {#verification/FR-1234/S2}
- **GIVEN** an action whose policy allows `:clerk` while its change raises a forbidden error for a clerk
- **WHEN** the suite runs
- **THEN** the cell for `:clerk` fails naming `Ash.can?` true and the call forbidden

#### Scenario: a suspended tenant's write is refused {#verification/FR-1234/S3}
- **GIVEN** a product module naming tenant states `:active` and `:suspended`, and a matrix row `refuse` for every create in `:suspended`
- **WHEN** a policy check that refuses writes in a suspended tenant is removed
- **THEN** each create's `:suspended` cell fails against its row

#### Scenario: a loosening without a change tail is not written {#verification/FR-1234/S4}
- **WHEN** the matrix is written over a row that turns from `refuse` to `allow` with no `# change:` tail
- **THEN** the write is refused, naming the row

#### Scenario: a written example replaces one cell {#verification/FR-1234/S5}
- **GIVEN** a companion example for `{Note, :archive}` as `:owner` in `:closed` expecting `:ok`
- **WHEN** the suite runs
- **THEN** that cell runs the written example, and every other cell of the action stays derived

### Requirement: `verification/FR-1235` - each accepted constraint and identity has a derived refusal, and accepted values read back

For each attribute an action accepts and each argument it takes, the kit SHALL derive one example per declared constraint: a required value left out, a string past its length, a value outside `one_of`, a value that does not `match`, and a number outside its min or max. Each SHALL start from the base example, break only that constraint, and expect the action's invalid error on that field. The error message SHALL be shown in each locale the product ships, and no row SHALL be written. A constraint the generator cannot break SHALL be reported as skipped by resource, action and field.

For each identity of a resource with a create action, the kit SHALL derive one example that creates a row and then a second row in the same tenant with the same identity values, and SHALL expect the invalid error on the identity's fields with one row left. For each create and update action, the kit SHALL derive one example that reads the written row back through the resource's primary read and SHALL expect each accepted attribute to equal its input after the attribute type's cast, except attributes the action changes after input, which the kit SHALL name in the run's summary.

#### Scenario: a dropped validation fails the derived refusal {#verification/FR-1235/S1}
- **GIVEN** an attribute `title` with `constraints max_length: 80` accepted by `:create`
- **WHEN** a change before validation truncates or replaces `title`, so that an 81-character title is accepted
- **THEN** the derived `title/max_length` example fails, naming the field and the row written

#### Scenario: the refusal is shown in each locale {#verification/FR-1235/S2}
- **GIVEN** a product shipping English and Russian, and a required `name` whose Russian message is missing
- **WHEN** the derived `name/required` example runs
- **THEN** it fails for the Russian locale, naming the msgid

#### Scenario: a constraint that cannot be broken is reported {#verification/FR-1235/S3}
- **GIVEN** an argument with a custom constraint module the generator cannot invert
- **WHEN** the suite runs
- **THEN** the run's summary lists the resource, the action and the field as skipped, and the suite does not fail on it

#### Scenario: a dropped identity fails the derived duplicate {#verification/FR-1235/S4}
- **GIVEN** an identity `unique_title` on `[:title]`
- **WHEN** the identity is no longer enforced, its unique index and its eager check removed, and the suite runs
- **THEN** the derived `unique_title/duplicate` example fails, naming the identity and the two rows written

#### Scenario: a value lost on write fails the round trip {#verification/FR-1235/S5}
- **GIVEN** `:update` accepting `title` and `note`
- **WHEN** a change in `:update` drops `note` from the changeset
- **THEN** the derived `:update/read_back` example fails, naming `note`, its input and the value read

### Requirement: `verification/FR-1236` - a derived test leaves only with its lock row

Each run of a domain suite SHALL compare the derived subject keys it holds with a committed lock file of those keys. A key in the lock that the run no longer derives SHALL fail the run, naming the key and the declaration it came from. A key the run derives that the lock lacks SHALL be added when the lock is written. A key the run no longer derives SHALL stop failing only when its row ends in a `# change:` tail naming the change that retired it; rows SHALL NOT be deleted.

#### Scenario: a removed constraint fails through the lock {#verification/FR-1236/S1}
- **GIVEN** a lock that holds the key of the derived `title/max_length` example
- **WHEN** the `max_length` constraint is deleted and the suite runs
- **THEN** it fails naming the key and the attribute `title`

#### Scenario: a new declaration joins the lock {#verification/FR-1236/S2}
- **WHEN** a new `forbid_if` policy is added and the lock is written
- **THEN** the lock holds its derived key and the run passes

### Requirement: `verification/FR-1237` - a product screen's controls answer through their actions

A screen suite over a LiveView route SHALL find each rendered control that names an action, through a selector the product names once, and map it to a resource, an action and a record. For each such control and each actor kind of the product module, the suite SHALL check four things:

- the control is shown exactly when `Ash.can?` allows the action for that actor and record;
- pressing it as an allowed actor runs that action;
- the same event sent by a refused actor is refused by the action, changes no row and shows a refusal text;
- a control drawn disabled names its reason.

A control that names no action the product declares SHALL fail the suite, naming the control.

#### Scenario: a button shown to a refused actor fails {#verification/FR-1237/S1}
- **GIVEN** a notes screen whose `archive` button is drawn for every actor, and a policy that refuses `:viewer`
- **WHEN** the screen suite runs
- **THEN** it fails for `:viewer`, naming the control and `Ash.can?` false

#### Scenario: a forged event is refused and changes nothing {#verification/FR-1237/S2}
- **GIVEN** a screen whose `archive` handler calls the action with `authorize?: false`
- **WHEN** the suite sends the `archive` event as `:viewer`
- **THEN** it fails, naming the event and the row it changed

#### Scenario: a button that runs another action fails {#verification/FR-1237/S3}
- **GIVEN** a control that names `archive` but whose handler calls `:destroy`
- **WHEN** the suite presses it as `:owner`
- **THEN** it fails, naming `archive` as declared and `:destroy` as run

### Requirement: `verification/FR-1238` - every declared state is reachable and no undeclared transition succeeds

The sequence property a resource derives (`verification/FR-018`) SHALL fail when its draws never reach a state the resource declares. The draws SHALL cover the run profile's count and an exhaustive walk of the transition table. It SHALL also fail when an action moves a row between two states that the transition table does not link. Each failure SHALL name the state or the pair.

#### Scenario: an unreachable state fails {#verification/FR-1238/S1}
- **GIVEN** a state machine declaring `:archived` with no transition into it
- **WHEN** the sequence property runs
- **THEN** it fails naming `:archived` as unreachable

#### Scenario: an undeclared move fails {#verification/FR-1238/S2}
- **GIVEN** an update action whose change sets `status` to `:posted` from `:draft`, where the table links `:draft` only to `:approved`
- **WHEN** the sequence property runs
- **THEN** it fails naming the pair `:draft` to `:posted`

### Requirement: `verification/FR-1239` - a derived suite's cost is bounded per gate

A matrix check SHALL build the tenant and actor of each kind and tenant state once and use them read-only for its `Ash.can?` checks. Each real call SHALL write only inside its own tenant. Under the precommit gate, every matrix cell SHALL be checked by `Ash.can?`, and the real call of `verification/FR-1234` SHALL run for one cell per action and decision where fewer than two dimensions of the matrix vary, else as `verification/FR-1242` says. Under the prepush gate, the real call SHALL run for every cell. Property counts SHALL come from a per-gate profile whose precommit count does not exceed its prepush count, and whose prepush count does not exceed its nightly count. Under the precommit gate, only the suites of the resources a diff touches SHALL run, and the run SHALL name the ones it skipped.

#### Scenario: precommit runs one real call per action and decision {#verification/FR-1239/S1}
- **GIVEN** an action with six actor kinds, four allowed and two refused
- **WHEN** the suite runs under precommit
- **THEN** six `Ash.can?` checks run and two real calls run, one allowed and one refused

#### Scenario: prepush runs every cell {#verification/FR-1239/S2}
- **WHEN** the same suite runs under prepush
- **THEN** six real calls run

#### Scenario: an untouched resource is skipped in precommit {#verification/FR-1239/S3}
- **GIVEN** a diff that changes only `Note`
- **WHEN** precommit runs the domain suites
- **THEN** only `Note`'s derived examples run, and the summary names the skipped resources

### Requirement: `verification/FR-1588` - another tenant's row is refused as a reference on every create and update

For every `belongs_to` of a tenant resource whose source attribute a create or update action accepts, and for every uuid argument that the product module names as a reference to a tenant resource, the kit SHALL derive one `another_tenant_reference` example per action. The example SHALL start from the base example, replace only that attribute or argument with the id of a row of the destination resource built in another tenant, and SHALL expect the action's invalid or forbidden error on that attribute or argument. It SHALL also expect no new row in either tenant and, for an update, the stored row unchanged. Each such key SHALL be written to the derived-key lock of `verification/FR-1236`, so a reference whose example is no longer derived fails the run.

#### Scenario: an unguarded reference on create fails {#verification/FR-1588/S1}
- **GIVEN** a tenant resource `Department` with `belongs_to :work_schedule` onto a tenant resource, accepted by `:create`, and no reference check
- **WHEN** the domain suite runs
- **THEN** the derived `Department.create/another_tenant_reference/work_schedule_id` example fails, naming the attribute and the row written

#### Scenario: an unguarded reference on update fails and the row is unchanged when guarded {#verification/FR-1588/S2}
- **GIVEN** the same `belongs_to` accepted by `:update`, first with a reference check and then with the check removed
- **WHEN** the suite runs each time
- **THEN** it passes with the check, the stored `work_schedule_id` unchanged, and fails without it, naming the attribute and the stored value

#### Scenario: a reference argument the product names is derived {#verification/FR-1588/S3}
- **GIVEN** a create action with a uuid argument `parent_id` that a change turns into a relation, listed by the product module as a reference to the same resource
- **WHEN** the argument's check is removed and the suite runs
- **THEN** the derived `parent_id` example fails, naming the argument

#### Scenario: a vanished reference example fails through the lock {#verification/FR-1588/S4}
- **GIVEN** a lock that holds the key of a derived `another_tenant_reference` example
- **WHEN** the product module stops listing that argument and the suite runs
- **THEN** it fails naming the key, until the row leaves the lock with a `# change:` tail

### Requirement: `verification/FR-1589` - a read runs without each argument its filter or policy reads

For each read action, the kit SHALL derive one `without_argument` example for each argument that is optional, and for each argument that a preparation, filter or policy of the action reads, as the product module lists them. The example SHALL run the read with that argument left out, through a real call and through `Ash.can?` with no arguments, in a tenant holding rows the argument would tell apart and beside another tenant's row. It SHALL fail when the read returns another tenant's row, returns a row that no value of the argument selects, or emits Ash's warning about comparing a value with `nil`, naming the action and the argument.

#### Scenario: a missing argument compared with nil fails {#verification/FR-1589/S1}
- **GIVEN** a read `:for_item` whose preparation filters `item_id == ^item_id` with no clause for a missing `item_id`
- **WHEN** the derived `without_argument` example runs through `Ash.can?` with no arguments
- **THEN** it fails naming `:for_item`, `item_id` and the `nil` comparison warning

#### Scenario: a missing optional filter that returns every row fails {#verification/FR-1589/S2}
- **GIVEN** a read with an optional `owner_id` that a policy filter reads, and a preparation that drops the filter when `owner_id` is missing
- **WHEN** the example runs with `owner_id` left out
- **THEN** it fails naming the rows returned that no `owner_id` selects

#### Scenario: a read that selects nothing without its argument passes {#verification/FR-1589/S3}
- **GIVEN** the read of S1 with a clause that filters `false` when `item_id` is missing
- **WHEN** the example runs
- **THEN** it passes with no rows and no warning

### Requirement: `verification/FR-1590` - a route a lower role may not open is refused

The routes suite of `verification/FR-060` SHALL take the product module's actor kinds and SHALL read, from the committed access matrix of `verification/FR-1234`, one row per route and actor kind saying `allow` or `refuse`. For each `refuse` row, it SHALL derive a `refused_role` visit that signs in as that kind and expects a redirect the suite lists as a refusal, or a forbidden or not-found answer. A visit that mounts SHALL fail, naming the route and the kind. A route with no row for a kind SHALL fail the suite, naming the route and the kind. A row SHALL turn from `refuse` to `allow` only under the loosening rule of `verification/FR-1234`.

#### Scenario: a lower role that mounts an administrator screen fails {#verification/FR-1590/S1}
- **GIVEN** a route `/settings/users` whose matrix row for `:cashier` says `refuse`, in a `live_session` with no role check
- **WHEN** the routes suite runs
- **THEN** the `refused_role` visit as `:cashier` fails, naming `/settings/users` and `:cashier`

#### Scenario: a refused visit that redirects passes {#verification/FR-1590/S2}
- **GIVEN** the same route with an `on_mount` role check that redirects a `:cashier` to the listed refusal path
- **WHEN** the routes suite runs
- **THEN** the visit passes

#### Scenario: a new route with no row fails {#verification/FR-1590/S3}
- **WHEN** a route is added to the router and the matrix file has no row for it
- **THEN** the suite fails naming the route and each kind without a row
