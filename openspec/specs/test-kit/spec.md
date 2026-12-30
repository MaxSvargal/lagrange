# test-kit Specification

## Purpose
What a test is built from: the kit's surface, case templates, fixtures, the database case and generated-app tests.

## Requirements

### Requirement: `testing/FR-024` — a test names its context instead of building it

A test case module SHALL accept the tags `given:` and `signed_in:`.
- `given:` SHALL put each named record into the test context, building each
  one's dependencies first. A record named twice SHALL be built once.
- `signed_in:` SHALL give the test a `conn` signed in as the named role, in the
  context's tenant.

An unknown name SHALL fail the test at setup, naming the known ones.

#### Scenario: a project brings its tenant and scope {#testing/FR-024/S1}
- **WHEN** a test is tagged `given: [:project]`
- **THEN** its context holds a tenant, a scope and a project of that tenant

#### Scenario: a signed-in member {#testing/FR-024/S2}
- **WHEN** a test is tagged `signed_in: :member`
- **THEN** its `conn` is authenticated as a member of the context's tenant

#### Scenario: an unknown name is refused {#testing/FR-024/S3}
- **WHEN** a test is tagged `given: [:projekt]`
- **THEN** setup fails, naming `:projekt` and the known names

### Requirement: `testing/FR-025` — configuration is overridden per test, not per node

When the test kit is compiled in, the configuration readers SHALL return a
value a test set with `with_config/2` before the application environment. The
override SHALL be visible to every process whose `$callers` include the test
process, and invisible to every other test. Set in an `async: false` test, it
SHALL also be visible to the processes the application started, as the
sandbox's shared mode lends that test its connection.

#### Scenario: two async tests see their own values {#testing/FR-025/S1}
- **GIVEN** two async tests that set the same key to different values
- **WHEN** each reads the key from a `Task` it started
- **THEN** each reads its own value

#### Scenario: a sync test's value reaches the application's processes {#testing/FR-025/S3}
- **GIVEN** an `async: false` test that sets a key
- **WHEN** a process the test did not start reads the key
- **THEN** it reads the test's value

#### Scenario: no override outside tests {#testing/FR-025/S2}
- **WHEN** the platform is compiled for `:prod`
- **THEN** the configuration readers contain no override lookup

### Requirement: `testing/FR-044` — a rule over a capture's result is tested over a recorded fixture that names the inputs that made it

A test whose subject is a rule over a capture's result (which scripts are
kept or dropped, which roles are assigned, which lifecycle transition
follows) SHALL read a committed capture fixture and SHALL start no browser
and reach no network. Each fixture SHALL record a digest of the inputs that
produced it. When the digest of the current inputs differs, a test SHALL
fail naming the fixture and the task that records it again. Recording SHALL
capture from a loopback site with scripted agent replies: it SHALL make no
model call and reach no host outside the machine, and no gate SHALL run it.
Each capture family SHALL keep one end-to-end capture test on a tier that
runs a real browser.

#### Scenario: rules run without a browser {#testing/FR-044/S1}
- **GIVEN** the committed fixture and a process that refuses to start a browser or open a socket
- **WHEN** the script retention, drop and role tests run
- **THEN** they pass

#### Scenario: a stale fixture names its task {#testing/FR-044/S2}
- **GIVEN** a one-byte change to the capture script
- **WHEN** the fixture check runs
- **THEN** it fails naming the fixture and the record task

#### Scenario: recording needs no model and no internet {#testing/FR-044/S3}
- **GIVEN** a model client that raises on any call and an egress guard that refuses every non-loopback host
- **WHEN** the record task runs
- **THEN** it writes the fixture, whose digest matches the current inputs, and the fixture check passes

### Requirement: `testing/FR-035` — an environment generator gets a stack whatever ran before it

When a test asks the hosting generator for an environment without naming a
stack, and the test has registered no stack, the generator SHALL register
the plain fake mechanism for that test alone and use its stack. A stack a
test registers SHALL reach only the processes that test owns. When the test
has registered more than one stack and names none, the generator SHALL fail
naming the stacks and the option that picks one.

#### Scenario: first in a fresh run {#testing/FR-035/S1}
- **GIVEN** a run whose first test asks the generator for an environment and registers nothing
- **WHEN** the test runs
- **THEN** it gets an environment, and the registry outside the test still answers `:no_registered_stack`

#### Scenario: registration does not leak {#testing/FR-035/S2}
- **GIVEN** a test that registers a healing mechanism, and a second test running beside it that registers none
- **WHEN** both ask for their registered stacks
- **THEN** the first sees its mechanism and the second sees none

#### Scenario: an ambiguous registry is named {#testing/FR-035/S3}
- **GIVEN** a test that registered two stacks and names none
- **WHEN** it asks the generator for an environment
- **THEN** it fails naming both stacks and the `target_stack:` option

### Requirement: `testing/FR-030` — a product's data case is a declaration of its repo and kept tables

The sandbox checkout, the two-connection mode and its truncate sweep, the
idle-database count and the shares claim SHALL be one framework data case.
A product's data case SHALL declare only its repo, the tables the sweep
keeps, and any helpers of its own. The framework's own suites SHALL use the
same core. The core SHALL compile and run inside its package alone and
SHALL name no product module.

#### Scenario: the product's case is a declaration {#testing/FR-030/S1}
- **WHEN** the builder's data case is read
- **THEN** it uses the framework core, names its repo and its kept tables, and holds no sandbox, sweep or drain logic of its own

#### Scenario: one core under the product and the framework {#testing/FR-030/S2}
- **WHEN** the data cases of the builder, the platform package and the engine package are resolved
- **THEN** each uses the same core module, and the core's closure holds no file under `apps/`

#### Scenario: kept tables survive the sweep {#testing/FR-030/S3}
- **GIVEN** a two-connection module whose product keeps `design_skills`
- **WHEN** a test writes a row to `design_skills` and to another table, and the sweep runs
- **THEN** the `design_skills` row is still there and the other row is gone

### Requirement: `testing/FR-045` — a test fires a view's timed redraw by its public message, and no test helper reads a view's state or traces its messages

A view that redraws on a timer SHALL schedule the redraw through one
scheduler. In every build the scheduler SHALL deliver the message after the
delay. A test MAY set the scheduler to manual for its own processes; then
the message SHALL be held until the test fires it, and firing SHALL deliver
the same message the timer would have delivered. A `:prod` build SHALL hold
no manual mode. Web test support SHALL NOT read a view process's state or
trace its messages, and a `precommit` step SHALL fail on a new call that
does, naming the file and line.

#### Scenario: a held redraw fires on request {#testing/FR-045/S1}
- **GIVEN** a test that sets the scheduler to manual and mounts the studio
- **WHEN** an event arrives that schedules the request-plan redraw
- **THEN** the rendered view does not show the redraw until the test fires it, and shows it after

#### Scenario: a person's view still redraws on time {#testing/FR-045/S2}
- **GIVEN** a test that leaves the scheduler as it is
- **WHEN** the same event arrives
- **THEN** the redraw is rendered after the view's configured delay without any call from the test

#### Scenario: one event costs one row, for any turn {#testing/FR-045/S3}
- **GIVEN** generated sequences of transcript events of any length, delivered to a mounted view under the manual scheduler
- **WHEN** each event is followed by one fired redraw
- **THEN** the rendered row count grows by at most one per event

#### Scenario: no helper reaches inside a view {#testing/FR-045/S4}
- **GIVEN** a web test support file with a new `:sys.get_state` call on a view pid
- **WHEN** `precommit` runs
- **THEN** it fails naming the file and the line

### Requirement: `testing/FR-046` — a screen test seeds the state it renders and does not walk the actions that lead to it

A test whose subject is how a screen renders a record in a given state
SHALL write that state directly through a seed builder, without running the
actions that lead to it. Each transition SHALL be tested once, in its
resource's tests. A seed builder SHALL produce only states the resource can
reach through its actions.

#### Scenario: a screen renders a seeded state {#testing/FR-046/S1}
- **GIVEN** a capture seeded directly in the adapting state with one page and one snapshot
- **WHEN** the capture screen is mounted
- **THEN** it renders the adapting state's actions, and no capture action ran in the test

#### Scenario: a seeded state is reachable {#testing/FR-046/S2}
- **GIVEN** each state a capture seed builder can produce
- **WHEN** the same state is reached through the capture's actions from a new capture
- **THEN** the two records agree on state and on every attribute the screen reads

### Requirement: `testing/FR-036` — a second product uses the Examples, Surface and Journey kits without copying them

The Examples, Surface and Journey kits SHALL be compiled from packages, and
no module in them SHALL name a module of an app under `apps/`. What a kit
needs from a product (its endpoint, its Gettext backend, how a test signs
in, how a tenant is made) SHALL be an option the product passes once. A
missing option SHALL fail when the case module compiles, naming the option.

