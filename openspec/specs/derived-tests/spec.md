# derived-tests Specification

## Purpose
Tests derived from declarations: examples, properties, renderers and journeys.

## Requirements

### Requirement: `verification/FR-001` — an example lives in a companion module and runs as a test named by its subject key

A declaration's examples SHALL live in a companion module that names the
declaration it is for and is compiled only for tests. Each example SHALL
run as one ordinary test, named and tagged by its subject key: the
declaration's id and the example's name. A companion that names no real
declaration SHALL refuse to compile, naming what it could not find.

#### Scenario: an example runs as a test named by its subject key {#verification/FR-001/S1}
- **WHEN** a companion for an action declares an example
- **THEN** the companion holds one test whose name and `subject` tag are that subject key, and running it exercises the action and passes

#### Scenario: a companion for nothing refuses to compile {#verification/FR-001/S2}
- **WHEN** a companion names an action its resource does not define
- **THEN** the companion refuses to compile, and the message names the action and the resource

### Requirement: `verification/FR-002` — every declared path has an example

A companion SHALL refuse to compile while its declaration has a path no
example exercises. The paths are the declaration's declared outcomes; for
a branch step, each arm and the fallback; for a step with a compensation,
the compensation; and, for an action of a tenant-isolated resource, an
actor of another tenant. The refusal SHALL name each path that has no
example.

#### Scenario: a declared outcome with no example {#verification/FR-002/S1}
- **WHEN** an action declares the outcomes `ok` and `invalid amount`, and its companion has an example only for `ok`
- **THEN** the companion refuses to compile, naming the `invalid amount` outcome

#### Scenario: a branch arm and a compensation with no example {#verification/FR-002/S2}
- **WHEN** a flow's branch step has two arms and its companion exercises one, and a compensable step's companion never exercises its compensation
- **THEN** each companion refuses to compile, naming the missing arm and the compensation respectively

#### Scenario: a tenant-isolated action with no other-tenant example {#verification/FR-002/S3}
- **WHEN** an action of a tenant-isolated resource has examples for every outcome, none runs as an actor of another tenant, and none is a member's `:ok` example an other-tenant example can be derived from
- **THEN** the companion refuses to compile, naming the other-tenant actor

### Requirement: `verification/FR-003` — a declaration with outcomes and no companion is reported

A declaration that declares outcomes and has no companion SHALL be
reported by subject when the suite ends. It SHALL NOT fail a test run,
because a companion missing from a scoped run may exist elsewhere; the
diff-scoped lint is what fails a new declaration without examples.

#### Scenario: an uncovered declaration is listed {#verification/FR-003/S1}
- **WHEN** two actions declare outcomes and only one has a companion
- **THEN** the coverage report lists the other action's subject, and not the covered one

### Requirement: `verification/FR-004` — a violated postcondition fails the test

In test, an `ensures` that does not hold, a step `invariant` that does
not hold after the step, and a step `requires` that does not hold before
it SHALL fail the test that caused it. The failure SHALL name the
subject and the check.

#### Scenario: an example whose action breaks its ensures fails {#verification/FR-004/S1}
- **WHEN** an example runs an action whose result breaks the action's `ensures`
- **THEN** the example's test fails, with a message naming the check and the subject key

### Requirement: `verification/FR-006` — a check that proves nothing is refused

The tautology lint SHALL refuse an `ensures` whose check calls the
subject it checks, and an example whose expected value is computed by
calling its subject. Each refusal SHALL name the check or the example,
and the call.

#### Scenario: an ensures that calls its own action {#verification/FR-006/S1}
- **WHEN** an action's `ensures` names a function that runs that same action
- **THEN** the lint reports the check and the call

#### Scenario: an expected value computed by the subject {#verification/FR-006/S2}
- **WHEN** an example's `expect` calls the action it is an example of
- **THEN** the lint reports the example and the call

### Requirement: `verification/FR-007` — the platform builds the state an example declares

An example SHALL declare its state, and the platform SHALL build it: a
fresh tenant and its scope; an actor of the declared kind; each `given`
record with the parents its relationships require, in that tenant; the
port fakes scripted for that example only; and the clock pinned to the
example's `at` instant. A `setup` escape in the companion SHALL run after
the built state and SHALL be counted.

