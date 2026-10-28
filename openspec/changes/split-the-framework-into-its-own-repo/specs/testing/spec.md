## MODIFIED Requirements

### Requirement: `testing/FR-022` — a framework module's behaviour is tested in its package

A product app's test SHALL NOT take as its subject a module that a framework
package defines. The precommit product-tests step SHALL refuse such a test,
naming its file, line, the module and the package that defines it. A module
defined in the product app is not a framework module, even when its name
shares a package's namespace. A test file that names a module a product app's
`lib` or test support defines, other than its `ConnCase` or `DataCase`, needs
the product, so it is a product test of the framework's use and is not
refused. A test under an app SHALL carry only the product's requirement
ids; a framework requirement's scenarios SHALL be tested in a package.

#### Scenario: an app test keyed to a package's module is refused {#testing/FR-022/S1}
- **WHEN** an app test's subject names a module that a package's `lib` defines
- **THEN** the product-tests check fails, naming the test's file and line, the module and the package

#### Scenario: an app module in a package's namespace is not a framework subject {#testing/FR-022/S2}
- **WHEN** an app test's subject names a module the app defines, under a namespace a package also uses
- **THEN** the product-tests check reports nothing for it

#### Scenario: the product app holds no framework subjects {#testing/FR-022/S3}
- **WHEN** the product-tests check runs over every product app in the repository
- **THEN** it reports no framework subject

#### Scenario: a test that needs the product is a product test of the framework's use {#testing/FR-022/S4}
- **WHEN** an app test's subject names a package's module, and its file names a module the product's `lib` or test support defines
- **THEN** the product-tests check reports nothing for it

#### Scenario: the case templates alone do not make a test need the product {#testing/FR-022/S5}
- **WHEN** an app test's subject names a package's module, and the only product modules its file names are a `ConnCase` or `DataCase`
- **THEN** the product-tests check fails, naming the test's file and line, the module and the package

#### Scenario: an app test carries no framework requirement id {#testing/FR-022/S6}
- **WHEN** the requirement ids tagged by every test under `apps/` are read with the capability that holds each id
- **THEN** none is held by a framework capability, and a failure names the test's file and line, the id and the package that should prove it

### Requirement: `testing/FR-053` — every test tree is held to one hygiene rule set whose existing hits only fall

The patterns a test uses in place of a kit helper SHALL be declared in one
rule set. Each rule SHALL name:
- its matcher;
- the trees it reads;
- the helper that replaces it;
- its anchor in the testing-practices doc;
- the change that introduced it.

The rule set SHALL read every app, package and SDK test tree and the app
kits' trees. Its rule for direct wall-clock reads SHALL read only the `lib`
trees declared as having a clock port.

The `source_rules` step SHALL fail on a hit on a line the diff adds. The
failure SHALL name the file, the line, the rule, the replacing helper and
the practices-doc anchor.

A hit already in a tree SHALL count against that tree's ceiling row for
the rule. The step SHALL fail when a count exceeds its row. A row SHALL
only fall unless the commit raising it carries a `Ratchet-Raise:` trailer.

A site whose subject is the pattern itself SHALL be a permitted entry with
a reason. A permitted entry that no longer matches SHALL be reported.

A rule another requirement already refuses SHALL be declared once, in this
set, and SHALL keep that requirement's refusal.

#### Scenario: one table names every rule and its replacement {#testing/FR-053/S1}
- **WHEN** the rule set is listed
- **THEN** it holds `sleep`, `polls`, `put_env`, `os_env`, `process_internals`, `wall_clock`, `internet_host` and `support_require`, each with its trees, replacing helper, practices anchor and introducing change, and no other gate step defines any of them

#### Scenario: a new hit in a package test is refused with its replacement {#testing/FR-053/S2}
- **GIVEN** a diff that adds `:sys.get_state(pid)` to a test file under `packages/lagrange_engine/test`
- **WHEN** the `source_rules` step runs
- **THEN** it fails naming the file and line, `process_internals`, the public message or event to assert instead, and the practices-doc anchor