#### Scenario: a package suite runs the kits against a fixture product {#testing/FR-036/S1}
- **GIVEN** a fixture product in a package's test support with one resource, one pipeline and one LiveView
- **WHEN** its suite runs the Examples kit, a surface suite and a journey
- **THEN** each passes, and the package's compile closure holds no module under `apps/`

#### Scenario: a kit's closure names no app {#testing/FR-036/S2}
- **WHEN** the kits' modules' references are read from the compiled beams
- **THEN** none names a module whose source is under `apps/`

#### Scenario: a missing option is named {#testing/FR-036/S3}
- **WHEN** a case module uses the journey kit without `endpoint:`
- **THEN** it fails to compile naming `endpoint:`

### Requirement: `testing/FR-037` — a test of a generated app uses one harness

A test that materializes and runs a generated app SHALL use one harness,
taking the blueprint and the features as options. The harness SHALL start
the generated app under the calling test's owner and stop it when the test
ends. No test file SHALL hold its own copy of the materializing code.

#### Scenario: a blueprint with a feature {#testing/FR-037/S1}
- **GIVEN** a test that uses the harness with `blueprint: :liveview, features: [:payments]`
- **WHEN** it runs
- **THEN** the generated app answers its health route, and after the test no process it started is alive

#### Scenario: no copies {#testing/FR-037/S2}
- **WHEN** the test trees are listed for files that define the materializing functions
- **THEN** only the harness defines them

### Requirement: `testing/FR-019` — the test server is tuned for tests and kept in memory

A suite whose database the test kit starts SHALL get a Postgres with
`fsync`, `synchronous_commit` and `full_page_writes` off and its data
directory on a tmpfs. A run against a hand-set `AXONN_DB_HOST` or
`DATABASE_URL` SHALL use that server unchanged.

#### Scenario: a test sees the tuned settings {#testing/FR-019/S1}
- **WHEN** a database test runs under `mix test` with no `AXONN_DB_HOST` set
- **THEN** `SHOW fsync`, `SHOW synchronous_commit` and `SHOW full_page_writes` each answer `off`

#### Scenario: the server keeps nothing on disk {#testing/FR-019/S2}
- **WHEN** the test server's container is described
- **THEN** its data directory is a tmpfs mount and it has no volume

### Requirement: `testing/FR-020` — one server per machine, one database per run

Test runs on one machine SHALL share one server and SHALL each get their own
database, cloned from a template database. The template is keyed by the
digest of the migrations and the role definitions. A run SHALL build a
template only when none exists for its digest. A run's database SHALL be
dropped when the run ends, and a database whose run is gone SHALL be dropped
by a later run. `AXONN_TEST_FRESH_SERVER=1` SHALL give a run a server of its
own.

#### Scenario: two runs at once share a server, not a database {#testing/FR-020/S1}
- **WHEN** two `mix test` runs of one database test start at the same time
- **THEN** both report the same server address and different `current_database()` names, and both pass

#### Scenario: a run's database is gone when it ends {#testing/FR-020/S2}
- **WHEN** a run that reported its database name has exited
- **THEN** no database of that name exists on the shared server

#### Scenario: a second run clones instead of migrating {#testing/FR-020/S3}
- **WHEN** a run starts on a server that already holds the template for its digest
- **THEN** it runs no migration, and the template keeps the object id it had before the run

#### Scenario: changed migrations get their own template {#testing/FR-020/S4}
- **WHEN** two worktrees' migrations or role definitions differ
- **THEN** their template names differ, and neither run clones the other's

### Requirement: `testing/FR-021` — a database case that runs no query is reported

At the end of a run, each module using a database case whose tests ran no
query on any repo SHALL be named. Each app's count of such modules SHALL have
a ceiling, `idle_db` in `test.ceiling`, that only goes down. A full run over
the ceiling SHALL fail.

#### Scenario: an idle database case is named {#testing/FR-021/S1}
- **WHEN** a run holds one database-case module that queries and one that does not
- **THEN** the run's report names only the one that does not

#### Scenario: an app over its idle ceiling is refused {#testing/FR-021/S2}
- **WHEN** an app's recorded idle modules outnumber its `idle_db` ceiling
- **THEN** the product-tests check fails, naming the modules, the count and the ceiling

### Requirement: `testing/FR-060` — the test pool is sized from max_cases plus a reserve

A test repo's pool SHALL hold the run's `max_cases` plus a fixed reserve of
connections. `max_cases` is the run's `--max-cases`, else `AXONN_MAX_CASES`,
else `schedulers * 2`. `AXONN_TEST_POOL_SIZE` SHALL override the derived
size.

#### Scenario: the pool follows --max-cases {#testing/FR-060/S1}
- **WHEN** the pool size is derived for a `mix test --max-cases 6` run with no `AXONN_TEST_POOL_SIZE`
- **THEN** it is 6 plus the reserve, and with no `--max-cases` it is `AXONN_MAX_CASES` plus the reserve, else `schedulers * 2` plus the reserve

#### Scenario: the environment overrides the derivation {#testing/FR-060/S2}
- **WHEN** `AXONN_TEST_POOL_SIZE` is `7`
- **THEN** the pool size is 7, whatever `--max-cases` says

#### Scenario: the running repo uses the derived size {#testing/FR-060/S3}
- **WHEN** a test reads `Axonn.Repo.config()[:pool_size]`
- **THEN** it equals the derived size for that run

### Requirement: `testing/FR-061` — a database case takes its connection on its first query

A database case SHALL register its sandbox owner without checking out a
connection. The connection SHALL be checked out, inside the sandbox
transaction, when the first query reaches the owner. Until then, the test
SHALL hold no connection. Every way a process reaches a test's owner SHALL
keep working: the test pid, `$callers`, `allow/3` and, in a sync test,
shared mode.

#### Scenario: a test that never queries holds no connection {#testing/FR-061/S1}
- **WHEN** a database case that has run no query reads the repo pool's metrics
- **THEN** every connection of the pool is ready

#### Scenario: a sync test shares its owner before its first query {#testing/FR-061/S2}
- **WHEN** a sync database case's first query comes from a process with no `$callers`, and the test then queries
- **THEN** both see the same transaction id

#### Scenario: an allowed process reaches the owner before its first query {#testing/FR-061/S3}
- **WHEN** an async database case allows a bare process, and that process queries before the test does
- **THEN** the process and the test see the same transaction id

### Requirement: `testing/FR-062` — a run reports waits for a connection

After the suite, a run SHALL print one line per test repo in which any test
waited 500 ms or more for a connection or any checkout was dropped. The line
SHALL give the pool size, its `max_cases` and reserve, the number of tests
that waited, the longest wait, and the number of dropped checkouts. A run in
which nothing waited SHALL print no such line. The repeat check SHALL carry
each seed's pool line into its progress and into the tests it reports as
differing between seeds.

#### Scenario: a starved run names its pool {#testing/FR-062/S1}
- **WHEN** a run of four async tests that each hold a connection for 600 ms runs with `AXONN_TEST_POOL_SIZE=1` and `--max-cases 4`
- **THEN** its output has a `pool Axonn.Repo: 1 connections` line naming at least one test that waited and a longest wait of at least 500 ms

#### Scenario: a quiet run prints nothing {#testing/FR-062/S2}
- **WHEN** a run of one test that queries once runs with the derived pool
- **THEN** its output has no `pool Axonn.Repo:` line

#### Scenario: the repeat check carries the pool line {#testing/FR-062/S3}
- **WHEN** a seed's output holds a pool line and a test failed in that seed only
- **THEN** the differing test is reported with that pool line

### Requirement: `testing/FR-055` — the test kit's public surface is one declared list, each entry with its practice, its doc and an example that runs

The framework's test kit SHALL be one test-only package that a project
outside the umbrella can depend on. The package SHALL declare its public
surface as one list. Each entry SHALL name:
- its module and function, or its tag;
- the practice it serves;
- the hygiene rules it replaces;
- its example test.

Each entry SHALL have a doc and an example test. The examples SHALL run
async in the package's own suite, from the package alone, and SHALL name
no product module.

The check SHALL read the hygiene rules from the rule set the project's gate
configuration names, every rule of it, and from no other source.