#### Scenario: a given record is built with its parents in the example's tenant {#verification/FR-007/S1}
- **WHEN** an example declares a custom domain registration by its attributes alone
- **THEN** the built state holds that registration, persisted with those attributes, under an environment and a project that exist, all in the example's tenant

#### Scenario: an example pins the clock {#verification/FR-007/S2}
- **WHEN** an example of a step declares `at` an instant
- **THEN** the step reads that instant as now

#### Scenario: a scripted fake answers only its own example {#verification/FR-007/S3}
- **WHEN** one example scripts the DNS resolver to answer a TXT record and the next example of the same step scripts nothing
- **THEN** the first example's step reads the record, and the second reads no record

### Requirement: `verification/FR-008` — a property draws only inputs the subject accepts

A property SHALL draw the subject's inputs from a generator filtered by
the subject's `requires`, so the subject's body never runs on an input
its precondition rejects. A generator that yields no accepted input SHALL
fail the property, not pass it.

#### Scenario: a property over generated inputs respects requires {#verification/FR-008/S1}
- **WHEN** a property runs a step that requires a positive `n` over generated integers
- **THEN** the step's body runs at least once, and only ever on a positive `n`

### Requirement: `verification/FR-009` — a new or changed declaration has examples or says why not

Before a commit, every new or changed action, flow step or tool SHALL
have at least one example, or declare an `untested` reason. Each reason
SHALL be counted, and the count SHALL NOT exceed the app's ceiling. A
ceiling may fall freely and rises only by an edit someone commits.

#### Scenario: an untested reason passes and is counted {#verification/FR-009/S1}
- **WHEN** a changed action has no examples and declares an `untested` reason
- **THEN** the lint passes that action and counts its reason

#### Scenario: no examples and no reason fails {#verification/FR-009/S2}
- **WHEN** a changed action has no examples and no `untested` reason
- **THEN** the lint fails, naming the action's subject

### Requirement: `verification/FR-010` — two test modules never share a subject key

Every test SHALL have at most one subject key: a declaration id and
example name, or a requirement id and scenario. Tests of one module MAY
share a key; they are that key's cases. Two test modules holding the
same key SHALL fail the trunk gate, naming the key and both modules' tests.
A test with no key SHALL be counted, not failed.

#### Scenario: two tests with one key fail {#verification/FR-010/S1}
- **WHEN** two test modules each tag a test with the same scenario
- **THEN** the overlap check reports that key with both tests

#### Scenario: a test with no key is counted {#verification/FR-010/S2}
- **WHEN** a test module carries no subject key
- **THEN** the overlap check counts it as unkeyed and reports no duplicate for it

### Requirement: `verification/FR-011` — the setup escape is counted

The examples report SHALL count, per run, the examples that use the
`setup` escape, the `untested` reasons, and the examples.

#### Scenario: a setup escape is counted {#verification/FR-011/S1}
- **WHEN** a companion has two examples and one uses `setup`
- **THEN** the report counts two examples and one setup escape, and the example with `setup` runs its setup after the built state

### Requirement: `verification/FR-012` — a built record is unique where it must be and nil where it is unset

The built state SHALL give each identity attribute an example leaves
unset (a hostname, a token, a slug) a value no other example holds, and
each optional attribute an example leaves unset `nil`. A resource SHALL
be able to name a state once, as attribute values, and an example SHALL
build a record from that name. A name the resource does not declare SHALL
fail the companion's compile.

#### Scenario: an unset optional attribute is nil {#verification/FR-012/S1}
- **WHEN** an example builds a registration from a named state that sets neither `released_at` nor `verified_at`, and reads it back
- **THEN** both are `nil`, whatever the seed

#### Scenario: two examples of one state hold different identities {#verification/FR-012/S2}
- **WHEN** two examples build the same named state, which sets no hostname
- **THEN** each record's hostname is one the other does not hold

#### Scenario: a misspelt state fails the compile {#verification/FR-012/S3}
- **WHEN** an example builds a state its resource does not declare
- **THEN** the companion fails to compile, naming the example, the state and the declared states

### Requirement: `verification/FR-013` — access refusals are derived from the declarations

