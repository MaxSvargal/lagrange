## ADDED Requirements

### Requirement: `verification/FR-1240` - every derived checker kills its declaration mutant

Each law of a kit SHALL name the smallest declaration edit it must catch
(drop a policy, widen a constraint, add a transition, remove an identity,
swap a law's measure, remove a guard). The kit's own suite SHALL apply each
mutant to a fixture declaration, run the law over it, and fail unless the
law fails on the mutant and passes on the unmutated fixture. The failure
SHALL name the kit, the law's key and the mutant.

#### Scenario: a law that catches its mutant {#verification/FR-1240/S1}
- **GIVEN** a kit law "a policy refuses the actor kinds it does not name" with the mutant "drop the action's policy"
- **WHEN** the kit's suite runs
- **THEN** the law passes on the fixture, fails on the mutant, and the suite is green

#### Scenario: a law that misses its mutant {#verification/FR-1240/S2}
- **GIVEN** a law whose body is replaced by one that always passes
- **WHEN** the kit's suite runs
- **THEN** it fails naming the kit, the law's key and the mutant

### Requirement: `verification/FR-1241` - the kits' sources are in the default mutation scope

The default `mutation: [sources:]` SHALL include `test_kit/**/*.ex`
beside `lib/**/*.ex`, so a diff to a package's kit is mutated by
`mix gatehouse.mutate` with no setting, and the focus and the weekly
rotation (`verification/FR-1267`, `verification/FR-1268`) mutate kit code
once they exist. Fault injection into a kit SHALL run against the kit's
own suite, not a product's. No gate SHALL read the result
(`verification/FR-020`).

#### Scenario: a weakened kit body survives {#verification/FR-1241/S1}
- **GIVEN** a package with a kit and no `mutation:` settings of its own
- **WHEN** a diff deletes an assertion in a law body and `mix gatehouse.mutate` runs in that package
- **THEN** a mutant of the law body is listed among the survivors, the mutants it kills are caught by the kit's own suite, and the task exits 0

### Requirement: `verification/FR-1242` - precommit's real matrix calls cover every pair of dimension values

For an access matrix over the dimensions actor kind, tenant state, row
state and input class, precommit SHALL check `Ash.can?` for every cell and
SHALL make real calls for a strength-2 covering array of the dimensions:
every pair of values of any two dimensions appears in at least one real
call. An action fewer than two of whose dimensions have two values or more
has no pair to cover; `verification/FR-1239` decides its calls. The array
SHALL be the same for the same matrix. Prepush SHALL make
real calls for every cell. A real call that disagrees with the catalogue
SHALL fail and print the cell.

#### Scenario: pairs are covered {#verification/FR-1242/S1}
- **GIVEN** a fixture matrix of 3 actor kinds, 2 tenant states, 3 row states and 2 input classes (36 cells)
- **WHEN** precommit's profile builds the real calls
- **THEN** every pair of values of any two dimensions is in at least one call, and the calls are fewer than 36

#### Scenario: a pairwise fault is caught {#verification/FR-1242/S2}
- **GIVEN** a policy mutant that admits a clerk only on a closed tenant
- **WHEN** precommit's matrix runs
- **THEN** a real call disagrees with the catalogue and the failure prints the cell `clerk, closed`

#### Scenario: the same array twice {#verification/FR-1242/S3}
- **WHEN** precommit's profile builds the calls twice for one matrix
- **THEN** the two lists are equal

### Requirement: `verification/FR-1243` - identities refuse a collision and attributes round-trip

For each identity of a verified resource, the kit SHALL derive a test that
writes two records equal on the identity's keys in one tenant and expects
the second refused on the identity, and writes them in two tenants and
expects both accepted when the identity is tenant-scoped. For each
attribute, the kit SHALL derive a property that a drawn value written,
read back and cast is equal to the value written.

#### Scenario: an identity collision {#verification/FR-1243/S1}
- **GIVEN** a fixture resource with identity `:unique_code` on `code`
- **WHEN** its derived identity test runs
- **THEN** the second create in the tenant is refused naming `:unique_code`, and the create in another tenant succeeds

#### Scenario: a removed identity is caught {#verification/FR-1243/S2}
- **GIVEN** the identity's unique index dropped from the fixture's migration
- **WHEN** the derived identity test runs
- **THEN** it fails naming the identity

#### Scenario: a lossy type is caught {#verification/FR-1243/S3}
- **GIVEN** a fixture `Decimal` attribute stored in a column that truncates to two places
- **WHEN** the round-trip property runs
- **THEN** it fails and prints the shrunk value

### Requirement: `verification/FR-1244` - declared laws of order, conservation and compensation are checked as relations

A resource or flow SHALL be able to declare, in its `verification`
section, `commutes [action, ...]` (independent documents of those actions,
posted in any order, leave the same state), `conserves measure, over:
[action, ...]` (a declared sum is unchanged by those actions) and, for a
flow step with a compensation, `compensates step` (the step and its
compensation leave the state before the step). For each, the kit SHALL
derive a property over drawn sequences that compares the two sides of the
relation and prints the shrunk sequence on a failure.

#### Scenario: an order-dependent post {#verification/FR-1244/S1}
- **GIVEN** a fixture whose `post` reads a running total it does not lock and `commutes [:post]`
- **WHEN** the derived property runs
- **THEN** it fails and prints two documents and the two orders

#### Scenario: a leaking transfer {#verification/FR-1244/S2}
- **GIVEN** `conserves :quantity, over: [:transfer]` and a transfer mutant that rounds one side
- **WHEN** the derived property runs
- **THEN** it fails naming the measure and printing the shrunk transfer

#### Scenario: a compensation that leaves a trace {#verification/FR-1244/S3}
- **GIVEN** a flow step whose compensation leaves the reservation row in place and `compensates :reserve`
- **WHEN** the derived property runs
- **THEN** it fails naming the step and the leftover row

### Requirement: `verification/FR-1245` - a printed form is checked against its golden file

A resource's `verification` section SHALL accept `golden name, render:
{Module, :fun}, state: state_name, volatile: [field, ...]`, declaring a
printed form of that resource, the named state it is rendered from
(`verification/FR-007`) and its volatile fields. The kit SHALL render the
form from the state, blank its volatile fields and compare the bytes with
the committed golden file under `test/golden/`. A difference SHALL fail and
print the first differing line. `mix fix` SHALL re-record a golden file
only when the diff touches the form or its source (`testing/FR-033`).

#### Scenario: a changed total {#verification/FR-1245/S1}
- **GIVEN** a fixture invoice form and its golden file
- **WHEN** the form's total stops rounding and the kit runs
- **THEN** it fails printing the total's line from both files

#### Scenario: a volatile field {#verification/FR-1245/S2}
- **GIVEN** the form names `printed_at` volatile
- **WHEN** the form is rendered on two days
- **THEN** both renders equal the golden file

### Requirement: `verification/FR-1246` - an examples row may draw, and runs as a property

A field of an examples row SHALL accept `draw(generator)`. A row with a
drawn field SHALL run as a property under the gate's profile
(`verification/FR-019`), with the row's other fields fixed, and SHALL keep
its subject key. A failure SHALL shrink and print the row with each drawn
field replaced by its shrunk literal, ready to paste into the table.

#### Scenario: a drawn row passes {#verification/FR-1246/S1}
- **GIVEN** a row `:within_stock, [input: [qty: draw(decimal(min: 1, max: 10))]] -> :ok` on a balance of 10
- **WHEN** the table runs
- **THEN** the row runs the profile's count of draws and passes

#### Scenario: a drawn row fails and prints a literal row {#verification/FR-1246/S2}
- **GIVEN** the same row and a mutant that refuses a quantity equal to the balance
- **WHEN** the table runs
- **THEN** it fails and prints `:within_stock, [input: [qty: Decimal.new("10")]] -> :ok`

### Requirement: `verification/FR-1247` - an action declares a precondition, and a violation blames its caller

The `verification` section SHALL accept `requires action, {Module, :fun}`,
called before the action as `fun(input, record)` where `record` is the
record before the write for an update or destroy and `nil` otherwise. An
`ensures` SHALL receive the record before the write as well as the result
and the input. In dev and test, a `requires` that does not hold SHALL fail
the call before the action's changes run, and the failure SHALL name the
subject, the check and the caller's module and line. A `requires` SHALL
take the same runtime path as a flow step's `requires`
(`Lagrange.Verification.Runtime`).

#### Scenario: a precondition holds {#verification/FR-1247/S1}
- **GIVEN** `requires :post, {Checks, :period_open?}` on a fixture resource
- **WHEN** a test posts in an open period
- **THEN** the action runs and returns `:ok`

#### Scenario: a precondition fails in test {#verification/FR-1247/S2}
- **WHEN** a test posts in a closed period
- **THEN** the call raises before any change runs, naming the subject, `period_open?` and the test's module and line, and no row is written

#### Scenario: an ensures sees the record before {#verification/FR-1247/S3}
- **GIVEN** `ensures :withdraw, {Checks, :dropped_by_amount?}` comparing the balance before with the balance after
- **WHEN** a mutant withdraws twice the amount
- **THEN** the test fails naming the check

### Requirement: `verification/FR-1248` - an action's derived property holds its contract

For an action that declares `requires`, `ensures` or an invariant it can
break, the derived property (`verification/FR-016`) SHALL draw inputs from
the action's generator, keep only those its `requires` accepts, run the
action, and hold its `ensures` and every invariant whose `after` names it.
A generator from which `requires` keeps no input within the profile's
draws SHALL fail the property, naming the action and the check.

#### Scenario: the contract property catches a broken postcondition {#verification/FR-1248/S1}
- **GIVEN** an action whose `ensures` a mutant breaks for inputs above 100
- **WHEN** its derived property runs
- **THEN** it fails and prints a shrunk input of 101

#### Scenario: a precondition that admits nothing {#verification/FR-1248/S2}
- **GIVEN** `requires :post, {Checks, :never?}`
- **WHEN** the derived property runs
- **THEN** it fails naming the action and `never?`, and does not pass vacuously

#### Scenario: an invariant the action breaks {#verification/FR-1248/S3}
- **GIVEN** a declared invariant `non_negative` with `after: [:withdraw]` and a mutant that skips the balance guard
- **WHEN** the derived property of `withdraw` runs
- **THEN** it fails naming `non_negative`

### Requirement: `verification/FR-1249` - every public DSL entity and section carries an example

Each `%Spark.Dsl.Entity{}` and `%Spark.Dsl.Section{}` of a framework
package's public extension SHALL carry a non-empty `examples:`. An extension
that a DSL module without `tier: :internal` names under
`default_extensions:` is public whatever its own tier. The
checks gate SHALL fail on one that does not, naming the package, the
extension and the entity or section. The generated DSL docs SHALL show
each example under its entity.

#### Scenario: an entity without an example {#verification/FR-1249/S1}
- **GIVEN** a fixture extension with one entity and no `examples:`
- **WHEN** the checks gate runs
- **THEN** it fails naming the package, the extension and the entity

#### Scenario: an internal extension is exempt {#verification/FR-1249/S2}
- **GIVEN** the same entity in an extension marked `@moduledoc tier: :internal`
- **WHEN** the checks gate runs
- **THEN** it reports nothing for it

#### Scenario: an internal extension of a public DSL is public {#verification/FR-1249/S3}
- **GIVEN** the extension of S2 named under `default_extensions:` of a DSL module with no `tier: :internal`
- **WHEN** the checks gate runs
- **THEN** it fails naming the package, the extension and the entity

### Requirement: `verification/FR-1250` - a package's usage rules carry a part generated from its DSL docs

A package that defines a Spark extension SHALL keep, in `usage-rules.md`,
one part between generated markers, written by the cheat-sheet task from
its extensions' docs and examples. The gate SHALL fail when regenerating
the part would change it. `mix fix` SHALL regenerate it. The hand part
outside the markers SHALL be kept byte for byte.

#### Scenario: a new entity lags the rules {#verification/FR-1250/S1}
- **GIVEN** a package whose extension gains an entity with an example
- **WHEN** the gate runs before regeneration
- **THEN** it fails naming the package and the fix

#### Scenario: regeneration keeps the hand part {#verification/FR-1250/S2}
- **WHEN** `mix fix` regenerates the part
- **THEN** the generated part shows the new entity and its example, and every line outside the markers is unchanged

### Requirement: `verification/FR-1251` - doctests are for pure functions, and every declared doctest runs

A `doctest` of a module SHALL be refused when any function whose doc it
runs calls a repo, an Ash action, a process send or receive, the clock or
the file system, directly or within its module; the refusal SHALL name
the module and the call. Every module whose docs carry `iex>` examples
SHALL be named by a `doctest` in its package's suite, or listed with a
reason; the gate SHALL fail on one that is neither.

#### Scenario: a doctest of an impure function {#verification/FR-1251/S1}
- **GIVEN** a module whose documented function calls `Repo.insert!`, and a `doctest` of it
- **WHEN** the gate runs
- **THEN** it fails naming the module and `Repo.insert!`

#### Scenario: a doctest nobody runs {#verification/FR-1251/S2}
- **GIVEN** a pure module with `iex>` examples and no `doctest` of it
- **WHEN** the gate runs
- **THEN** it fails naming the module

### Requirement: `verification/FR-1252` - a product's Ash domains are boundaries

The generator and the product preset SHALL make each Ash domain of a
product a boundary that exports its domain module and the resources its
code interface admits. A call from one domain's module into another
domain's unexported module, and a relationship to an unexported resource,
SHALL be a boundary warning, which fails the commit
(`verification/FR-089`). An existing crossing SHALL be listed once as an
opt-out and counted by `verification/FR-057`.

#### Scenario: a cross-domain call {#verification/FR-1252/S1}
- **GIVEN** a fixture product with domains `Stock` and `Sales`, where `Sales` exports only its domain module
- **WHEN** a `Stock` module calls a `Sales` resource module directly
- **THEN** the compile reports a boundary warning naming both modules, and the commit fails

#### Scenario: through the code interface {#verification/FR-1252/S2}
- **WHEN** the `Stock` module calls the `Sales` domain's code interface
- **THEN** the compile reports nothing

### Requirement: `verification/FR-1253` - a rule names the check that enforces it

A rule line in a package's `usage-rules.md`, a skill under `.claude/skills/`
or an agent rules file SHALL end with `(check: NAME)`, naming a gate step,
a source rule, a Spark verifier or a Boundary rule that exists, or with
`(advisory: REASON)`. The gate SHALL fail on a check name that resolves to
nothing, and on a file whose count of rule lines with neither is above its
row in a keyed, down-only ledger (`unchecked_rules.ceiling`), whose first
rows hold today's counts. A rule line is a list item whose text holds
SHALL, MUST, never or always.

#### Scenario: a rule with no check {#verification/FR-1253/S1}
- **GIVEN** a usage rules file whose row is 0 and a new line "- Never call `Repo` from a LiveView."
- **WHEN** the gate runs
- **THEN** it fails naming the file and line

#### Scenario: a named check that does not exist {#verification/FR-1253/S2}
- **GIVEN** the same line ending `(check: no_repo_in_live)` and no check of that name
- **WHEN** the gate runs
- **THEN** it fails naming the line and `no_repo_in_live`

#### Scenario: advisory {#verification/FR-1253/S3}
- **GIVEN** the line ending `(advisory: style; no check decides it)`
- **WHEN** the gate runs
- **THEN** it reports nothing for the line

### Requirement: `verification/FR-1254` - a generated entity of a verified app passes every gate and the inventory untouched

In an app whose dependencies hold `lagrange_resource` and whose config
names a product module (`verification/FR-1233`),
`mix lagrange_gen.gen.entity` SHALL write a resource with its
`verification` section (outcomes per action), an examples companion with
one row per outcome, the domain's boundary entry, and the kit `use` its
domain needs; that entity SHALL pass `mix precommit` and
`mix lagrange_test_kit.inventory` in gate mode with no `custom` escape and
no edit. In another app it SHALL write the resource, its test and the
domain's boundary entry.

#### Scenario: a fresh entity {#verification/FR-1254/S1}
- **GIVEN** an app of the generators whose dependencies hold `lagrange_resource` and whose config names a product module
- **WHEN** `mix lagrange_gen.gen.entity Stock.Item name:string qty:decimal` runs and then `mix precommit` and the inventory in gate mode run
- **THEN** both exit 0 and the inventory lists every fact of `Stock.Item` as covered
- **AND** the same task in an app with no `lagrange_resource`, or with no product module, writes the resource with no `verification` section, its test and the domain's boundary entry, and no companion

## MODIFIED Requirements

### Requirement: `verification/FR-005` — a violated contract in production is recorded and changes nothing

In production, by default, an `ensures`, `invariant`, action `requires` or
step `requires` that does not hold SHALL NOT change the result, the error
or the next step of the work that broke it. It SHALL emit one telemetry
event and record one violation, which names the subject, the check, the
tenant when there is one, and the run when there is one. Operators SHALL
be able to read the violation, and tenants SHALL NOT. Inside a run, the
violation SHALL also be a wall on that run. A product SHALL be able to set
the production mode to `:refuse`, for all contracts or per contract: a
violated contract then rolls back the action's transaction and returns a
field-free error naming the check, a precondition's error blames the
caller and a postcondition's or invariant's blames the action, and the
violation is still recorded. In dev and test every contract SHALL assert,
whatever the production mode.

#### Scenario: an action breaks its ensures in production {#verification/FR-005/S1}
- **WHEN** an action whose result breaks its `ensures` runs with verification recording
- **THEN** the caller receives the action's own result, unchanged; one violation event carries the subject and the check; and a violation is recorded for that subject

#### Scenario: a flow step breaks its invariant in production {#verification/FR-005/S2}
- **WHEN** a flow step's result breaks the step's `invariant` while verification is recording
- **THEN** the run goes on to its next step and completes, and the run carries a wall of kind `verification` naming the step

#### Scenario: a product chooses refusal {#verification/FR-005/S3}
- **GIVEN** production mode `:refuse` for `withdraw`'s `ensures`
- **WHEN** a `withdraw` whose result breaks it runs
- **THEN** the caller receives an error naming the check and blaming the action, no row is written, and one violation is recorded

#### Scenario: dev asserts whatever production says {#verification/FR-005/S4}
- **GIVEN** production mode `:record` and the dev environment
- **WHEN** an action breaks its `ensures`
- **THEN** the call raises naming the subject and the check
