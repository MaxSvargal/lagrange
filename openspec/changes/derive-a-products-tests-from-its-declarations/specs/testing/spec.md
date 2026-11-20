## ADDED Requirements

### Requirement: `testing/FR-1262` - refusals are asserted by one pair of helpers

The test kit SHALL provide `assert_forbidden/1` and `assert_invalid/2`. `assert_forbidden/1` SHALL pass only on an Ash forbidden error, or on the refusal a screen shows for one. `assert_invalid/2` SHALL pass only on an invalid error that holds an error on the named field, and, when given text and a locale, only when that error's message in that locale contains the text. Each SHALL fail on any other result, an `:ok` included, and the failure SHALL print the result. A forbidden error SHALL NOT satisfy `assert_invalid/2`, and an invalid error SHALL NOT satisfy `assert_forbidden/1`.

#### Scenario: a forbidden error does not pass as invalid {#testing/FR-1262/S1}
- **WHEN** `assert_invalid(result, field: :title)` is given a forbidden error
- **THEN** it fails and prints the forbidden error

#### Scenario: the message is checked in the locale {#testing/FR-1262/S2}
- **GIVEN** a product whose German catalog lacks the `:title` length message, and an invalid error on `:title`
- **WHEN** `assert_invalid(result, field: :title, text: "lang", locale: "de")` runs
- **THEN** it fails naming the field, the locale and the message found

### Requirement: `testing/FR-1263` - hand-written test lines per resource only fall

A task SHALL count, for each resource of a product, the lines of the hand-written test files that name the resource. A file that names several resources SHALL count for each of them. A derived suite's module SHALL count for none. The task SHALL write one row per resource to a keyed `hand_lines.ceiling` beside the product's `test.ceiling`. The gate SHALL fail when a resource's count rises above its row. A row SHALL rise only with a `# change:` tail, and the task's `--write` SHALL only lower rows or add rows for new resources.

#### Scenario: a hand-written test beside a derived one fails {#testing/FR-1263/S1}
- **GIVEN** a ceiling row `Note 120`
- **WHEN** a 30-line hand-written test of `Note` is added and the gate runs
- **THEN** it fails naming `Note`, 150 and the row

#### Scenario: a deletion lowers the row {#testing/FR-1263/S2}
- **WHEN** 40 lines of `Note` tests are deleted and `--write` runs
- **THEN** the row reads `Note 80`

#### Scenario: a raised row needs a change {#testing/FR-1263/S3}
- **WHEN** the row is raised to `Note 150` with no `# change:` tail
- **THEN** the bookkeeping check fails naming the row

### Requirement: `testing/FR-1264` - one call runs every derived law of a product's domains

`assert_laws/2` SHALL run, over the domains it is given, every derived property: each declared invariant's property (`testing/FR-1050`), each verified action's outcome property (`verification/FR-016`), and each resource's sequence property (`verification/FR-018`, `verification/FR-1238`). It SHALL also run each declared action law (`testing/FR-1265`). It SHALL fail when a resource that declares an invariant, outcomes, a transition table or an action law gets no property, naming the resource and the declaration. It SHALL print, per resource, the properties it ran and their draw counts.

#### Scenario: a declared invariant with no property fails {#testing/FR-1264/S1}
- **GIVEN** a resource with one invariant whose `after` actions the generator cannot draw inputs for
- **WHEN** `assert_laws/2` runs over its domain
- **THEN** it fails naming the resource and the invariant

#### Scenario: a broken invariant is caught through the sweep {#testing/FR-1264/S2}
- **GIVEN** a resource with a refusing invariant `balance >= 0` after `:withdraw`
- **WHEN** the invariant's after-action check is removed and `assert_laws/2` runs
- **THEN** the invariant's property fails with a shrunk sequence

### Requirement: `testing/FR-1265` - idempotence and inverse actions are declared laws

The `invariants` section SHALL accept two laws. `idempotent :action` states that running the action twice on a row leaves the same row as running it once. `inverse :undo, of: :do, measure: expr` states that running `:do` and then `:undo` returns `measure` to its value before `:do`. Each SHALL derive a property over rows and inputs drawn from the resource's declarations. A failing draw SHALL print the row, the inputs and both values. A law that names an action the resource lacks SHALL fail the compile.

#### Scenario: a repeated post that doubles a balance fails {#testing/FR-1265/S1}
- **GIVEN** `idempotent :post` on a document whose post adds its amount to a balance each time
- **WHEN** the laws run
- **THEN** the property fails, printing the balance after one and after two posts

#### Scenario: a reverse that leaves a remainder fails {#testing/FR-1265/S2}
- **GIVEN** `inverse :reverse, of: :post, measure: balance`, and a reverse that subtracts the amount without its fee
- **WHEN** the laws run
- **THEN** the property fails, printing the balance before the post and after the reverse

#### Scenario: a law naming a missing action does not compile {#testing/FR-1265/S3}
- **WHEN** a resource declares `idempotent :repost` and has no `:repost` action
- **THEN** compiling it fails naming `:repost`

### Requirement: `testing/FR-1266` - a test states its tenant and actor once, and the action under test still names them

`use LagrangeTestKit.Scope` in a case template SHALL build, per test, a tenant and an actor through the product module (`verification/FR-1233`), of the kind the test's `@tag actor:` names or the product's default kind, and SHALL put `tenant`, `actor` and an `Ash.Scope` value `scope` into the test's context. `as(scope, kind)` SHALL return a scope in the same tenant for another actor kind, and `elsewhere(scope)` a scope of another tenant. Record builders that take no tenant or actor SHALL use the test's scope. A call of an action under test SHALL get its tenant and actor only from an explicit `scope:` or `tenant:` and `actor:`: the kit SHALL NOT set a process-wide actor or tenant, so a call that names neither keeps the action's own refusal. Each test SHALL get its own scope, and async tests SHALL NOT see each other's.

#### Scenario: a builder uses the test's tenant {#testing/FR-1266/S1}
- **GIVEN** a test with `@tag actor: :clerk` and a builder called with no tenant
- **WHEN** the built row is read in the test's tenant
- **THEN** it is found, and the test's actor is a `:clerk` member of that tenant

#### Scenario: the scope never reaches an unscoped call {#testing/FR-1266/S2}
- **GIVEN** a test with a scope and a read action whose resource requires a tenant
- **WHEN** the action is called with no `scope:`, `tenant:` or `actor:`
- **THEN** the call is refused as having no tenant, as it is outside the kit

#### Scenario: another tenant's scope sees no rows of this one {#testing/FR-1266/S3}
- **GIVEN** a row built in the test's tenant
- **WHEN** the read runs with `scope: elsewhere(scope)`
- **THEN** it returns no rows, and the scope's tenant differs from the test's