A hygiene rule SHALL be on the surface when its replacement names an entry
(a tag with a value names it by the tag's name) or when an entry lists the
rule among those it replaces. A rule that declares itself not kit-facing
SHALL be exempt.

The `package_surface` step SHALL fail on:
- an entry without a doc or an example;
- a hygiene rule that is neither on the surface nor declared not
  kit-facing;
- a line a diff adds to a product test that calls a kit module that is not
  on the surface.

#### Scenario: the surface lists each entry with its practice and example {#testing/FR-055/S1}
- **WHEN** the kit's surface is listed
- **THEN** it holds the data case, the conn case, `with_config/2`, `with_env/1`, the clock's `freeze/1` and `advance/1`, `assert_event/2` and `refute_event/2`, `stub_port/2` and `expect_port/3`, `seed!/3`, the quarantine tag and `start/1`, each with a practice anchor, the hygiene rules it replaces and an example path that exists

#### Scenario: an undocumented entry fails {#testing/FR-055/S2}
- **GIVEN** a surface entry whose function has no doc, and another whose example file is missing
- **WHEN** the `package_surface` step runs
- **THEN** it fails naming both entries and what each lacks

#### Scenario: every hygiene rule points at the kit {#testing/FR-055/S3}
- **GIVEN** a hygiene rule whose replacement names a function not on the surface
- **WHEN** the `package_surface` step runs
- **THEN** it fails naming the rule and the function

#### Scenario: the examples run alone and async {#testing/FR-055/S4}
- **WHEN** the kit package's suite runs from its own directory
- **THEN** every example passes, every example module is `async: true`, and no example's closure holds a file under `apps/` or `packages/`

#### Scenario: an off-surface kit call in a product test is reported {#testing/FR-055/S5}
- **GIVEN** a diff that adds a call to an internal kit module to a test under `apps/axonn/test`
- **WHEN** the `package_surface` step runs
- **THEN** it fails naming the file, the line and the surface entry to use

#### Scenario: the check reads the configured rule set, every rule of it {#testing/FR-055/S6}
- **GIVEN** a project whose gate configuration names a rule set of three rules, one with a replacement written as a sigil, and another file in a package `lib` tree with the same base name and no rules
- **WHEN** the `package_surface` step runs with a surface that names none of the three
- **THEN** it fails naming all three rules, and names the configured rule set as their source

#### Scenario: an entry that replaces a rule puts it on the surface {#testing/FR-055/S7}
- **GIVEN** a rule whose replacement is prose naming no entry, and a surface entry that lists the rule among those it replaces
- **WHEN** the `package_surface` step runs
- **THEN** the rule passes, and the same rule fails once the entry no longer lists it

#### Scenario: a valued tag and a rule that is not kit-facing pass {#testing/FR-055/S8}
- **GIVEN** a rule whose replacement is `@tag tmp_dir: <value>` with a `tmp_dir` tag on the surface that replaces no rule, and a rule declared not kit-facing whose replacement names no entry
- **WHEN** the `package_surface` step runs
- **THEN** both pass, and the second fails once its declaration is removed

### Requirement: `testing/FR-056` — a product reaches the kit through the readers its runtime already has, and a `:prod` build carries none of it

A product SHALL use the kit by declaring only its own repo, endpoint, kept
tables and ports. A product's config, environment, time and port lookups
SHALL go through readers in the runtime package it already depends on. A
reader SHALL consult the test's overlay only when the product's test
configuration turns that on at compile time. Otherwise a reader SHALL be
the plain call it replaces.

A port fake SHALL be checked against the port's behaviour when it is
bound. An expected call count SHALL be verified when the test ends.

The builder's existing kit callers SHALL resolve to the package without
changing their `use` or `import` lines, and no copy of a moved helper SHALL
remain.

#### Scenario: a second product uses every entry async {#testing/FR-056/S1}
- **GIVEN** a fixture product with its own repo, endpoint, one port and a scheduled job, depending on the kit and on `axonn_app`
- **WHEN** its suite, which uses every surface entry with `async: true`, runs twice in a row
- **THEN** both runs pass, and no test in it writes the node's config, environment or clock

#### Scenario: an expectation is verified at exit {#testing/FR-056/S2}
- **GIVEN** a test that calls `expect_port(:mailer, fun, 2)` and calls the port once
- **WHEN** the test ends
- **THEN** it fails naming the port, the expected count and the actual count

#### Scenario: a fake that breaks the behaviour is refused when bound {#testing/FR-056/S3}
- **GIVEN** a fake module missing one callback of the port's behaviour
- **WHEN** a test binds it with `stub_port/2`
- **THEN** the bind raises naming the missing callback

#### Scenario: no overlay in production {#testing/FR-056/S4}
- **WHEN** `axonn_app` and the umbrella are compiled for `:prod`
- **THEN** no reader module references the kit or an overlay lookup, and each reader's compiled body is the plain call it replaces

#### Scenario: the builder's callers moved with no copy left {#testing/FR-056/S5}
- **WHEN** the builder's and the packages' test support are searched for a module the kit defines
- **THEN** none is defined there, and every `use Axonn.DataCase` and `with_config/2` caller compiles against the kit

### Requirement: `testing/FR-063` — the test kit starts a suite's database

`LagrangeTestKit.start/1` SHALL take the suite's repos and its migration paths
and, when no `DATABASE_URL` or `AXONN_DB_HOST` names a server, SHALL start or
reuse the shared test server, give the run its own database and point each
repo at it before the first test. A framework package, an umbrella app and a
generated app SHALL each start their database this way, from their own test
helper. No package's `mix.exs` SHALL reach into an umbrella app to get a
database. With no server named and no Docker on the machine, the run SHALL
stop before any test with one line naming what to install or set.

#### Scenario: a package suite gets its database from the kit {#testing/FR-063/S1}
- **WHEN** a framework package's test helper is read
- **THEN** it starts through `LagrangeTestKit.start/1` with its repos and migration paths
- **AND** its `mix.exs` names no path under `apps/`

#### Scenario: a suite runs with the developer server stopped {#testing/FR-063/S2}
- **WHEN** a framework package's suite starts with no `DATABASE_URL` or `AXONN_DB_HOST` set and nothing listening on the developer port
- **THEN** its repos point at a database on the shared test server, named for this run

#### Scenario: a named server is used as it is {#testing/FR-063/S3}
- **WHEN** a suite starts with `DATABASE_URL` set
- **THEN** the kit starts no container, and the repos point at that URL

#### Scenario: no Docker and no server stops the run in one line {#testing/FR-063/S4}
- **WHEN** the kit provisions with no server named and no `docker` on `PATH`
- **THEN** the run stops before any test, and the message names Docker and `DATABASE_URL`

### Requirement: `testing/FR-054` — a generated app's new tests get the same rules as advice that never fails the person's build

The platform SHALL read a generated app's test files with the same
matchers as `testing/FR-053`, from one module both read. When the Coder
agent runs a generated app's tests, through its test tool or the proof's
test check, the answer SHALL list each hygiene finding on a test line the
Coder's own diff added, with its replacing helper. Each finding SHALL be
recorded on the run.

No hygiene finding SHALL change the outcome of a tool call, a proof check,
a build or a deploy. A test line the Coder did not add SHALL produce no
finding.

A generated app SHALL carry a task that prints the same findings and exits
with success.

#### Scenario: the Coder sees what to use instead {#testing/FR-054/S1}
- **GIVEN** a generated app whose Coder diff adds a test with `Process.sleep(200)` and `Application.put_env(:my_app, :mode, :x)`
- **WHEN** the scripted Coder calls the test tool
- **THEN** the answer lists both lines with `sleep` and `put_env` and the replacing helpers, after the test results

#### Scenario: a finding never fails the proof {#testing/FR-054/S2}
- **GIVEN** the app above, whose tests pass
- **WHEN** the proof's test check runs
- **THEN** the check passes, and the run records the two findings

#### Scenario: lines the Coder did not add are left alone {#testing/FR-054/S3}
- **GIVEN** a generated app whose existing tests hold a `Code.require_file` line, and a Coder diff that adds no test line
- **WHEN** the test tool runs
- **THEN** the answer lists no hygiene finding

#### Scenario: one matcher module, two readers {#testing/FR-054/S4}
- **WHEN** the `ops` rule set and the platform's test answer are resolved
- **THEN** both read the rows of `LagrangeGen.TestHygiene`, and `mix lagrange_gen.check_tests` in a generated app prints the findings and exits 0

### Requirement: `testing/FR-057` — a new generated app's test tree starts on the framework's test kit

A new generated app's test tree SHALL hold:
- a data case and a conn case that declare only the app's repo and
  endpoint on the framework's test kit;
- test support compiled with the app's test build;
- a test helper that starts the kit with the app's repos and loads no
  file.

The app's test configuration SHALL turn on the runtime readers' test
overlay. The kit SHALL be a test-only dependency. A new app's suite SHALL
run async by default and SHALL pass twice in a row.

#### Scenario: the helper loads nothing {#testing/FR-057/S1}
- **WHEN** a new app is generated
- **THEN** its `test/test_helper.exs` calls `LagrangeTestKit.start/1` with its repo and holds no `Code.require_file`, and `test/support` is in its `elixirc_paths(:test)`

#### Scenario: the cases are declarations {#testing/FR-057/S2}
- **WHEN** a new app's `test/support/data_case.ex` and `conn_case.ex` are read
- **THEN** each is a `use` of the kit's case naming the app's repo or endpoint, with no sandbox, owner or `on_exit` logic of its own

#### Scenario: the readers and the dependency are wired {#testing/FR-057/S3}
- **WHEN** a new app's `mix.exs` and `config/test.exs` are read
- **THEN** `axonn_test_kit` is a dependency `only: :test`, and `config :axonn_app, test_kit: true` is set

#### Scenario: the generated suite runs async and repeatable {#testing/FR-057/S4}
- **GIVEN** an app generated with an entity, a relation, a page, an operation, accounts and subscriptions, built offline from the run's dependency cache
- **WHEN** its suite runs twice
- **THEN** both runs pass, every generated test module is `async: true`, and no test starts a shared-mode sandbox owner

### Requirement: `testing/FR-058` — every generator writes its test in the kit's forms, and an upgrade never rewrites a test the app owns

Each test a generator writes SHALL:
- use the app's kit case;
- be async;
- seed rows through the kit's seed function;
- test a page without a browser;
- set config, environment, time and ports only through the kit.

Each such test SHALL produce no finding under the hygiene rule set. The
code a generator writes SHALL read time, config, environment and ports
through the runtime readers.

The generated app's guide and the generators' usage rules SHALL name each
testing practice and the kit entry for it.

An upgrade SHALL add the kit's support, dependency, configuration and
start call where they are missing. It SHALL keep loading any script helper
the app still has. It SHALL NOT change a test file.

#### Scenario: each generator's test is clean {#testing/FR-058/S1}
- **WHEN** every generator writes its test into a fixture app
- **THEN** each written test uses the app's case with `async: true`, and the hygiene rule set reports no finding over the app's `test/` tree

#### Scenario: rows are seeded, not created by action {#testing/FR-058/S2}
- **WHEN** the tests the entity, view, list, record-page and operation generators write are read
- **THEN** each row they set up comes from `seed!/3`, and none calls a create action to set up state

#### Scenario: generated code reads time through the reader {#testing/FR-058/S3}
- **WHEN** the code the generators write and `LagrangeApp.Probe` are searched for direct wall-clock reads
- **THEN** none is found, and each reads `LagrangeApp.Clock.now/0`

#### Scenario: the guides name the practices {#testing/FR-058/S4}
- **WHEN** a generated app's `AGENTS.md` and `lagrange_gen`'s usage rules are rendered
- **THEN** each has a "Tests" section naming each practice of `docs/agents/testing-practices.md` with its kit entry, in the same order

#### Scenario: an upgrade leaves the app's tests alone {#testing/FR-058/S5}
- **GIVEN** an app generated before this change, with `test/support/samples.exs`, a hand-edited operation test and a test the person wrote
- **WHEN** `mix lagrange_gen.upgrade` runs and the suite runs
- **THEN** no file under `test/` other than `test_helper.exs` and new `test/support/*.ex` files changed, `samples.exs` still loads, and the suite passes as before

### Requirement: `testing/FR-069` — every product case template is built on the kit's case and honours its declared share claims

Each product case template SHALL be built on the test kit's matching case:
its data case, its conn case, and the web and admin conn cases. Each SHALL
add only that product's ports, context and sign-in. Every case template
SHALL claim the shares a module declares before the module's first test,
as `testing/FR-027` requires of the kit's own cases.

#### Scenario: a web module's share claim is held {#testing/FR-069/S1}
- **GIVEN** a resource of capacity 1, and a web conn-case module that claims it
- **WHEN** a data-case module claiming the same resource starts while the web module's tests run
- **THEN** the data-case module starts only after the web module has ended

#### Scenario: an admin module's share claim is held {#testing/FR-069/S2}
- **GIVEN** a resource of capacity 1, and an admin conn-case module that claims it
- **WHEN** another module claiming it starts while the admin module's tests run
- **THEN** it starts only after the admin module has ended

### Requirement: `testing/FR-070` — a test-support module is defined once across a product's test trees, and support is compiled, not loaded by path

Test support SHALL be compiled with its test tree. A support script SHALL
NOT be loaded into a test by path, except a fixture that is the test's
input. A module name SHALL be defined at most once across the test trees
whose support one test build compiles together. A second definition SHALL
fail compilation of the test build, naming both files.

#### Scenario: a duplicated support module fails the build {#testing/FR-070/S1}
- **GIVEN** a support module defined in the core app's test support
- **WHEN** a web test support file defines a module with the same name
- **THEN** compiling the web test build fails, naming both files

#### Scenario: a promoted support script is compiled {#testing/FR-070/S2}
- **WHEN** a promoted test reaches a helper in its change's support directory
- **THEN** the helper is a compiled module, and the test file holds no `Code.require_file` line for it

### Requirement: `testing/FR-071` — the kit's seeded rows do not collide on unique attributes

The test kit's seed helper SHALL give each seeded row a value of its own for
each required attribute that an identity covers, unless the test passes
that value. Two seeds of one resource in one test, or in two concurrent
tests, SHALL both succeed.

#### Scenario: two seeds of a resource with a unique required name both succeed {#testing/FR-071/S1}
- **GIVEN** a resource with a required string attribute covered by an identity
- **WHEN** a test seeds two rows of it without passing that attribute
- **THEN** both rows are written, with different values for the attribute

#### Scenario: a value the test passes is kept {#testing/FR-071/S2}
- **WHEN** a test seeds a row passing the attribute's value
- **THEN** the row holds exactly that value

### Requirement: `testing/FR-075` — a product test reaches package runtime only through the kit

A product app's test SHALL drive work that a framework package owns only
through that package's test kit or its public API. Package-owned runtime
is:
- an Oban queue that a package's worker declares;
- a package's Oban worker, named in a drain, enqueue assertion or
  `perform_job`;
- a process module a package defines (a GenServer, Supervisor or
  Registry), named directly.

The product app's own workers and queues are not package-owned.

Reaches in product test trees SHALL be counted per file and line, and the
count SHALL have a ceiling that only goes down (`testing/FR-059`). Each
reported reach SHALL name the queue, worker or module, the package that
defines it and the kit call to use instead. A file listed with a stated
reason is not counted.

#### Scenario: a new reach into package runtime is reported {#testing/FR-075/S1}
- **WHEN** a product test file adds a drain of a queue that only a package's worker declares
- **THEN** precommit reports the reach count above its ceiling, naming the file and line, the queue, the package and the kit call to use instead

#### Scenario: the product's own worker is not a reach {#testing/FR-075/S2}
- **WHEN** a product test calls `perform_job` on a worker the product app defines
- **THEN** the reach count does not change

#### Scenario: a call through the kit is not a reach {#testing/FR-075/S3}
- **WHEN** a product test settles a run through the engine test kit and a package's jobs through the platform test kit
- **THEN** the reach count does not change

### Requirement: `testing/FR-077` — a product write action has a test caller

Every code-interface function of a product domain whose action creates,
updates, destroys or runs a generic action SHALL be called by at least
one test. The functions SHALL be read from the domains' code interfaces,
not from source text. Uncalled functions SHALL be counted, and the count
SHALL have a ceiling that only goes down (`testing/FR-059`). Each one SHALL
be reported with its domain, function and action.

#### Scenario: a new uncalled write action is reported {#testing/FR-077/S1}
- **WHEN** a product domain gains a code-interface function for a create action and no test calls it
- **THEN** precommit reports the untested-actions count above its ceiling, naming the domain, the function and the action

#### Scenario: a read interface is not counted {#testing/FR-077/S2}
- **WHEN** a product domain gains a code-interface function for a read action and no test calls it
- **THEN** the untested-actions count does not change

### Requirement: `testing/FR-042` — a generated app in a test builds offline from a run-scoped dependency cache, and a product user's build never does

A gate run SHALL fetch and compile a generated app's dependencies once,
into a cache keyed on the hash of the generated lockfile. Every generated
app a test builds SHALL take its dependencies from that cache, with hex in
offline mode, and SHALL make no request to a package registry. When the
lockfile's hash changes, the next run SHALL build a new cache; a cache whose
key does not match SHALL never be used. The cache SHALL exist only in the
test harness, and a project a product user generates, builds or deploys
SHALL still reach the registry whenever it needs to: hex's offline mode
appears in a product path only as a first attempt that falls back to the
same fetch online (`sandbox/FR-290`). Exactly one test, on a tier that may
reach the internet, SHALL fetch a generated app's dependencies from the
registry.

#### Scenario: no registry request from a test-generated app {#testing/FR-042/S1}
- **GIVEN** a filled cache and a registry host that refuses every connection
- **WHEN** a test builds a generated app and runs its suite
- **THEN** the build and the suite pass, and no request reached the registry host

#### Scenario: a changed lockfile builds a new cache {#testing/FR-042/S2}
- **GIVEN** a cache built for one lockfile
- **WHEN** the generated lockfile changes by one dependency version and the cache step runs
- **THEN** a second cache keyed on the new hash is built, and an app built afterwards resolves the new version

#### Scenario: a product user's build is untouched {#testing/FR-042/S3}
- **WHEN** the generated project, its build scripts and the deploy path a product user runs are read
- **THEN** none names the cache directory or claims the codegen share, and each `HEX_OFFLINE` it sets is followed by `||` and the same command run online

#### Scenario: concurrent apps do not share a compile {#testing/FR-042/S4}
- **GIVEN** four tests that each build a generated app at the same time from one cache
- **WHEN** each compiles and runs `mix ash.codegen`
- **THEN** each succeeds, each wrote only under its own build directory, and the cache's files are unchanged

### Requirement: `testing/FR-043` — catalog items, blueprints and plans are tested in one composed app per run, with each item's contribution asserted in-process

Where a test family builds one generated app per catalog item, blueprint
or billing plan, the items SHALL be composed into one app per run whose
suite runs once. What each item contributes to the app (the files it
renders, the resources it declares, the routes it adds) SHALL be asserted
in-process, without compiling a generated app. A single item's own suite
SHALL run only when a file in that item's source closure changed since the
last passing run. No item SHALL be left untested by the composition.

#### Scenario: every item reaches the composed app {#testing/FR-043/S1}
- **WHEN** the composed catalog app is built
- **THEN** it holds every catalog item's files, resources and routes, and its suite passes in one run

#### Scenario: a contribution is checked without a build {#testing/FR-043/S2}
- **GIVEN** a catalog item whose renderer drops one of its declared routes
- **WHEN** the in-process contribution test runs
- **THEN** it fails naming the item and the route, without starting a generated app's compile

#### Scenario: an item's own suite follows its sources {#testing/FR-043/S3}
- **GIVEN** a passing run, then a change to one catalog item's source
- **WHEN** the catalog tests are selected
- **THEN** that item's own suite is selected and no other item's is

### Requirement: `testing/FR-078` — a template database is built from the platform

The platform package SHALL provide the files that name a template
database and the command that builds it. A suite outside the app builder
SHALL build its template database from them without naming a path in the
app builder.

#### Scenario: a second product's suite builds its template without the builder {#testing/FR-078/S1}
- **WHEN** a product's test helper starts the kit with the platform's template files and build
- **THEN** the template holds the platform's tables, a test reads a tenant table through the product's repository, and no template file or build directory is under `apps/axonn`

### Requirement: `testing/FR-310` — a package brings its own `given:` names

An installed package SHALL add `given:` names for the records it owns
without the product configuring them. Where two packages name the same
record, the package that depends on the other SHALL win, and the product's
own names SHALL win over every package.

#### Scenario: an engine run brings its context {#testing/FR-310/S1}
- **WHEN** a test is tagged `given: [:run]`, or `given: [deployment: :live]` with hosting installed
- **THEN** its context holds the record and each record it hangs off, all of the context's tenant, the deployment in the named state

#### Scenario: the dependent package's project wins {#testing/FR-310/S2}
- **WHEN** hosting and the engine both name `:project` and a test is tagged `given: [:project]`
- **THEN** its project is a hosting project

#### Scenario: the product's name wins {#testing/FR-310/S3}
- **WHEN** the product's config names `:project`
- **THEN** `given: [:project]` builds the product's project

### Requirement: `testing/FR-311` — a test installs a sandbox mechanism double

The hosting test kit SHALL ship one `ExSandbox.Mechanism` double that a test
installs for itself and the processes it starts. The double SHALL record
every callback it is asked, in call order, with the sandbox it was handed,
and SHALL answer healthy, failing, or failing once per callback and sandbox,
as the test chose.

#### Scenario: a healthy double reports what it was asked {#testing/FR-311/S1}
- **WHEN** a test installs the double and provisions, starts and destroys a sandbox through it
- **THEN** the sandbox's status follows each step, and the double lists those calls in order with the sandbox each was handed

#### Scenario: a failing double fails until healed {#testing/FR-311/S2}
- **WHEN** the double is installed `:failing`, `:healing`, or told to fail the next call of a callback
- **THEN** the calls fail as chosen and succeed after `heal/0`, after their first attempt, or after the one failure

#### Scenario: the double belongs to the test that installed it {#testing/FR-311/S3}
- **WHEN** a test installs the double
- **THEN** a process the test started sees it and a process outside the test does not

#### Scenario: an environment needs no registered stack {#testing/FR-311/S4}
- **WHEN** a test tagged `given: [:sandbox]` runs, or a test builds an environment with no stack registered
- **THEN** the double is installed and the environment's stack is the double's

### Requirement: `testing/FR-312` — a package test runs the shipped fixture product

The engine's test kit SHALL ship one neutral pipeline, and a registry naming
it alone, that a package test runs when the package has no pipeline of its
own. Its routes SHALL include one that starts at the first role, one that
starts at a later role and one parked, and a run built from the pipeline's
name SHALL start on its first unparked route.

#### Scenario: the fixture's routes start where they say {#testing/FR-312/S1}
- **WHEN** a test reads the fixture product's routes
- **THEN** one starts at the first role, one at a later role, and one is parked with a reason and starts no stage

#### Scenario: a run starts on an unparked route {#testing/FR-312/S2}
- **WHEN** a test builds a run on a named route, or on the pipeline's name
- **THEN** the run starts at that route's stage, or on the pipeline's first unparked route

#### Scenario: a package with no pipeline runs the fixture {#testing/FR-312/S3}
- **WHEN** a hosting test tagged `given: [:deployment, :run]` runs
- **THEN** the run is on the fixture product's first route and shares the deployment's project

### Requirement: `testing/FR-087` — an agent signs its browser in without a password
`mix lagrange.dev.sign_in` SHALL print a link that signs a browser into the studio as the account `--email` names (default `agent@example.test`), creating and confirming the account when absent, with no password typed or printed. The link SHALL sign in once and SHALL expire five minutes after it is printed. The task SHALL be compiled in `:dev` and `:test` only.

#### Scenario: the printed link signs the browser in {#testing/FR-087/S1}
- **WHEN** the task runs with `--url http://localhost:4000` and a browser opens the printed link
- **THEN** the session is signed in as the account, and `/organizations` then redirects into `/workspace`

#### Scenario: a spent link signs nobody in {#testing/FR-087/S2}
- **WHEN** a second browser opens a link that was already opened
- **THEN** that session is not signed in

#### Scenario: the link expires {#testing/FR-087/S3}
- **WHEN** the link's token is read
- **THEN** its purpose is `sign_in` and it expires 300 seconds after it was issued

#### Scenario: the task is absent from production {#testing/FR-087/S4}
- **WHEN** the kit's compile paths are read for `:prod`
- **THEN** they hold no `dev/mix_tasks`, and in `:test` the task is loaded

### Requirement: `testing/FR-920` — a product's suite starts the platform with one call

The test kit SHALL give a product's test helper one call that gives the suite its
database first and then starts the product's application with the platform's fakes.
A product's `test` command SHALL leave the application unstarted until that call. A
product's config SHALL NOT need a key to make the platform's suite wiring work. A
suite SHALL be able to replace any fake through an option to that call. That call SHALL
accept the suite's own tiers and after-start step.

#### Scenario: a helper with one call {#testing/FR-920/S1}
- **WHEN** a product's test helper holds only that call and its own repo
- **THEN** a test running a pipeline passes with no framework key in `config/test.exs`

#### Scenario: a replaced fake {#testing/FR-920/S2}
- **WHEN** a suite passes its own engine glue to the call
- **THEN** the engine's tests in that suite use that glue

#### Scenario: a product whose test command starts the application {#testing/FR-920/S3}
- **WHEN** a product's `mix.exs` has no `test` alias passing `--no-start`, in its text or through a local function it names that hands the flag to `Mix.Task.run` or `Mix.Task.rerun`
- **THEN** `Lagrange.Product.Wiring.findings/1` names that file

#### Scenario: a host product's suite runs no standalone migration {#testing/FR-920/S4}
- **WHEN** a product's config names a project resource other than the standalone one and its suite takes `LagrangeTestKit.migration_paths/0`
- **THEN** those paths leave out the standalone migration, and a product on the standalone project keeps it

### Requirement: `testing/FR-921` — the test template holds the role of the suite that runs

A test template SHALL hold the database role the running suite's repo connects with.
A package SHALL NOT hardcode a product's role or database name to build that template.
The template's name SHALL change when that role changes.

#### Scenario: a product's own role {#testing/FR-921/S1}
- **WHEN** a product whose repo connects as `reelsberry_app` starts its suite
- **THEN** the suite connects and its tests can write

#### Scenario: two roles on one server {#testing/FR-921/S2}
- **WHEN** two suites with different roles run against one test server
- **THEN** each uses its own template and neither fails on the other's role

### Requirement: `testing/FR-922` — a product's suite runs under the platform's safety nets

The test kit's call SHALL install a network guard and a run watchdog unless the suite
replaces or turns off each one. An extension SHALL contribute the hooks its own concepts
need, and those hooks SHALL run only in a product that registers that extension. A hook
SHALL NOT name a product. The watchdog SHALL report what is running, and SHALL NOT name
a test that has finished as running.

#### Scenario: a test reaches an outside host {#testing/FR-922/S1}
- **WHEN** a test in a suite that passed no guard option makes a request to an outside host, untagged and unstubbed
- **THEN** the request raises and names the host

#### Scenario: a suite goes silent {#testing/FR-922/S2}
- **WHEN** a `setup_all` hangs past the silence limit in a suite that passed no watchdog option
- **THEN** the run stops and names what is running

#### Scenario: hooks follow the extension {#testing/FR-922/S3}
- **WHEN** a suite starts for a product that registers Hosting, and another for a product that does not
- **THEN** only the first runs the sandbox reaper and database sweeper

#### Scenario: a finished test is not named {#testing/FR-922/S4}
- **GIVEN** an async module whose test hangs, and another async module whose test has finished
- **WHEN** the run stops
- **THEN** it names the hanging test and not the finished one

### Requirement: `testing/FR-1537` - every name a surface row replaces is a hygiene rule

The `package_surface` step SHALL fail on a name in a surface row's
`replaces:` that is not the name of a rule of the configured hygiene rule
set, naming the entry and the name.

#### Scenario: a replaced name that is no rule fails {#testing/FR-1537/S1}
- **GIVEN** a rule set with the rule `sleep`, and a surface row whose `replaces:` holds `:sleep` and `:naps`
- **WHEN** the `package_surface` step runs
- **THEN** it fails naming the row's entry and `naps`, and passes once `:naps` is removed

### Requirement: `testing/FR-1581` - a suite that starts ExUnit itself gets the kit's object store

The test kit SHALL offer, on its public surface (`testing/FR-055`), one function that gives a suite
which does not start through `LagrangeTestKit.start/1` the kit's object store as OS-style variables:
`LAGRANGE_OBJECTS_ENDPOINT`, `LAGRANGE_OBJECTS_REGION`, `LAGRANGE_OBJECTS_ACCESS_KEY_ID`,
`LAGRANGE_OBJECTS_SECRET_ACCESS_KEY` and `LAGRANGE_OBJECTS_BUCKET`, plus any other
`LAGRANGE_OBJECTS_*` variable the store's environment holds. The store SHALL be found as
`testing/FR-086` finds it: the one the given environment names, else the development store, else
the kit's own container, so a host needs no store variables of its own. The bucket SHALL be one
of the run's own, made as `testing/FR-086` makes it, and SHALL be emptied and removed after the
suite. When no bucket of its own can be made, the variables SHALL name the shared bucket, the
function SHALL say why once, and it SHALL NOT raise.

#### Scenario: a suite gets the store and a bucket of its own {#testing/FR-1581/S1}
- **GIVEN** a host where the kit's store answers (the development store or the kit's container)
- **WHEN** a suite calls the function with its OS environment
- **THEN** the variables name a bucket named for the run's OS process, and an object written there through them reads back