#### Scenario: an existing hit is counted, not refused {#testing/FR-053/S3}
- **GIVEN** a test file holding an `Application.put_env` line the diff does not touch, and a tree whose `hygiene_put_env` row equals its count
- **WHEN** the `source_rules` step runs
- **THEN** it passes

#### Scenario: the ceiling only falls {#testing/FR-053/S4}
- **GIVEN** a diff that removes three `Code.require_file` lines of test support from one app
- **WHEN** `mix fix` runs
- **THEN** that app's `hygiene_support_require` row falls by three, and raising it by one without a `Ratchet-Raise:` trailer fails the step

#### Scenario: an SDK tree is read {#testing/FR-053/S5}
- **GIVEN** a diff that adds `Process.sleep(10)` to a test under `packages/lagrange_gen/test`
- **WHEN** the `source_rules` step runs
- **THEN** it fails naming `sleep` and the event assertion to use

#### Scenario: a clock read is refused only where a clock port is declared {#testing/FR-053/S6}
- **GIVEN** a diff that adds `DateTime.utc_now()` to a module under `packages/lagrange_engine/lib`, and another that adds it to a `lib` module in no declared clock tree
- **WHEN** the `source_rules` step runs
- **THEN** the first is refused naming the engine clock's function, and the second is not reported

#### Scenario: a public host needs the reference tier {#testing/FR-053/S7}
- **GIVEN** a diff that adds a request to `https://api.github.com` in a test without the `:integration_reference` tag, a request to `http://127.0.0.1:4001` in another, and the same public host in a test tagged `:integration_reference`
- **WHEN** the `source_rules` step runs
- **THEN** only the first is refused, naming the loopback listener or stub transport to use

#### Scenario: a stale permitted site is reported {#testing/FR-053/S8}
- **GIVEN** a permitted entry for a file that no longer matches its rule
- **WHEN** the `source_rules` step runs
- **THEN** it fails naming the entry and saying to drop it

### Requirement: `testing/FR-064` — test selection, recording and lanes come from the framework package

The test closure, the recorded-pass store, the affected selection, the
recorder, the side-by-side lanes with their retry and the quarantine SHALL
live in `packages/gatehouse` under `Gatehouse.Tests`. They SHALL take a
project's source, test and global-file globs, its serial tags, its store
name and its lane table from `.gatehouse.exs`. Axonn's `.gatehouse.exs`
SHALL keep the store name `axonn-test-passes`, so passes recorded before
the move still select. The recorder SHALL be attached by
`LagrangeTestKit.start/1` when the `gatehouse` dependency is loaded and
`GATEHOUSE_TEST_PASSES` is set. It SHALL be attached by no test helper
loading a file by path.

#### Scenario: Axonn's selection is configured, not coded {#testing/FR-064/S1}
- **WHEN** the root `.gatehouse.exs` is read
- **THEN** its `tests:` entry names the source, test and global globs and the store name `axonn-test-passes`
- **AND** no file under `packages/gatehouse/lib/gatehouse/tests` holds a path regex naming `apps` or `packages`

#### Scenario: the kit attaches the recorder from the dependency {#testing/FR-064/S2}
- **WHEN** `packages/lagrange_test_kit/lib` and every `test/test_helper.exs` under `packages/` are read
- **THEN** none names `ops/lib/test_closure/recorder.ex` or `Ops.TestClosure.Recorder`
- **AND** `LagrangeTestKit` attaches `Gatehouse.Tests.Recorder`, and `packages/lagrange_test_kit/mix.exs` declares `gatehouse` as `optional: true`