Every action of a verified resource SHALL get, from the companion's first
`:ok` example, a derived example for another tenant's actor when the
resource is tenant-isolated (`:forbidden`, or an empty read), for a
missing row on an update or destroy, and for each `forbid_if` policy the
row or the input can meet. A missing row on a tenant-isolated resource
SHALL be answered as another tenant's row is, so the answer tells nobody
whether a row exists. A derived example SHALL carry its own subject key,
and a written example of the same name SHALL replace it.

#### Scenario: another tenant is refused by a derived example {#verification/FR-013/S1}
- **WHEN** a companion of a tenant-isolated update action writes only its `:ok` example
- **THEN** the run holds a derived `another_tenant` example under its own subject key, and it expects `:forbidden`

#### Scenario: a policy letting another tenant through fails it {#verification/FR-013/S2}
- **WHEN** the update policy authorizes every actor
- **THEN** the derived `another_tenant` example fails, naming its subject key

### Requirement: `verification/FR-014` — transition refusals are derived from the transition table

A verified resource SHALL be able to declare the states an action may
start from (`transition`), beside any state machine it uses. Each update
or destroy action SHALL get one derived example per state it may not start
from, expecting the action's guard refusal on that attribute.

#### Scenario: an illegal start state is refused by a derived example {#verification/FR-014/S1}
- **WHEN** an action declares it may start only from `:pending` and its companion writes only its `:ok` example
- **THEN** the run holds one derived example per other state, each expecting `{:invalid, :status}`

#### Scenario: a dropped guard fails it {#verification/FR-014/S2}
- **WHEN** the action's status guard is removed
- **THEN** the derived example for an illegal start state fails

### Requirement: `verification/FR-015` — examples that differ only in data are rows of one table

A companion SHALL be able to declare examples as rows, each a name, the
fields it changes and its outcome, over fields the rows share. A row's
`given` SHALL merge with the shared `given` by name. Each row SHALL run as
its own example, at its own line.

#### Scenario: a wrong row fails naming that row {#verification/FR-015/S1}
- **WHEN** one row of a table declares an outcome its subject does not return
- **THEN** only that row's test fails, named by its subject key and pointing at its line

### Requirement: `verification/FR-016` — every verified action carries a property derived from its declared outcomes

Each action of a verified resource that declares its outcomes SHALL get,
with no hand-written code, a property under its own subject key: any input
drawn from what the action accepts, on a row drawn from the resource's
declarations for an update or destroy, as a member of a fresh tenant,
yields one of the declared outcomes, and an `:ok` one keeps the action's
`ensures`.

#### Scenario: a verified action carries a derived property {#verification/FR-016/S1}
- **WHEN** a companion of a verified update action that declares `[:ok, :forbidden]` writes only its `:ok` example
- **THEN** it holds a property under the `any_input` subject key, and the property passes

#### Scenario: an undeclared outcome fails it {#verification/FR-016/S2}
- **WHEN** the action gains a validation whose refusal it does not declare
- **THEN** the derived property fails, naming its subject key, the outcome returned and the declared ones

### Requirement: `verification/FR-017` — draws come from the resource's declarations

A resource's rows and an action's inputs SHALL be drawn from its
attributes' types and constraints on `Ash.Generator`, never blank where
the attribute refuses blank, with identity values made unique when a row
is stored. An action's draws SHALL include the values its written examples
use.

#### Scenario: a drawn row keeps its types and constraints {#verification/FR-017/S1}
- **WHEN** rows are drawn for a resource with a required string and an atom constrained to `one_of`
- **THEN** every string is non-blank and every atom is one of the declared values

### Requirement: `verification/FR-018` — a resource's writes in any order keep its declared transitions

A sequence property SHALL run a drawn list of commands on the system and
on a model side by side, comparing each step's result with the model's and
checking an invariant after every step. A verified resource SHALL derive
one: its update and destroy actions without arguments as commands, the
transition table and policies as the model, and the stored row's state as
the invariant. A step flow's waits SHALL be expressible on the same runner.

#### Scenario: the registration's sequence holds {#verification/FR-018/S1}
- **WHEN** `DomainRegistration`'s sequence property runs
- **THEN** every drawn order of its writes returns the model's outcome at each step and leaves the stored status the model's

### Requirement: `verification/FR-019` — property runs follow one profile, and a failure prints a ready example