#### Scenario: the named store is kept and the run's bucket goes after the suite {#testing/FR-1581/S2}
- **GIVEN** an environment naming a store, its admin API and its key
- **WHEN** the variables are made and the suite ends
- **THEN** they hold that endpoint and key, the default region and the run's bucket, and the bucket no longer exists after the suite

#### Scenario: no admin API {#testing/FR-1581/S3}
- **GIVEN** an admin endpoint that refuses connections
- **WHEN** the variables are made
- **THEN** they name the shared bucket, one line says why, and nothing is to be removed after the suite

### Requirement: `testing/FR-1566` - the plugin teaches an agent the test kit

The gatehouse plugin SHALL ship a skill `lagrange-test-kit` under
`priv/claude_plugin/skills/`. Its description SHALL name the phrases "write
a test", "derived suite" and "replace a hand test". Its body SHALL hold one
section for each of: the declarations the derived suites read, each derived
suite and what it proves, the helpers, the locks and ceilings, replacing a
hand test by a derived key, and running the derived suites focused. It SHALL
point at the usage rules of each kit package for a rule's full text instead
of restating it, SHALL stay under 300 lines, in English, and SHALL name no
path of one repository. Every module it names SHALL be defined in a
package's `lib/` or `test_kit/`.

#### Scenario: the skill ships with its six sections {#testing/FR-1566/S1}
- **GIVEN** the plugin's skills directory
- **WHEN** the skill checks run over `lagrange-test-kit`
- **THEN** its frontmatter names it and the three phrases, each of the six section headings is present and each section names at least one `usage-rules` file, it is under 300 lines, holds no Cyrillic, and every module it names is defined in a package