#### Scenario: the lane aliases call the package {#testing/FR-064/S3}
- **WHEN** root `mix.exs` is read
- **THEN** `test.affected` runs `gatehouse.affected`, `test.lanes` runs `gatehouse.lanes` and `test.quarantine` runs `gatehouse.quarantine`
- **AND** root `mix.exs` defines no `test_side_by_side`, `retry_failures` or `partitioned` function

### Requirement: `testing/FR-011` — a product test takes a framework form

Each product test file SHALL be classified by the form it uses:
- an examples companion (`use Lagrange.Examples`);
- a derived surface suite;
- a journey (`use LagrangeWeb.Journey`);
- an engine-kit run (`Lagrange.Engine.Test.Case`);
- a port conformance suite;
- a contract grader.

A file in none of these forms is hand-written. Each app's count of
hand-written test files SHALL have a ceiling that only goes down.

#### Scenario: a new hand-written file over the ceiling is refused {#testing/FR-011/S1}
- **WHEN** an app's hand-written count is at its ceiling and a test file using only `ExUnit.Case` is added
- **THEN** the form check fails, naming the file and the app's count and ceiling

#### Scenario: each framework form is recognised {#testing/FR-011/S2}
- **WHEN** a companion, a journey and an engine-kit test are classified
- **THEN** each is reported in its form and none counts as hand-written

### Requirement: `testing/FR-013` — a browser test is a smoke journey

A product test SHALL run in a real browser only as a journey marked
`smoke: true` (`verification/FR-034`). Any other test tagged `:playwright`
SHALL be refused.

#### Scenario: a browser test outside a smoke journey is refused {#testing/FR-013/S1}
- **WHEN** a test module tagged `:playwright` does not use `LagrangeWeb.Journey`
- **THEN** the form check fails, naming the file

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
- **THEN** each row they set up comes from `seed!/2`, and none calls a create action to set up state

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

### Requirement: `testing/FR-012` — each product behaviour is tested once, by the product

Every product test SHALL carry a subject key, and no two product tests
SHALL share one: the product's overlap baseline SHALL be empty. Each app's
count of unkeyed tests SHALL have a ceiling that only goes down. A product
test whose subject key names a framework module SHALL be reported, because
that behaviour belongs to the framework package's tests.

#### Scenario: an unkeyed test over the ceiling is refused {#testing/FR-012/S1}
- **WHEN** an app's unkeyed count is at its ceiling and an unkeyed test is added
- **THEN** the overlap check fails, naming the test

#### Scenario: a product test of a framework module is reported {#testing/FR-012/S2}
- **WHEN** a product test file is keyed `subject: "Lagrange.Engine.Pipeline.run"`
- **THEN** the overlap check reports it as a framework subject in a product tree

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

### Requirement: `testing/FR-065` — a run's files go with the run

When a suite passes a storage root to `LagrangeTestKit.start/1`, the kit SHALL
give the run its own folder under that root, named for the run's OS process,
and SHALL point the suite's storage at it before the first test. Before the
run starts, the kit SHALL remove every run folder under the root whose OS
process is not alive, and every other top-level entry of the root. After the
suite, the run SHALL remove its own folder. The kit SHALL never remove a
folder whose OS process is alive, and a failed removal SHALL not fail the run.

#### Scenario: a run writes under its own folder {#testing/FR-065/S1}
- **WHEN** a suite starts with a storage root
- **THEN** the configured storage root is a folder under it named for this run's OS process

#### Scenario: a dead run's folder is removed at start {#testing/FR-065/S2}
- **WHEN** a suite starts and the root holds a folder for an OS process that is gone
- **THEN** that folder is gone before the first test

#### Scenario: a live run's folder is kept {#testing/FR-065/S3}
- **WHEN** a suite starts and the root holds a folder for an OS process that is alive
- **THEN** that folder and its files are still there after the start

#### Scenario: entries from before run folders are removed {#testing/FR-065/S4}
- **WHEN** a suite starts and the root holds a tenant folder that is not a run folder
- **THEN** that folder is gone before the first test