A property with no `max_runs:` of its own SHALL run the profile's count,
set by the product's `config :stream_data, max_runs:`: low for every push
gate, high on the nightly lane (`mix test.properties`). A `max_runs:`
literal with no comment on its line or the line above SHALL count against
a ceiling, and a count beyond it SHALL fail
`lagrange.engine.lint.max_runs`. A failing derived property SHALL print
the seed, the command that replays it and the shrunk draw as an `example`
block ready to paste into the companion.

#### Scenario: a new bare literal is counted {#verification/FR-019/S1}
- **WHEN** a test source holds one `max_runs:` literal with no comment and one under a reason comment
- **THEN** the lint counts only the first

#### Scenario: a printed example fails the same way {#verification/FR-019/S2}
- **WHEN** a derived property fails and its printed example is pasted into a companion
- **THEN** the companion compiles and that example fails with the same outcome

### Requirement: `verification/FR-029` — each generic renderer has one derived suite

`LagrangeWeb.Surface.Test` SHALL keep a registry of the generic renderers
that draw declarations: gate asks, run progress, role words, terminal
causes, refusals, action forms and walls. Each entry SHALL name a derived
suite, or SHALL give a reason why it has none. `completeness/1` SHALL
name every renderer with neither.

A derived suite SHALL generate its tests from the declarations its
renderer draws. Each test SHALL be keyed
`surface:<renderer>:<declaration>/<check>`. No derived test SHALL carry
the `:playwright` tag or start a browser.

#### Scenario: an uncovered renderer is named {#verification/FR-029/S1}
- **WHEN** the registry is read, then read again with an extra renderer that has no suite and no reason
- **THEN** every kind appears, every entry has a suite or a reason, and `completeness/1` passes the first and names the extra renderer in the second

#### Scenario: derived tests are keyed and browserless {#verification/FR-029/S2}
- **WHEN** the tests of every derived suite are read
- **THEN** each subject key starts `surface:`, none is tagged `:playwright`, and the gate suite holds renders, fields, refusals and answers tests for the AskPipeline review gate

### Requirement: `verification/FR-030` — every declared ask draws what it declares

For every declared gate ask, and for every ask the kit's generator draws,
the rendered gate SHALL contain:
- one field per input, with its label and its default;
- one option per choice option;
- one button per action, in declared order.

This SHALL hold when a `render` override draws the ask. A renderer that
leaves out an input, an option or an action SHALL fail the `fields`
check. The failure SHALL name the gate and the missing item.

#### Scenario: declared and generated asks draw their parts {#verification/FR-030/S1}
- **WHEN** each declared ask is checked, and asks are generated over inputs, choices and actions
- **THEN** each one renders, and its fields, options and buttons match its inputs, options and actions

#### Scenario: a dropped action is named {#verification/FR-030/S2}
- **WHEN** the review gate is checked with a renderer that drops its last action
- **THEN** the check fails, naming `review` and `discard`

### Requirement: `verification/FR-031` — every refusal reaches the person in their language

For each constrained input of a declared ask, the `refusals` check SHALL
draw a value that breaks the constraint and submit it through the
rendered form. This SHALL be done once in each locale the web app ships
(English and Russian). After the submit:
- the refusal's message SHALL be shown beside its field, in that locale;
- the gate SHALL stay open;
- the typed value SHALL still be in the field.

`untranslated/1,2` SHALL name every declared label that has no
translation in a locale, with its msgid and the key of its declaration.

#### Scenario: a refusal shows beside its field in each locale {#verification/FR-031/S1}
- **WHEN** the review gate is checked for refusals in `en` and in `ru`, then in `ru` with a renderer that drops the message
- **THEN** both locales pass, and the dropped message fails the check, naming the field

#### Scenario: an untranslated label is named {#verification/FR-031/S2}
- **WHEN** untranslated labels are listed for `ru`, then listed again with a probe declaration whose label has no translation
- **THEN** the first list is empty, and the second names the probe's msgid and declaration

### Requirement: `verification/FR-032` — pressing an action answers through that action

For every rendered action button, the `answers` check SHALL:
- start the declaring flow and park it at the gate;
- press the button through the page;
- find the gate decided with that action's name;
- find that the run followed the action's effect.