#### Scenario: a module the kits do not define fails {#testing/FR-1566/S2}
- **GIVEN** a copy of the skill that names `Lagrange.Examples.Nowhere`
- **WHEN** the skill checks run over the copy
- **THEN** they fail naming `lagrange-test-kit` and `Lagrange.Examples.Nowhere`

### Requirement: `testing/FR-1567` - every public kit function is named in a usage rule

A `source_rules` rule `kit_usage_rules` SHALL read each kit's public
functions: the `fun` and `macro` lines of every `packages/*/test_kit.snapshot`,
and those lines of `packages/lagrange_test_kit/api.snapshot` whose module is
in `LagrangeTestKit.surface/0` or has `tier: :public`. Each SHALL be named
in a `usage-rules.md` or a file under `usage-rules/` of its own package: as
`Module.function`, as the module's last segment and the function, or as the
function in a rule line that names the module. A function not named SHALL
be a finding naming the package, the module, the function and arity, and the
usage-rules file to name it in. A function of a module of `tier: :internal`
SHALL NOT be read.

#### Scenario: a new public function with no rule is named {#testing/FR-1567/S1}
- **GIVEN** a fixture package whose `test_kit.snapshot` lists `fun Kit.Probe.check/1` and whose usage rules name no `check`
- **WHEN** the rule runs
- **THEN** one finding names the package, `Kit.Probe.check/1` and the package's `usage-rules.md`

