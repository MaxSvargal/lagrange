## ADDED Requirements

### Requirement: `testing/FR-1267` - every Spark DSL package ships one verification kit of six parts

Each framework package that defines a Spark DSL extension SHALL ship, in
its `test_kit/`, one module implementing the `LagrangeTestKit.Kit`
behaviour. The module SHALL name the extensions it covers and SHALL
return, for each: its compile-time verifiers, its generators, its laws
(each with a key, the requirement it grades and a declaration mutant), its
inventory of declaration facts, its `custom` escapes and its ceiling file.
A product SHALL run every kit that covers a domain's extensions through
one `use` per domain, naming no kit. The kits check SHALL report a
package that defines an extension with no kit covering it, and a kit
missing a part, naming the package, the extension and the part.

#### Scenario: a kit is found by its behaviour {#testing/FR-1267/S1}
- **GIVEN** a fixture package with one Spark extension and a `test_kit/` module implementing `LagrangeTestKit.Kit` for it
- **WHEN** a fixture domain whose resource uses that extension runs `use LagrangeTestKit.Laws, domains: [Domain]`
- **THEN** the kit's laws run under their own subject keys, and the test module names no kit

#### Scenario: an extension without a kit {#testing/FR-1267/S2}
- **GIVEN** a fixture package that defines a Spark extension and no kit covering it
- **WHEN** the kits check runs
- **THEN** it reports the package and the extension

#### Scenario: a law without a mutant {#testing/FR-1267/S3}
- **GIVEN** a kit whose one law names no declaration mutant
- **WHEN** the kits check runs
- **THEN** it reports the kit, the law's key and the missing part `mutant`

### Requirement: `testing/FR-1268` - the inventory names each declaration fact's checker or its reason

`mix lagrange_test_kit.inventory` SHALL list, for a project, each
declaration fact its kits can hold (an action, a policy, an identity, an
attribute constraint, a transition, a law, a route, a printed form), the
checker key that covers it, the requirement that checker grades and the
checker's mutant. A fact with no checker SHALL carry a `custom` reason in
the kit's escape list, or be reported. The task SHALL print the count of
facts, of covered facts and of `custom` facts per declaration. Until a
project sets `inventory: :gate`, the task SHALL report and SHALL NOT fail.

#### Scenario: an uncovered fact is reported {#testing/FR-1268/S1}
- **GIVEN** a fixture resource with an identity and a kit that covers actions only
- **WHEN** `mix lagrange_test_kit.inventory` runs
- **THEN** it lists the identity with no checker and exits 0

#### Scenario: a custom reason covers a fact {#testing/FR-1268/S2}
- **GIVEN** the same resource with `custom :identity, :by_code, "checked by the provider's import"`
- **WHEN** the task runs
- **THEN** the identity is listed as `custom` with its reason, and the custom count for that resource is 1

#### Scenario: the gate mode fails {#testing/FR-1268/S3}
- **GIVEN** the fixture of S1 and `inventory: :gate`
- **WHEN** the task runs
- **THEN** it exits non-zero naming the resource and the identity

### Requirement: `testing/FR-1269` - a test case carries one scope built from its tags

A kit case SHALL build one `Lagrange.Scope` per test from the tags
`tenant:` and `actor:` (an actor kind of the product module, or `:system`)
and SHALL pass it to the test as `scope`. Kit helpers, derived tests and
examples rows SHALL accept `scope:` in place of `tenant:`, `actor:` and
`authorize?:`. A test without the tags SHALL get the product module's
default tenant and actor kind. `authorize?: false` SHALL be reachable only
through the actor kind `:system`.

#### Scenario: the scope follows the tags {#testing/FR-1269/S1}
- **GIVEN** a fixture product module with actor kinds `owner` and `clerk` and a test tagged `actor: :clerk`
- **WHEN** the test calls a domain action with `scope: scope`
- **THEN** the action runs as a clerk of the test's tenant, and a policy that admits only owners refuses it

#### Scenario: no tags {#testing/FR-1269/S2}
- **WHEN** a test without tags reads `scope`
- **THEN** it holds the product module's default tenant and actor kind

#### Scenario: system bypasses policies {#testing/FR-1269/S3}
- **GIVEN** a test tagged `actor: :system`
- **WHEN** it calls an action that a policy refuses to every other actor kind
- **THEN** the action runs with authorization off

### Requirement: `testing/FR-1270` - each tier's template database holds the product's world, built once

For each test tier whose `needs` include the database, the kit SHALL
build the product module's world (each declared tenant state with one
member of each actor kind, through the accounts and tenancy declarations)
into the tier's template database once per template digest
(`testing/FR-078`), and every test database SHALL be cloned from it. A
test SHALL read the world and SHALL write only in a tenant it creates.
A change to the product module, an accounts or tenancy resource, or a
migration SHALL change the digest.

#### Scenario: the world is built once {#testing/FR-1270/S1}
- **GIVEN** a fixture product module with two tenant states and two actor kinds
- **WHEN** two test runs start on one template digest
- **THEN** the world's builder runs once, and both runs see four members

#### Scenario: a changed product module rebuilds {#testing/FR-1270/S2}
- **GIVEN** a built template
- **WHEN** the product module adds an actor kind and a run starts
- **THEN** the digest differs and the world is rebuilt with the new kind

#### Scenario: a write to the world is refused {#testing/FR-1270/S3}
- **WHEN** a test updates a member of the world's tenant
- **THEN** the test fails naming the world's tenant and the write

### Requirement: `testing/FR-1271` - a diff reruns the derived tests of the declarations it touched

A derived test SHALL carry its declaration's subject key as a tag. The
affected run (`testing/FR-001`) SHALL select, for a diff, the derived tests
whose declaration module, or whose kit's source, is in the diff's
closure, and SHALL NOT select the derived tests of other declarations of
the same file's kit. The selection SHALL be the same as a full derived run
filtered to those keys.

#### Scenario: one resource changes {#testing/FR-1271/S1}
- **GIVEN** two fixture resources A and B in one domain under one kit
- **WHEN** the diff touches A only and the affected run selects
- **THEN** A's derived tests run and B's do not

#### Scenario: the kit changes {#testing/FR-1271/S2}
- **WHEN** the diff touches the kit's source
- **THEN** the derived tests of A and B both run

### Requirement: `testing/FR-1272` - hand-written test lines and custom escapes per declaration only fall

The hand-lines task SHALL count, per inventory declaration, the
hand-written test lines that name it and its `custom` escapes, and SHALL
compare each with its row in `hand_lines.ceiling`, a keyed, down-only
ledger of `Gatehouse.Bookkeeping`. A count above its row SHALL fail unless
the row's line carries a `# change:` tail; a count below SHALL lower the
row on a green run. Lines of a test that grades a gate tool SHALL count
against the product's `gate_tool` row, which only falls.

#### Scenario: a new hand test over a covered declaration {#testing/FR-1272/S1}
- **GIVEN** a resource whose row is 40 and a diff adding a 12-line hand test of it
- **WHEN** the hand-lines task runs
- **THEN** it fails naming the resource, 52 and 40

#### Scenario: a derived check replaces a hand test {#testing/FR-1272/S2}
- **GIVEN** the same row and a diff deleting a 15-line hand test beside the derived key that replaces it
- **WHEN** a green run writes the ledger
- **THEN** the row is 25

#### Scenario: a raise with a reason {#testing/FR-1272/S3}
- **GIVEN** the diff of S1 and the row's line ending `# change: tax rounding needs a hand example`
- **WHEN** the task runs
- **THEN** it passes and the row is 52