A button that submits another action's name SHALL fail the check, and
the failure SHALL name the declared action.

#### Scenario: skip_polish skips polish {#verification/FR-032/S1}
- **WHEN** `skip_polish` is pressed on the AskPipeline review gate
- **THEN** the decision's action is `skip_polish`, `polish` never runs, `hand_over` runs, and the `answers` check passes for every action

#### Scenario: a swapped button is named {#verification/FR-032/S2}
- **WHEN** the review gate is checked with a renderer whose `skip_polish` button submits `approve`
- **THEN** the check fails, naming `skip_polish`

### Requirement: `verification/FR-033` — a hand-written test is deleted only beside a derived one

A hand-written test that checks a derived behaviour SHALL carry that
check's derived key as its `subject` tag. The overlap registry SHALL
then report the key as held by both tests. A hand-written test SHALL be
deleted only when every behaviour it asserts carries a derived key held
by a derived test. A test asserting anything else SHALL stay. Untagged
hand-written tests SHALL remain reported as unkeyed.

#### Scenario: a keyed hand-written test is paired with the derived test {#verification/FR-033/S1}
- **WHEN** a hand-written module tags one test with the review gate's derived `fields` key and leaves another untagged
- **THEN** `Overlap.duplicates/1` lists the key with the derived suite and the hand-written module, and `Overlap.unkeyed/1` lists the untagged test

### Requirement: `verification/FR-035` — a composed flow is tested on its parent

An example on a flow MAY carry `steps`, an ordered list of `start`,
`signal`, `tick` and `answer`. The steps SHALL be driven through the
engine test kit, so the flow's child flows run through the engine. A
`signal` or `answer` MAY name a child step, and then reaches that step's
child run. The example's `outcome` SHALL be the run's final state.
`expect roles:` SHALL list roles that ran, in order.

A `steps` example whose outcome is not reached SHALL fail. The failure
SHALL name the example, its last step and the run's state.

#### Scenario: releasing the child completes the parent {#verification/FR-035/S1}
- **WHEN** an example on `Parent` starts it and signals its child's `release`
- **THEN** it passes with outcome `completed`, `child` and then `after_child` having run

#### Scenario: a parent left waiting is named {#verification/FR-035/S2}
- **WHEN** an example on `Parent` starts it and only ticks the clock, expecting `completed`
- **THEN** it fails, naming `never_released`, `tick` and the run's waiting state

### Requirement: `verification/FR-036` — each declared component state has a visual target

`AxonnWeb.Surface.Targets` SHALL list one target per gate presentation
(`as`) in each of the states `default`, `refused` and `preview`. Each
target SHALL render the generic renderer's markup for that state.

`Targets.lint/1` SHALL run the `design.lint` token rules over each
target's markup and SHALL name the target with each finding. The
reference parity grader SHALL run over the targets on one page, in its
existing tier. Whether a target looks right SHALL be judged by a person
or a model judge. No image comparison SHALL be an oracle.

#### Scenario: every presentation and state has a target {#verification/FR-036/S1}
- **WHEN** the gate targets are listed and rendered
- **THEN** each presentation has one target per state, each draws that presentation, and each refused target with fields shows a field message

#### Scenario: token rules run over the markup {#verification/FR-036/S2}
- **WHEN** every target is linted, then a probe target drawing a raw colour
- **THEN** the targets are clean, and the probe yields one finding naming it

### Requirement: `verification/FR-037` — each port has one conformance suite

`Lagrange.Ports.Conformance` SHALL list each port the engine binds with
`Binding.impl/1`, and each platform port (agent runs, design, hosting,
tools). Each conformance suite SHALL declare the port it checks, the adapter
it runs against and its tier, and the registry SHALL be read from those
declarations, not from a list of paths. For each port it SHALL record:
- a conformance suite against the fake, which runs on every push;
- a suite against the real adapter, in one of these places:
  - on every push, when it needs only Postgres;
  - in a tier `docs/agents/testing.md` names;
  - or nowhere, with a reason the port declares.

`missing/1` SHALL name each port with no entry. A port whose only declared
suites run against its fake SHALL be reported as having no real adapter
suite.