#### Scenario: a function named by its last segment passes {#testing/FR-1567/S2}
- **GIVEN** the same package whose usage rules hold "`Probe.check/1` checks one row"
- **WHEN** the rule runs
- **THEN** there is no finding

#### Scenario: an internal module is not read {#testing/FR-1567/S3}
- **GIVEN** `packages/lagrange_test_kit/api.snapshot` lines of a module outside `LagrangeTestKit.surface/0` whose moduledoc is `tier: :internal`
- **WHEN** the rule runs
- **THEN** none of its functions is a finding

### Requirement: `testing/FR-1619` - a test uses the kit cases directly, configured in `config/test.exs`

`use LagrangeTestKit.DataCase` and `use LagrangeTestKit.ConnCase` SHALL read the case options `repo:`, `endpoint:`, `keep_tables:`, `prepare:`, `bind:`, `context:`, `scope:`, `imports:`, `import:` (modules each test module imports) and `use:` (modules or `{module, argument}` pairs each test module uses) from `config :lagrange_test_kit, LagrangeTestKit.DataCase` and, for the conn case, from that key and `config :lagrange_test_kit, LagrangeTestKit.ConnCase`, with `Application.compile_env/3`. An option given to `use` SHALL win over the same config key. A config key the case does not know SHALL fail the compile with an error naming the key and the known keys. A product SHALL NOT need a case module of its own; one that keeps it SHALL behave as before.

#### Scenario: a test module on the kit case with config only {#testing/FR-1619/S1}
- **GIVEN** a fixture app whose `config/test.exs` names `repo:`, `keep_tables:` and `import: [Ecto.Query]` under `LagrangeTestKit.DataCase`, and a test module that says only `use LagrangeTestKit.DataCase`
- **WHEN** the test writes a row and calls `from/2`
- **THEN** the row is in the test's sandbox and gone after it, `from/2` compiles without a qualified call, and no case module of the app exists

#### Scenario: a `use` option wins over the config {#testing/FR-1619/S2}
- **GIVEN** the config of S1 and a second test module with `use LagrangeTestKit.DataCase, repo: nil`
- **WHEN** both run
- **THEN** the second opens only the owner record and takes no sandbox, and the first is unchanged

#### Scenario: an unknown key fails the compile {#testing/FR-1619/S3}
- **GIVEN** a config naming `repos:` under `LagrangeTestKit.ConnCase`
- **WHEN** a test module using the conn case compiles
- **THEN** it fails with an error naming `repos:` and the known keys

### Requirement: `testing/FR-1620` - one `LagrangeTestKit.start()` does the generic setup

`LagrangeTestKit.start/0` SHALL call `start/1` with the options of `config :lagrange_test_kit, LagrangeTestKit`. `start/1` SHALL, before anything runs git, remove `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY`, `GIT_ALTERNATE_OBJECT_DIRECTORIES`, `GIT_COMMON_DIR` and `GIT_PREFIX` from the test VM's environment. It SHALL set ExUnit's `max_cases` to the first repo's `pool_size` when the command line gives no `--max-cases`. It SHALL start the shares of `test/shares.exs` when that file exists and `shares:` is not given. It SHALL make the Mox mock of every port of `config :lagrange_test_kit, ports:` before the first test runs. Every step `start/1` does today SHALL stay.

#### Scenario: a one-line helper {#testing/FR-1620/S1}
- **GIVEN** a fixture app whose `test/test_helper.exs` holds only `LagrangeTestKit.start()`, with `repos:`, `exunit: [exclude: [:browser]]` and `ports: [mailer: Fixture.Mailer]` in its config, and `GIT_DIR` set in the shell that runs `mix test`
- **WHEN** a test reads `System.get_env("GIT_DIR")`, `ExUnit.configuration()` and the mock of `:mailer`
- **THEN** `GIT_DIR` is unset, `:browser` is excluded, `max_cases` equals the repo's `pool_size`, and the mock exists before the test's first `expect_port/3`

#### Scenario: the command line wins over the pool size {#testing/FR-1620/S2}
- **GIVEN** the helper of S1
- **WHEN** `mix test --max-cases 1` runs
- **THEN** `max_cases` is 1

#### Scenario: no config, no change {#testing/FR-1620/S3}
- **GIVEN** a helper that calls `LagrangeTestKit.start(repos: [Fixture.Repo])` and no `config :lagrange_test_kit, LagrangeTestKit`
- **WHEN** the suite starts
- **THEN** its ExUnit options equal those of `start/1` before this change, except `max_cases` and the removed `GIT_*` variables

### Requirement: `testing/FR-1621` - derived suites run under plain `mix test` with no product file

When `config :lagrange_test_kit, LagrangeTestKit` does not say `derived: false`, `LagrangeTestKit.start/0` SHALL define, before ExUnit runs, one test module per domain of the product's `ash_domains` config that runs the derived suites of `verification/FR-1233` to `verification/FR-1239` and `testing/FR-1264` over that domain, with the product module that `config :lagrange_test_kit, product:` names or, without it, the platform default of `verification/FR-1233`. A domain whose derived subject keys a compiled test module already holds SHALL NOT get the mounted module. The mounted modules SHALL run in the same gate tiers and budget as the suites they mount (`verification/FR-1239`).

#### Scenario: a domain and no test file {#testing/FR-1621/S1}
- **GIVEN** a fixture app with one domain of one resource with a policy and a constraint, the one-line helper of `testing/FR-1620`, and no test file
- **WHEN** `mix test` runs
- **THEN** the run reports the derived examples of that resource, among them its constraint refusal and its access cells, and fails when the policy is removed

#### Scenario: a hand file is not run twice {#testing/FR-1621/S2}
- **GIVEN** the app of S1 with a test module that `use`s `Lagrange.Examples.Domain` over the same domain
- **WHEN** `mix test` runs
- **THEN** each derived subject key runs once, in the hand module

#### Scenario: turned off {#testing/FR-1621/S3}
- **GIVEN** the app of S1 with `derived: false`
- **WHEN** `mix test` runs
- **THEN** no derived example runs

### Requirement: `testing/FR-1622` - generic test code is folded into the kit by a counted rule

`mix lagrange_test_kit.fold` SHALL list, for a product, each helper that is a fold candidate: a function under `test/support` that two or more test files call, a body that two or more test files repeat (its AST equal with names and literals blanked), or a helper whose body a derived suite or a kit function already gives. Each row SHALL name the helper, the files and, when one exists, the kit function or derived suite with the same body. A move of a candidate into a kit SHALL be counted by `verification/FR-1401`, so an assertion line it moves is not a removed one. The kit's usage rules SHALL state the rule with `(check: mix lagrange_test_kit.fold)`.

#### Scenario: a helper two files call {#testing/FR-1622/S1}
- **GIVEN** a fixture product whose `test/support/helpers.ex` defines `sign_up/1`, called from two test files, and `once/0`, called from one
- **WHEN** `mix lagrange_test_kit.fold` runs
- **THEN** it lists `sign_up/1` with both files and does not list `once/0`

#### Scenario: a helper the kit already has {#testing/FR-1622/S2}
- **GIVEN** a test support function whose body equals `LagrangeTestKit.DataCase.errors_on/1` up to names
- **WHEN** the task runs
- **THEN** its row names `LagrangeTestKit.DataCase.errors_on/1`

### Requirement: `testing/FR-1623` - a test migration lands only when it is measured no worse

`mix gatehouse.migration_report --base REF` SHALL report, for the test files a diff changes, adds or removes, per file and in total, on the base tree and on the tip tree: lines, tests, assertion lines, seconds on the check host, failed runs out of three, and surviving mutants of each module the files cover where the platform's `mutation:` config mutates it. It SHALL take each number from an existing Gatehouse source: lines from git, assertion lines from `Gatehouse.SourceRules.TestIntegrity` with its kit counting (`verification/FR-1401`), tests and seconds from the durations store the recorder writes (the median of three runs per tree), failed runs from `mix gatehouse.flake --repeat 3`, mutants from `mix gatehouse.mutate`. It SHALL exit 1 naming each file whose tip median is more than 5 percent above its base median, that failed in any run, or that lets more mutants survive than on the base, and it SHALL write the table to `migration.report`. A change whose `.openspec.yaml` says `migration: tests` SHALL NOT land unless its last commit names, in a `Migration-Report:` trailer, the hash of a green report of its tip tree.

#### Scenario: a slower file fails the report {#testing/FR-1623/S1}
- **GIVEN** a fixture repository whose tip rewrites one test file with a 200 ms sleep added to a 1 s file
- **WHEN** the report runs against the base
- **THEN** it exits 1, names the file as slower with both medians, and the total row holds both trees' lines, tests and assertion lines

#### Scenario: a flaky or weaker file fails the report {#testing/FR-1623/S2}
- **GIVEN** a tip whose moved test fails in one of three runs, and another whose moved test drops the assertion that kills one mutant
- **WHEN** the report runs for each
- **THEN** the first exits 1 naming one failed run of three, and the second exits 1 naming one more surviving mutant

#### Scenario: a migration change without a green report does not land {#testing/FR-1623/S3}
- **GIVEN** a change with `migration: tests` whose last commit has no `Migration-Report:` trailer, and one whose trailer names a green report of its tip tree
- **WHEN** the land train forms
- **THEN** the first is held naming the missing report and the second lands

### Requirement: `testing/FR-1636` - every platform domain runs under its laws

`LagrangeTestKit.start_platform/1` SHALL mount the derived suites after `start/1` as `start/0` does (`testing/FR-1621`), reading `derived:`, `reason:` and `app:` from `config :lagrange_test_kit, LagrangeTestKit`.

Each of `lagrange_kernel`, `lagrange_engine`, `lagrange_hosting`, `lagrange_billing`, `lagrange_observability`, `lagrange_storage` and `lagrange_model_access` SHALL start ExUnit through `LagrangeTestKit.start/0` (`testing/FR-1620`) or, for a package with a platform product, `LagrangeTestKit.start_platform/1`, with the options that are data in its `config/test.exs`, SHALL mount the derived suites and laws of every domain its `ash_domains` names (`testing/FR-1621`), and its precommit step SHALL run `mix lagrange_test_kit.inventory` in gate mode over those domains (`testing/FR-1268`). A package SHALL NOT delete a hand-written test under this requirement.

#### Scenario: a platform package runs its domains' laws {#testing/FR-1636/S1}
- **GIVEN** `lagrange_billing` with its test helper reduced to one `LagrangeTestKit.start_platform/1` call holding only the options that need code, its other options in `config/test.exs`, and its `derived_examples_test.exs` of `verification/FR-1233/S2` kept
- **WHEN** `mix test` runs in the package
- **THEN** the run reports derived examples for each resource of `Lagrange.Billing`, each subject key once (`testing/FR-1621/S2`), and `mix lagrange_test_kit.inventory` in gate mode exits 0