#### Scenario: every port has its suites {#verification/FR-037/S1}
- **WHEN** the registry is read against the ports bound in `apps/axonn/lib` and the platform ports
- **THEN** each has an entry, no fake suite carries an excluded tier's tag, and each live suite exists in a named tier or has a reason

#### Scenario: an unregistered port is named {#verification/FR-037/S2}
- **WHEN** `missing/1` is asked about `harness` and an unknown port
- **THEN** it names only the unknown port

#### Scenario: a fake declared as live is reported {#verification/FR-037/S3}
- **GIVEN** a port whose only declared suites run against its fake adapter, and no declared reason
- **WHEN** the registry is read
- **THEN** it reports the port as having no real adapter suite, naming the port and its fake suite

### Requirement: `verification/FR-059` — a base example is built when none is written

For an action of a verified resource with no companion example, the test kit
SHALL build a base `:ok` example:
- inputs generated from the action's arguments and accepted attributes;
- an actor that satisfies the action's policies;
- the resource's tenant.

The derived examples of `verification/FR-013` and `FR-014` SHALL start from
that base. A written companion example SHALL take precedence. An action whose
base cannot be built SHALL be reported by resource and action, with the
reason, in the run's summary.

#### Scenario: a resource with no companion gets derived examples {#verification/FR-059/S1}
- **GIVEN** a multitenant resource with one create action, one policy and no companion
- **WHEN** its domain's derived suite runs
- **THEN** a base example and an other-tenant example run for the action, and both pass

#### Scenario: a written companion wins {#verification/FR-059/S2}
- **GIVEN** an action with a companion `:ok` example
- **WHEN** the derived suite runs
- **THEN** the derived examples start from the companion's inputs, not generated ones

#### Scenario: an unbuildable base is named {#verification/FR-059/S3}
- **GIVEN** an action whose argument has a type with no generator
- **WHEN** the derived suite runs
- **THEN** the summary names the resource, the action and the argument, and the run does not fail on it

### Requirement: `verification/FR-062` — a journey act runs in a browser only when it needs one, and every client hook keeps one browser act

Each journey verb SHALL declare whether it needs a browser: a client hook,
an event only a browser produces, a canvas pointer, a frame or a measured
layout. An act whose verb needs no browser SHALL run through LiveView's
test client. A browser journey SHALL hold only acts that need a browser,
and SHALL start from a declared state rather than replay acts that do not.
A `precommit` step SHALL fail on a browser journey with no act that needs a
browser, and on a client hook the web app registers that no browser act
exercises. The number of browser acts SHALL only fall.

#### Scenario: a journey with no browser need runs without one {#verification/FR-062/S1}
- **GIVEN** a journey declared for the browser whose acts are a visit, a form submit and a text assertion
- **WHEN** `precommit` runs
- **THEN** it fails naming the journey and that no act needs a browser

#### Scenario: a hook without a browser act is refused {#verification/FR-062/S2}
- **GIVEN** a client hook the web app registers and no browser act that exercises it
- **WHEN** `precommit` runs
- **THEN** it fails naming the hook

#### Scenario: a demoted act proves the same outcome {#verification/FR-062/S3}
- **GIVEN** an act moved from a browser journey to the LiveView test client
- **WHEN** the product code behind it is broken so the act's outcome no longer holds
- **THEN** the LiveView journey fails on that act, as the browser journey did

### Requirement: `verification/FR-063` — a browser journey waits on an event, never on a host-side loop

A browser journey SHALL wait for a page condition through a wait the page
resolves itself (an observer of the page's changes, or the browser
driver's own waiting assertion) or for a server state through an event the
server emits. It SHALL NOT re-evaluate the page or the server in a loop on
the test host. A `precommit` step SHALL fail on a host-side polling loop in
a journey file or its support.

#### Scenario: a page wait resolves from the page {#verification/FR-063/S1}
- **GIVEN** an act that waits for an overlay to show a value
- **WHEN** the overlay changes after 300 ms
- **THEN** the wait returns once, with no browser evaluation issued from the host between the start and the change

#### Scenario: a host-side loop is refused {#verification/FR-063/S2}
- **GIVEN** a journey support file with a recursive wait on a monotonic deadline
- **WHEN** `precommit` runs
- **THEN** it fails naming the file, the line and the page wait to use