#### Scenario: a fault in a platform resource is caught by a derived example {#testing/FR-1636/S2}
- **GIVEN** the package of S1 with the policy of one `Lagrange.Billing` resource removed
- **WHEN** `mix test` runs in the package
- **THEN** a derived access example fails naming that resource

#### Scenario: a new domain is covered with no test edit {#testing/FR-1636/S3}
- **GIVEN** a fixture package on the same config whose `ash_domains` gains a second domain with one resource
- **WHEN** `mix test` runs
- **THEN** derived examples of the new domain's resource run, and no test file of the fixture was changed

### Requirement: `testing/FR-1637` - a source rule keeps the platform's domains under their laws

`Ops.Gates.SourceRules.PlatformLaws` SHALL report a finding for a package under `packages/*` whose config names `ash_domains` when its `config :lagrange_test_kit, LagrangeTestKit` says `derived: false` without a `reason:`, or drops a domain from the mounted suites without a `reason:`, naming the package, the domain and the config line. A `reason:` SHALL turn the finding into an advisory line that names it. The rule SHALL run with the other source rules on every diff.

#### Scenario: suites turned off with no reason {#testing/FR-1637/S1}
- **GIVEN** a fixture package with `ash_domains: [Fixture.Domain]` and `derived: false` in its test config
- **WHEN** the source rules run
- **THEN** `PlatformLaws` reports a finding naming the package, `Fixture.Domain` and the config line

#### Scenario: a reason makes it advisory {#testing/FR-1637/S2}
- **GIVEN** the fixture of S1 with `derived: false, reason: "generator fixtures only"`
- **WHEN** the source rules run
- **THEN** `PlatformLaws` reports no failing finding and one advisory line quoting the reason

#### Scenario: a package with no domains is not checked {#testing/FR-1637/S3}
- **GIVEN** a fixture package with no `ash_domains` and no kit config
- **WHEN** the source rules run
- **THEN** `PlatformLaws` reports nothing for it

#### Scenario: a domain dropped with no reason {#testing/FR-1637/S4}
- **GIVEN** a fixture package with `ash_domains: [Fixture.Domain, Fixture.Other]` and `domains: [except: [Fixture.Other]]` with no `reason:` in its test config
- **WHEN** the source rules run
- **THEN** `PlatformLaws` reports a finding naming the package, `Fixture.Other` and the config line, and none for `Fixture.Domain`

### Requirement: `testing/FR-1534` - a module builds its database world once and each test rolls back to it

`LagrangeTestKit.Fixtures.world/2`, called in `setup_all` of a module using
`LagrangeTestKit.DataCase`, SHALL check out one sandbox connection of the
given repo for the module, SHALL run its `build:` function with that
connection and SHALL give every test of the module the built value under the
given name. Each test SHALL run on that connection inside a savepoint, and
after the test, passed or failed, the connection SHALL be rolled back to that
savepoint, so the next test sees the rows `build:` wrote and none a previous
test wrote. Processes the test starts SHALL reach the same connection. After
the module's last test the world SHALL be rolled back. `world/2` SHALL raise,
naming the tag, in a module tagged `:committing` or `:real_schemas`, and
SHALL NOT put the repo in shared mode.

#### Scenario: a write is gone in the next test {#testing/FR-1534/S1}
- **GIVEN** an async test module of the kit's test repo whose `world/2` inserts one row, a first test that inserts a second row, and a second test
- **WHEN** the module runs with `--seed 0`
- **THEN** both tests see the world's row, the second test sees one row, and the builder ran once

#### Scenario: an aborted transaction does not break the next test {#testing/FR-1534/S2}
- **GIVEN** a world module whose first test runs a query that fails inside the transaction, and a second test that reads the world's row
- **WHEN** the module runs
- **THEN** the second test passes

#### Scenario: a committing module is refused {#testing/FR-1534/S3}
- **GIVEN** a module tagged `:committing` whose `setup_all` calls `world/2`
- **WHEN** the module runs
- **THEN** it fails once with a message naming `:committing`, and no test of it runs

### Requirement: `testing/FR-9175` - a run database is dropped only when its run is gone by the server's own account

A run SHALL hold a session advisory lock on `hashtext` of its database's run
key, `lagrange_test_<pid>_<suffix>`, on its server connection from before its
`CREATE DATABASE` to its end. A later run SHALL drop a run database whose pid
reads as gone (`testing/FR-020`) only after it takes that lock itself and
finds no backend connected to that database in `pg_stat_activity`, and SHALL
release the lock after. A pid that reads as gone from another account or PID
namespace SHALL NOT by itself drop a database.

#### Scenario: a live run another namespace hides keeps its databases {#testing/FR-9175/S1}
- **GIVEN** run databases whose pids all read as gone: one whose run lock is held, one with a connected backend, and three with neither
- **WHEN** a run reaps the shared server
- **THEN** only the three are dropped, the held one's lock is not taken, and each lock it took is released

#### Scenario: a run whose pid is alive here is not touched {#testing/FR-9175/S2}
- **GIVEN** run databases whose pids are alive
- **WHEN** a run reaps the shared server
- **THEN** it sends no statement for them

### Requirement: `testing/FR-1466` — the hosting kit builds a due release, a sandbox slice and a running sandbox

`Lagrange.Hosting.Test.Generators` SHALL provide three builders:

- `expire_release_retry(holder_ref)` makes that holder's pending sandbox release due now and returns the attachment;
- `slice(dir, max_mb)` writes a fake sandbox slice directory with that memory limit and points the calling test's slice configuration at it;
- `running_sandbox(environment, opts)` provisions and starts a sandbox for the environment, returns its record, and destroys it at the test's exit.

#### Scenario: a release made due {#testing/FR-1466/S1}
- **GIVEN** a sandbox attachment whose release retry is scheduled an hour ahead
- **WHEN** a test calls `expire_release_retry(holder_ref)` and the release sweep runs
- **THEN** the sweep releases that sandbox

#### Scenario: a test's slice and no other test's {#testing/FR-1466/S2}
- **GIVEN** two `async: true` tests that call `slice/2` with 512 and 2048 MB
- **WHEN** each reads the slice limit through `Lagrange.Hosting`
- **THEN** each reads its own limit

#### Scenario: a running sandbox is destroyed at exit {#testing/FR-1466/S3}
- **GIVEN** the kit's mechanism double installed for the test
- **WHEN** a test calls `running_sandbox(environment, [])` and then exits
- **THEN** the record was `:running` during the test, and the mechanism saw a destroy for it after the exit

### Requirement: `testing/FR-1467` — the isolation proof excepts what a resource declares it cannot prove

`Lagrange.Resource.Test.Isolation` SHALL except every resource whose `tenant_isolation` section declares `isolated?(:by_check)` or `isolated?(false)`, with that section's `reason`, together with the exceptions the product's glue returns. A glue entry for such a resource SHALL be accepted and change nothing.

#### Scenario: a declared owner check needs no glue entry {#testing/FR-1467/S1}
- **GIVEN** a domain with one resource declaring `isolated?(:by_check)` with a reason, and a glue whose `exceptions/0` returns `[]`
- **WHEN** `generated_cases/2` and `uncovered/2` run over the domain
- **THEN** neither returns that resource

#### Scenario: an undeclared resource still needs a case {#testing/FR-1467/S2}
- **GIVEN** the same domain with a second resource declaring `isolated?(true)` and no primary read the proof can seed
- **WHEN** `uncovered/2` runs over the domain with no exceptions
- **THEN** it returns the second resource

### Requirement: `testing/FR-1536` - the scenario report keeps each scenario's latest result across runs

`LagrangeTestKit.ScenarioReport` SHALL take a test's scenario ids from every
tag named in `tests: [scenario_tags:]`, default `[:scenario]`, one id per
element of a list value. When `tests: [scenario_results:]` names a file, at
the end of each run the formatter SHALL merge into that file, for each
scenario the run tested, the worst result of the run and its time, and SHALL
keep the entry of each scenario the run did not test. Two runs that end
together SHALL both be merged, losing no entry.

#### Scenario: a partial run keeps the others {#testing/FR-1536/S1}
- **GIVEN** a results file holding A passed and B failed, and a run tagged `criterion: ["B", "C"]` with `scenario_tags: [:criterion]` whose test passes
- **WHEN** the run ends
- **THEN** the file holds A passed, B passed and C passed

#### Scenario: the worst result of a run wins {#testing/FR-1536/S2}
- **GIVEN** two tests of one run tagged with scenario A, one passing and one failing
- **WHEN** the run ends
- **THEN** the file holds A failed

#### Scenario: two lanes merge without loss {#testing/FR-1536/S3}
- **GIVEN** two runs started together on one results file, one testing A and one testing B
- **WHEN** both end
- **THEN** the file holds A and B
