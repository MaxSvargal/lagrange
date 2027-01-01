# testing Specification

## Purpose
How a test is written, what it declares and how it runs, and the gates and ratchets that grade tests.

## Requirements

### Requirement: `testing/FR-026` — a test does not scan source

A product or package test SHALL NOT read source files to assert a rule about
them. Such a rule SHALL be a gate step. The product-tests check SHALL refuse
a test that reads a path under `lib/`, `test/` or `dev/` of any app or package,
naming the file and line.

#### Scenario: a source scan in a test is refused {#testing/FR-026/S1}
- **WHEN** an app test calls `File.read!` on a path under `lib/`
- **THEN** the product-tests check fails, naming the test's file and line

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

### Requirement: `testing/FR-023` — a moved test's archived pointer is repaired

When a promotion ledger row names a live test file that no longer exists, and
git history records that path as renamed, `mix fix` SHALL rewrite the row's
live path to the path's latest name. A row whose live file was deleted, or
has no recorded rename, SHALL be left unchanged and stay reported by
`mix openspec.check`.

#### Scenario: a renamed target's pointer is rewritten {#testing/FR-023/S1}
- **WHEN** a ledger row names a live file that was renamed twice in git
- **THEN** `mix fix` rewrites the row's live path to the file's last name, and `mix openspec.check` no longer reports it

#### Scenario: a deleted target's pointer is left for a person {#testing/FR-023/S2}
- **WHEN** a ledger row names a live file that git records as deleted
- **THEN** `mix fix` leaves the row unchanged, and `mix openspec.check` still reports it

### Requirement: `testing/FR-048` — no test asserts a measured duration or reaches a host outside the machine to prove a timeout or an egress rule

A test of an adapter's timeout SHALL assert the timeouts the adapter passes
to its transport and the error it returns for a transport timeout, through
a stub transport, and SHALL NOT assert elapsed wall time. A test of an
egress rule SHALL assert it against a listener on the loopback interface and
SHALL NOT reach a public host. A test that starts processes visible to
other lanes SHALL mark them uniquely for that test, so no other lane's
pattern matches them.

#### Scenario: a timeout is the configured value {#testing/FR-048/S1}
- **GIVEN** each bounded service adapter and a stub transport that records the request options and answers with a transport timeout
- **WHEN** the adapter is called
- **THEN** the recorded `receive_timeout` and `connect_timeout` equal the adapter's declared bound, and the adapter returns its timeout error

#### Scenario: egress is proved on loopback {#testing/FR-048/S2}
- **GIVEN** a loopback listener standing in for an outside host and a network guard that refuses every non-loopback address
- **WHEN** the designer sandbox's egress is exercised against an allowed and a refused target on that listener
- **THEN** the allowed request arrives at the listener, the refused one does not, and no non-loopback address was contacted

#### Scenario: two lanes' slot tests do not touch each other {#testing/FR-048/S3}
- **GIVEN** two concurrent runs of the slot test, each with its own decoys
- **WHEN** each runs its stop script for slot b
- **THEN** each stops only its own decoy, and every other decoy is still alive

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

### Requirement: `testing/FR-005` — shared test support loads no context a test does not use

The case every database test uses SHALL name no product or platform
context. Test data generators SHALL be grouped one module per context, so
a test that builds a tenant loads the tenancy generators and not the
hosting or engine ones. A change to one context's code SHALL select that
context's tests and the tests that use it, not every database test.

#### Scenario: the data case names no context {#testing/FR-005/S1}
- **WHEN** the closure of the shared data case is computed
- **THEN** it holds no source file of the engine, hosting, design, studio or build contexts

#### Scenario: a generator module names only its context and the kernel {#testing/FR-005/S2}
- **WHEN** the files each generator module references directly are listed
- **THEN** every one under `apps/axonn/lib/axonn/` belongs to its own
  context, to accounts or tenancy, or to a rank-0 context of
  `ops/contexts.exs` (`Repo`, `Http`, `Mailer`, `Effects`)

#### Scenario: a hosting change reruns a fraction of the suite {#testing/FR-005/S3}
- **WHEN** the tests affected by a change to the hosting status watcher are selected
- **THEN** fewer than a quarter of all test files are selected

### Requirement: `testing/FR-031` — a tier is declared once and every suite, lane and doc table derives from it

Each tier SHALL be declared once, with its tag, the probe or environment
switch that turns it on, and the lane that runs it. A suite SHALL start by
naming its repos and the tiers it may hold; every tier whose probe or
switch is off SHALL be excluded without a line in the suite's helper. A test
tagged with a tier the registry does not declare SHALL fail before the
suite's first test, naming the declared tiers. The prepush tier lanes and
the tier table in the agent docs SHALL be generated from the registry, and
a gate step SHALL fail when either differs from it. A tier that calls a real
model SHALL be declared with the live lane: it runs only through
`mix test.live`, on request, and no gate lane SHALL hold it.

#### Scenario: a package suite excludes a tier it never wrote {#testing/FR-031/S1}
- **GIVEN** a package suite that names `:integration_cli` among its tiers and whose helper holds no exclusion
- **WHEN** the suite's start options are read with the CLI switch unset, then set
- **THEN** `:integration_cli` is excluded in the first and included in the second, and no test body runs

#### Scenario: an undeclared tier is refused {#testing/FR-031/S2}
- **WHEN** a suite holds a test tagged `:integration_clii`
- **THEN** the run fails before its first test, naming `:integration_clii` and the declared tiers

#### Scenario: the lanes are the registry {#testing/FR-031/S3}
- **WHEN** the prepush tier lanes are listed and compared with the registry
- **THEN** each declared tier with a gate lane has exactly one lane per suite that names it, no lane runs a tier the registry does not declare, and no gate lane holds a live-lane tier such as `:integration_cli`

#### Scenario: the doc table is the registry {#testing/FR-031/S4}
- **GIVEN** the tier table in the agent docs with one row's switch edited by hand
- **WHEN** the gate step runs
- **THEN** it fails naming the row, and its write flag restores the row from the registry

### Requirement: `testing/FR-032` — a grader names the module it reads, and `mix fix` repairs a move or rename

A contract grader that reads source SHALL name the module whose source it
reads, not its path. When a module a grader names is renamed or its file is
moved, `mix fix` SHALL rewrite the grader's reference to the module's new
name through the renames git recorded. A reference with no recorded rename
SHALL be reported, naming the grader and line, and SHALL be left as it is.
A grader whose subject is the file layout MAY keep its paths.

#### Scenario: a grader reads by module {#testing/FR-032/S1}
- **WHEN** a grader asks for the source of a module whose file moved since the grader was written
- **THEN** it reads the module's current file

#### Scenario: a rename is repaired {#testing/FR-032/S2}
- **GIVEN** an open change's grader that names a module, and a commit that renamed that module
- **WHEN** `mix fix` runs
- **THEN** the grader names the new module, and the grader passes again

#### Scenario: an unresolvable reference is reported {#testing/FR-032/S3}
- **GIVEN** a grader that names a module that was deleted, with no recorded rename
- **WHEN** `mix fix` runs
- **THEN** the grader is unchanged, and the output names the grader, its line and the missing module

### Requirement: `testing/FR-033` — a golden set whose replay differs only in volatile fields is re-recorded by `mix fix`

A golden set SHALL list the fields of its manifest that are volatile. When
its replay differs from the committed set only in those fields, `mix fix`
SHALL re-record the set. When any other field differs, `mix fix` SHALL leave
the set unchanged and report each differing field, item and value. The
re-record SHALL need no credential and no network, as the replay does.

#### Scenario: only digests moved {#testing/FR-033/S1}
- **GIVEN** a golden set whose artifacts' content digests changed and whose states, terminal causes and verdicts did not
- **WHEN** `mix fix` runs
- **THEN** the set is re-recorded, and the offline replay passes

#### Scenario: a graded field moved {#testing/FR-033/S2}
- **GIVEN** a golden set whose replayed verdict for one item changed
- **WHEN** `mix fix` runs
- **THEN** the set is unchanged, and the output names the set, the item, the field and both values

### Requirement: `testing/FR-034` — an answer to a gate action no gate declares fails at precommit

A `precommit` step SHALL read each literal action a test passes to the
engine kit's `answer/2,3` or to `Gates.decide/4`, and SHALL resolve it
against the gates of the pipeline the same test binds or runs, or, when the
test names no pipeline, against every declared gate. An action that does not
resolve SHALL fail the step, naming the file, the line, the action and the
gate's declared actions. An answer marked `refuses: true` SHALL be skipped.
The kit's `answer/2,3` SHALL check the parked gate's declared actions before
it decides, and SHALL fail with the same message.

#### Scenario: an undeclared action is named at precommit {#testing/FR-034/S1}
- **GIVEN** a test that runs a pipeline whose one gate declares `:approve` and `:revise`, and answers `:build`
- **WHEN** the step runs
- **THEN** it fails naming the file, the line, `:build`, and `:approve` and `:revise`

#### Scenario: an answer meant to be refused passes {#testing/FR-034/S2}
- **GIVEN** a test that answers `:bogus` with `refuses: true`
- **WHEN** the step runs
- **THEN** it passes

#### Scenario: a computed action is checked at run time {#testing/FR-034/S3}
- **GIVEN** a test that answers a parked gate with an action held in a variable that the gate does not declare
- **WHEN** the test runs
- **THEN** it fails before the engine decides, naming the action and the gate's declared actions

#### Scenario: no raw decide outside the engine's gate tests {#testing/FR-034/S4}
- **WHEN** the step lists `Gates.decide` calls in test files
- **THEN** each is in the engine's own gate tests or in a test kit

### Requirement: `testing/FR-006` — a package's suite runs from the package alone

A framework package (the engine, the platform, model access and the resource
kernel) SHALL carry its own test helper, test repo and fakes. Its tests SHALL
name no module of an umbrella app or of the app's test support. They SHALL
need no `.env` file, no app configuration, no network and no service except
one Postgres, which the test kit starts when none is named
(`testing/FR-063`). Running `mix test` in the package directory on a clean
checkout SHALL pass.

#### Scenario: a package test names no app {#testing/FR-006/S1}
- **WHEN** a framework package's test tree is read
- **THEN** no file names a module under `AxonnWeb`, `AxonnAdminWeb`, `Axonn.DataCase` or `Axonn.TestSupport`, or reads `.env`
- **AND** the package's `mix.exs` depends on no umbrella app

#### Scenario: a package suite passes on its own {#testing/FR-006/S2}
- **WHEN** `mix test` runs in the resource kernel's directory with no database variable set
- **THEN** it exits 0

### Requirement: `testing/FR-007` — package tests name no product

A framework package's tests SHALL count against the framework vocabulary
ceiling (`platform/FR-036`), with a ceiling of zero for every word of the
builder's vocabulary. A test that needs a product SHALL use the fixture
product.

#### Scenario: a builder word in a package test is refused {#testing/FR-007/S1}
- **WHEN** a package test file contains the word "lane"
- **THEN** the vocabulary check fails, naming the file and the word

#### Scenario: today's package tests are clean {#testing/FR-007/S2}
- **WHEN** the vocabulary check reads every framework package's test tree
- **THEN** it counts zero builder words

### Requirement: `testing/FR-008` — package tests are compact

Every test in a framework package SHALL carry one subject key, and no two
tests in a package SHALL share one. Each package SHALL have a ceiling on its
test lines that only goes down. The ceiling is recorded when the package's
tests are rewritten.

#### Scenario: two tests with one subject are refused {#testing/FR-008/S1}
- **WHEN** two tests in one package carry the same subject key
- **THEN** the overlap check fails, naming both tests

#### Scenario: a package over its line ceiling is refused {#testing/FR-008/S2}
- **WHEN** a package's test lines exceed its recorded ceiling
- **THEN** the ceiling check fails, naming the package, the count and the ceiling

### Requirement: `testing/FR-009` — package tests give the same outcome every run

A framework package's tests SHALL NOT sleep. Time SHALL come from a clock
the test controls, and a wait SHALL be a message or a bounded poll. A test
that is not `async: true` SHALL state why on the line above its `use`. A
package's count of synchronous tests SHALL have a ceiling that only goes
down. A repeat check SHALL run a package's suite several times with random
seeds and report every test whose outcome differed between runs.

#### Scenario: a sleeping test is refused {#testing/FR-009/S1}
- **WHEN** a package test calls `Process.sleep` or `:timer.sleep`
- **THEN** the determinism check fails, naming the file and line

#### Scenario: an unexplained synchronous test is refused {#testing/FR-009/S2}
- **WHEN** a package test file uses `async: false` with no `# Sync:` reason above its `use`
- **THEN** the determinism check fails, naming the file

#### Scenario: a test whose outcome depends on the seed is reported {#testing/FR-009/S3}
- **WHEN** the repeat check runs a suite holding a test that passes or fails by the seed's order
- **THEN** it reports that test, with a seed that fails it

### Requirement: `testing/FR-010` — package tests hold nothing private

No test, fixture or support file of a framework package SHALL contain an
absolute local path, a private host name, a personal e-mail address or a
credential. A check SHALL refuse one, naming the file and line. Fixtures use
reserved example domains and generated values.

#### Scenario: a local path in a fixture is refused {#testing/FR-010/S1}
- **WHEN** a package fixture contains `/Users/someone/project`
- **THEN** the private-content check fails, naming the file and line

#### Scenario: today's package trees are clean {#testing/FR-010/S2}
- **WHEN** the private-content check reads every framework package's test tree
- **THEN** it reports nothing

### Requirement: `testing/FR-059` — a ceiling or baseline overflow is reported and never fails a gate

Every `*.ceiling` file and every `ops/baselines/*.tsv` file, with
`surface.baseline`, `docs/agents/rules.count` and the byte and unenforced
ceilings of the agent docs, holds a measured number. When a measure is over
its row or has no row, `precommit`, `prepush` and `mix openspec.check` SHALL
print it as a finding, SHALL end that step `warned`, and SHALL NOT fail the
gate for it. A reviewer reads the findings
and decides; a gate SHALL NOT block on a ceiling. The rows SHALL keep
recording the measure and SHALL fall when a gate writes them. A raised value
or a new row SHALL need no trailer, annotation or exempt row, and no count of
raising commits SHALL be checked.

A check that grades correctness SHALL keep failing: compile, format, credo,
tests, OpenSpec structure, telemetry declarations, the tier table, source
reads, framework subjects, forbidden domain edges, uncited or dangling doc
rules. A debt row past its end date or without an owner (`testing/FR-929`)
SHALL fail too: its date is a person's commitment, not a measure.

#### Scenario: an app's counts over their rows are reported {#testing/FR-059/S1}
- **GIVEN** an app whose `slow` and `support_lines` rows are below their measured counts
- **WHEN** the product tests are checked
- **THEN** both findings are marked reported, the step ends `warned` without failing the gate, and the report names each count and row

#### Scenario: a package's counts over their rows are reported {#testing/FR-059/S2}
- **GIVEN** a package whose `lines` row is below its measured test lines
- **WHEN** the package tests are checked
- **THEN** the finding is marked reported, and the step ends `warned` without failing the gate

#### Scenario: a rule still fails {#testing/FR-059/S3}
- **GIVEN** a doc rule with no citation and an `(unenforced)` count over its ceiling
- **WHEN** `docs.rules` runs
- **THEN** the uncited rule is an error and the count is a printed note

#### Scenario: a domain edge over its baseline is reported {#testing/FR-059/S4}
- **GIVEN** an edge whose measured count is above its baseline row
- **WHEN** the domain graph is checked
- **THEN** the verdict is `warned` and the report names the edge as reported, not failing

#### Scenario: a raised value needs no reason {#testing/FR-059/S5}
- **WHEN** `mix openspec.check` lists its checks
- **THEN** neither "ratchet raises explained" nor "ratchet raise counts" is among them, and no `Ratchet-Raise:` trailer is read anywhere

#### Scenario: an expired debt row still fails {#testing/FR-059/S6}
- **GIVEN** a debt row whose end date has passed and a limit row below its measured count
- **WHEN** the gate runs
- **THEN** the debt row fails the step, and the limit row is only reported

### Requirement: `testing/FR-001` — a test file's closure is what can change its outcome

Every test file under `apps/*/test` and `packages/*/test` SHALL have a
closure: the set of repository files whose change can change the file's
outcome. The closure SHALL hold the test file, its app's
`test/test_helper.exs`, every source file defining a module either of them
references (test support included), and, transitively, every source file
defining a module those reference. A reference to a port
listed in `ops/ports.exs` SHALL add the port's file and the file of the
implementation the test environment configures for it, and SHALL NOT add
the port's other implementations. Every closure SHALL hold `mix.lock`,
every file under `config/`, every migration, the lane table, the tier
registry and the `tests:` settings of the gate configuration.

#### Scenario: the closure follows references {#testing/FR-001/S1}
- **WHEN** a test references module A, A references B, and nothing references C
- **THEN** the test's closure holds A's and B's files and not C's

#### Scenario: a port is crossed only to its configured implementation {#testing/FR-001/S2}
- **WHEN** a test references a port whose test-environment implementation is F, and the port has another implementation R
- **THEN** the closure holds the port's file and F's file, and not R's

#### Scenario: configuration and migrations are in every closure {#testing/FR-001/S3}
- **WHEN** any test's closure is computed
- **THEN** it holds `mix.lock`, every file under `config/` and every migration

#### Scenario: a module the helper calls {#testing/FR-001/S4}
- **GIVEN** an app whose `test/test_helper.exs` calls a test kit module that none of its test files references, and a second app whose helper does not call it
- **WHEN** that module's file changes
- **THEN** every test file of the first app is selected, and no test file of the second app is selected for it

#### Scenario: the lane table and tier registry {#testing/FR-001/S5}
- **WHEN** `ops/lib/lanes.ex`, `packages/lagrange_test_kit/lib/lagrange_test_kit/lanes.ex` or `ops/tiers.exs` changes
- **THEN** every test file is selected

#### Scenario: the gate configuration {#testing/FR-001/S6}
- **WHEN** `.gatehouse.exs` changes outside its `tests:` settings
- **THEN** a test file is selected only when its closure holds `.gatehouse.exs` through a reference of its own

### Requirement: `testing/FR-002` — the affected run is the tests whose closure changed

`mix test.affected --since <ref>` SHALL run exactly the test files whose
closure holds a file changed between `<ref>` and the working tree, each
in its own app, in the lanes `mix test.lanes` uses. A changed file that is
in no closure SHALL select nothing. With `--explain`, the task SHALL print,
for each selected file, one changed file that selected it. With
`--dry-run`, it SHALL print the selection and run nothing.

#### Scenario: a platform change selects only what loads it {#testing/FR-002/S1}
- **WHEN** the only changed file defines a platform module that one test references and another does not
- **THEN** the first test is selected and the second is not

#### Scenario: a configuration change selects everything {#testing/FR-002/S2}
- **WHEN** a file under `config/` changed
- **THEN** every test file is selected

#### Scenario: a file no closure holds selects nothing {#testing/FR-002/S3}
- **WHEN** the only changed file is a document under `docs/`
- **THEN** no test file is selected

#### Scenario: the explanation names the cause {#testing/FR-002/S4}
- **WHEN** a test is selected with `--explain`
- **THEN** its line names a changed file in its closure

### Requirement: `testing/FR-003` — a pass is recorded under the closure's content

A test file's key SHALL be a hash over the sorted paths and contents of
its closure. When a test file passes with no failure, its key SHALL be
recorded in a store under the repository's git common directory, shared
by every worktree. A `machine_global` file SHALL be recorded the same way.
A failure and a skip of the whole file SHALL NOT be recorded as a pass;
an interrupted run SHALL record only the files it finished
(`testing/FR-2045`). A file every test of which the run excluded or skipped
SHALL be recorded as a skip instead. `mix test.affected` with no `--since`
SHALL run every test file whose key has neither a recorded pass nor a
recorded skip. `mix prepush`'s suite step SHALL run that selection.

#### Scenario: a recorded pass is not rerun {#testing/FR-003/S1}
- **WHEN** a test file passed and nothing in its closure changed since
- **THEN** `mix test.affected` does not select it

#### Scenario: a change outside the closure keeps the pass {#testing/FR-003/S2}
- **WHEN** a test file passed and a file outside its closure changed
- **THEN** its key is unchanged and it is not selected

#### Scenario: a failure is never recorded {#testing/FR-003/S3}
- **WHEN** a test file fails
- **THEN** no pass is recorded under its key and it is selected again

#### Scenario: another worktree's pass counts {#testing/FR-003/S4}
- **WHEN** a test file passed in one worktree and a second worktree holds the same closure contents
- **THEN** the second worktree does not select it

#### Scenario: a machine-global pass is not rerun {#testing/FR-003/S5}
- **WHEN** a `machine_global` test file passed and nothing in its closure changed since
- **THEN** `mix test.affected` does not select it

### Requirement: `testing/FR-004` — a closure that missed a file is reported

`mix test.lanes --full` SHALL run every test file, record its passes, and
report each test file that failed under a key that already had a recorded
pass, naming the file as a closure miss. A closure miss SHALL fail the run.

#### Scenario: a stale pass is reported as a miss {#testing/FR-004/S1}
- **WHEN** a full run fails a test file whose key has a recorded pass
- **THEN** the run reports that file as a closure miss and fails

### Requirement: `testing/FR-016` — every spec scenario is linked to a live test

A scenario SHALL be linked when a test in an app or package test tree carries
a subject key equal to the scenario's id, or starting with the id followed by
`/`. A test MAY carry a list of keys; each key links its scenario. Tests in
archived changes do not link anything.

A scenario in a living spec with no linked test SHALL be reported, unless the
unlinked-scenario baseline holds its id. That baseline SHALL only shrink:
- a baselined scenario that becomes linked is reported until its row is
  removed;
- a row for a scenario no living spec holds is reported until it is removed.

A test key whose leading segments name a scenario or requirement id that no
living spec and no active change holds SHALL be reported.

#### Scenario: an unlinked new scenario is reported {#testing/FR-016/S1}
- **WHEN** a living spec holds a scenario no test key names and the baseline does not list it
- **THEN** the link check fails, naming the scenario id and its spec file

#### Scenario: a behaviour suffix links the scenario {#testing/FR-016/S2}
- **WHEN** a live test is keyed `<scenario id>/<behaviour>`
- **THEN** the scenario counts as linked and is not reported

#### Scenario: a linked scenario leaves the baseline {#testing/FR-016/S3}
- **WHEN** the baseline lists a scenario that a live test now names
- **THEN** the link check fails, asking for the row to be removed

#### Scenario: a key naming a removed scenario is reported {#testing/FR-016/S4}
- **WHEN** a test is keyed with a scenario id that no living spec and no active change holds
- **THEN** the link check fails, naming the test's file, line and key

#### Scenario: an archived contract test links nothing {#testing/FR-016/S5}
- **WHEN** the only test naming a scenario sits in an archived change's contract directory
- **THEN** the scenario is reported as unlinked

#### Scenario: a list of keys links every scenario in it {#testing/FR-016/S6}
- **WHEN** one live test is keyed with a list of two scenario ids
- **THEN** both scenarios count as linked and neither is reported as held by two tests

### Requirement: `testing/FR-017` — a subject key names something real

The subject of a test key is its leading part: a scenario or requirement
id, or a module name optionally followed by `.fun` and `/arity`. A `#` and
everything after it, or a `/` followed by anything other than an arity,
begins the behaviour. The subject SHALL be one of:
- a scenario or requirement id held by a living spec or an active change;
- a module defined in an app's or package's `lib` or `test/support` source;
- `Module.fun`, naming a public function that module defines at any arity;
- `Module.fun/arity`, naming a public function that module defines at that
  arity.

Any other subject SHALL be reported. Reported subjects are fixed in the test
tree, not baselined.

#### Scenario: a subject naming no module is reported {#testing/FR-017/S1}
- **WHEN** a test is keyed `Axonn.Studio.NoSuchThing/renders-the-pane`
- **THEN** the subject check fails, naming the test's file, line and subject

#### Scenario: a function subject must exist at its arity {#testing/FR-017/S2}
- **WHEN** a test is keyed `Axonn.Studio.Pane.render/3/draws-the-title` and the module defines only `render/2`
- **THEN** the subject check fails, naming the missing function and arity

#### Scenario: a module, function and scenario subject all pass {#testing/FR-017/S3}
- **WHEN** tests are keyed by a defined module, by `Module#case`, by one of its public functions with and without its arity, and by a living scenario id
- **THEN** the subject check reports none of them

### Requirement: `testing/FR-018` — a scenario becomes a failing test skeleton

For a scenario id held by a living spec or an active change, the project
SHALL print a test whose subject key is that id and whose name is the
scenario's title. When an action is named, it SHALL print an
examples-companion example instead of a plain test. The skeleton SHALL fail
until its body is written. It SHALL NOT derive the expected outcome from the
code under test.

#### Scenario: the skeleton is keyed and fails {#testing/FR-018/S1}
- **WHEN** the skeleton is printed for `routing/FR-001/S1` and run unchanged
- **THEN** its key is `routing/FR-001/S1`, its name is the scenario's title, and the test fails saying its body is not written

#### Scenario: an unknown scenario prints nothing {#testing/FR-018/S2}
- **WHEN** a skeleton is asked for an id no spec holds
- **THEN** the task exits non-zero naming the id and prints no test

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

### Requirement: `testing/FR-072` — prepush runs independent steps at the same time and reports as a serial run would

Prepush SHALL start a step as soon as every step whose result it reads has
finished, rather than after the step listed before it. A step SHALL NOT run
a test file that a concurrent step is running in the same prepush. Prepush
SHALL report every step's failures, SHALL exit non-zero when any step
failed, and SHALL print each step's own time and the run's total.

#### Scenario: independent steps overlap {#testing/FR-072/S1}
- **GIVEN** two steps that read no result of each other, each taking at least one second
- **WHEN** prepush runs them
- **THEN** their running intervals overlap, and the total is less than the sum of the two

#### Scenario: every failure is reported {#testing/FR-072/S2}
- **GIVEN** two concurrent steps that both fail
- **WHEN** prepush finishes
- **THEN** it exits non-zero and names both steps' failures

#### Scenario: a file is not run by two concurrent steps {#testing/FR-072/S3}
- **WHEN** the repeat step and the affected step run at the same time
- **THEN** no test file appears in both steps' selections

### Requirement: `testing/FR-073` — prepush records passes under the tree it started on

Prepush SHALL compute every pass key from the tree as it was when prepush
started, and every step SHALL read that one set of keys. A file whose
closure changed on disk while prepush ran SHALL get no recorded pass from
that run, and prepush SHALL name it at the end. The change SHALL NOT fail
the run.

#### Scenario: a file edited during prepush is named and not recorded {#testing/FR-073/S1}
- **GIVEN** a prepush whose first step is running
- **WHEN** a test file in the selection is edited before prepush ends
- **THEN** prepush names that file at the end, its pass is not recorded, and the other files' passes are

#### Scenario: steps share one set of keys {#testing/FR-073/S2}
- **GIVEN** a file that the repeat step recorded as passing in this prepush
- **WHEN** the affected step selects files in the same prepush
- **THEN** that file is not selected

### Requirement: `testing/FR-074` — a test held by a tier's gate lane runs once per prepush

A test tagged with a tier that has a gate lane SHALL run in that lane and
SHALL NOT also run in the plain or machine-global lanes of the same prepush.

#### Scenario: a tier test is not in the plain pool {#testing/FR-074/S1}
- **GIVEN** a test file tagged `:integration_reference`, and the gate lanes listed for a prepush
- **WHEN** the plain and machine-global lanes' files are listed
- **THEN** the file is in none of them, and it is in the `integration_reference` tier lane

### Requirement: `testing/FR-076` — the platform kit settles a package's background jobs in one call

The platform test kit SHALL run, in one call, the jobs that the calling
test's work left on the platform package's queues, including jobs those
jobs enqueue on another of its queues. It SHALL NOT run a job scheduled
for later than the test's clock. When the call's deadline passes with
jobs still left, it SHALL fail naming the queues and the workers left.

#### Scenario: chained platform jobs settle in one call {#testing/FR-076/S1}
- **GIVEN** a test whose work enqueues a job on one platform queue, and that job enqueues another on a second platform queue
- **WHEN** the test calls the platform kit's settle once
- **THEN** both jobs have run, and the outcome they record is visible to the test

#### Scenario: a scheduled job stays scheduled {#testing/FR-076/S2}
- **GIVEN** a platform job scheduled one hour after the test's clock
- **WHEN** the test calls the platform kit's settle
- **THEN** that job has not run

#### Scenario: a job that never finishes is named {#testing/FR-076/S3}
- **GIVEN** a platform job that re-enqueues itself on every run
- **WHEN** the test calls the platform kit's settle with a 200 ms deadline
- **THEN** the call fails, naming the queue and the worker left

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

### Requirement: `testing/FR-079` — the repeat check runs the branch's own tests after the suites and tells load from order

`prepush`'s product repeat check SHALL select only the product test files
that the branch adds or changes against its merge-base with `origin/main`.
It SHALL run after `test.affected`, `test.contracts` and `test.tiers`, and
none of those SHALL wait on it.

Before it reports a test whose outcome differed between seeds, it SHALL
run that test's file alone with the seed under which the test failed:

- If the test fails alone, it SHALL be reported as depending on the seed, with that seed (`testing/FR-015`).
- If the test passes alone, it SHALL be reported as load-sensitive, naming its failed assertion. The step SHALL NOT fail on that report, and the file SHALL NOT be recorded as steady.

#### Scenario: a test file the branch did not touch is not repeated {#testing/FR-079/S1}
- **WHEN** the branch changes one product test file and one `lib` module that 200 other test files load
- **THEN** the repeat check runs that one test file and no other

#### Scenario: a flake in the repeat check does not skip the suites {#testing/FR-079/S2}
- **WHEN** the repeat check fails in a prepush run
- **THEN** `test.affected`, `test.contracts` and `test.tiers` have already run and report their own result, not "skipped"

#### Scenario: a test that passes alone is reported as load-sensitive {#testing/FR-079/S3}
- **WHEN** a test fails under one seed because a timeout ran out, and passes when its file runs alone with that seed
- **THEN** the repeat check reports it as load-sensitive with its assertion, does not report it as depending on the seed, and does not fail

#### Scenario: a test that fails alone is reported with its seed {#testing/FR-079/S4}
- **WHEN** a test fails under one seed and fails again when its file runs alone with that seed
- **THEN** the repeat check fails and names the test and the seed

### Requirement: `testing/FR-080` — a promoted grader is a ledger row, not an archived copy

The promotion ledger SHALL hold one row per promoted contract test. Each row
SHALL give the archived change, the test's path within that change, and the
live test file that now grades its behaviour. An archived change SHALL keep
no `contract/` directory. Its `contract.yaml` SHALL remain.

`mix openspec.check` SHALL fail, naming each offending row or path, when:
- a `test:` path under `contract/` in an archived change's `contract.yaml` has
  no row;
- a row's live test file does not exist;
- a row's archived change directory does not exist;
- two rows share an archived change and test path;
- any file remains under an archived change's `contract/` directory.

#### Scenario: a declared test with a resolving row passes {#testing/FR-080/S1}
- **GIVEN** an archived change whose `contract.yaml` declares `test: contract/a_test.exs`, and no `contract/` directory
- **WHEN** the ledger has a row for that change and `contract/a_test.exs` naming a live test file that exists
- **THEN** the archived-scenarios step of `mix openspec.check` passes

#### Scenario: a declared test with no row fails, named {#testing/FR-080/S2}
- **WHEN** an archived `contract.yaml` declares `test: contract/a_test.exs` and the ledger has no row for it
- **THEN** the step fails, naming the archived change and `contract/a_test.exs`

#### Scenario: a row naming a missing live test fails, named {#testing/FR-080/S3}
- **WHEN** a ledger row names a live test file that does not exist
- **THEN** the step fails, naming the row and the missing path

#### Scenario: a file left in an archived contract directory fails {#testing/FR-080/S4}
- **WHEN** a file exists under `openspec/changes/archive/<change>/contract/`
- **THEN** the step fails, naming the file

#### Scenario: a row for an archived change that does not exist fails {#testing/FR-080/S5}
- **WHEN** a ledger row names an archived change directory that does not exist
- **THEN** the step fails, naming the row

#### Scenario: two rows with one key fail {#testing/FR-080/S6}
- **WHEN** two ledger rows name the same archived change and test path
- **THEN** the step fails, naming the key

### Requirement: `testing/FR-084` — a rule decidable from one module's declaration is a compile-time verifier

A rule that decides, from one module's DSL declaration alone, whether
that declaration is allowed SHALL be enforced by a verifier of the DSL
that declares it. A declaration breaking it SHALL fail compilation with a
message naming the module, the DSL path and the fix. The rule's test SHALL
assert the refusal on a fixture module and the acceptance of a valid one.

#### Scenario: a breaking declaration fails to compile with its fix {#testing/FR-084/S1}
- **GIVEN** a rule moved into a verifier
- **WHEN** a module declares what the rule forbids and is compiled
- **THEN** compilation fails naming the module, the DSL path and the fix

#### Scenario: the verifier's test uses fixtures {#testing/FR-084/S2}
- **WHEN** the verifier's test runs
- **THEN** it compiles one fixture that breaks the rule and sees the refusal, and one that keeps it and sees it compile, without reading any other module of the tree

### Requirement: `testing/FR-085` — tests that enforce a declaration rule from outside are counted and only fall

A check SHALL list each test file that reads a module's DSL introspection
or scans source syntax to enforce a declaration rule and is not a
verifier's fixture test, against a baseline. A file not in the baseline
and a baseline row whose file no longer enforces a rule from outside
SHALL be reported. The check SHALL never fail a gate.

#### Scenario: a new rule test is reported {#testing/FR-085/S1}
- **WHEN** a new test file enforces a declaration rule by introspection and the baseline does not list it
- **THEN** the check reports the file and passes

#### Scenario: a moved rule leaves the baseline {#testing/FR-085/S2}
- **WHEN** a baselined file's rule moves into a verifier and the file is deleted
- **THEN** the check reports the stale row until it is removed, and passes

### Requirement: `testing/FR-295` — the products are built at Lagrange HEAD

Each product named in the canary file SHALL be built against a Lagrange
commit by fetching its dependencies and compiling it with warnings as
errors, stopping that product at the first of the two that fails. After a
clean compile it SHALL run the product's precommit gate and its test suite,
each whatever the other's result, and the result SHALL name every failed step
and the Lagrange commit. A product the canary file declares blocking SHALL be
built before a push to main against the checkout being pushed, and SHALL fail
the push when it fails or cannot be fetched. Every other product SHALL be
built by a host after the push lands, against the commit that landed
(`deployment/FR-418`), and reported there (`deployment/FR-419`); its failure
SHALL NOT fail or hold any push. The push gate (`mix prepush`) SHALL build,
fetch and run no product that is not blocking; besides the blocking builds,
the only canary check it keeps is the removed-package refusal
(`testing/FR-1043`).

#### Scenario: a broken product is reported {#testing/FR-295/S1}
- **WHEN** a framework change makes a non-blocking product fail to compile
- **THEN** the host's report prints that product, the failing step and the Lagrange commit, and no push is held

#### Scenario: healthy products pass {#testing/FR-295/S2}
- **WHEN** every product compiles and passes its precommit and its test suite
- **THEN** the report holds an `ok` line per product

#### Scenario: a failed check does not hide the suite {#testing/FR-295/S3}
- **WHEN** a product's precommit fails on a check and its test suite also fails
- **THEN** the result names both the precommit's failed check and `test`, prints the tail of each output, and, for a non-blocking product, no push is held

#### Scenario: a blocking product fails the push {#testing/FR-295/S4}
- **GIVEN** the canary file declares a product `blocking: true`
- **WHEN** that product fails a step, or cannot be fetched, in `mix prepush`
- **THEN** the `canary` step fails, naming the product, its step and the Lagrange commit

#### Scenario: a prepush builds only the blocking products {#testing/FR-295/S8}
- **GIVEN** a canary file naming one blocking product and two others, and a pushed range that removes no package
- **WHEN** the `canary` step of `mix prepush` runs
- **THEN** it builds the blocking product only, fetches, compiles and tests neither of the others, and runs no `mix` command in their directories

#### Scenario: the landed commit is built where it landed {#testing/FR-295/S9}
- **GIVEN** a landed commit, a blocking product, and a non-blocking product that fails
- **WHEN** `mix lagrange.canary --landed SHA --host` runs
- **THEN** it builds the non-blocking product in a detached worktree of that commit, does not build the blocking product, prints the product's line with the commit, and returns the failure to its caller without raising

#### Scenario: the push gate prints no landed-canary line {#testing/FR-295/S10}
- **GIVEN** an earlier landed commit whose canary failed
- **WHEN** `mix prepush` starts
- **THEN** it prints no canary line about that commit and reads no catch-ledger row for it

### Requirement: `testing/FR-296` — every isolated resource is proven across tenants

The test kit SHALL provide a helper that, for every resource of the given
domains declaring tenant isolation, seeds a row in one tenant and asserts
that no read action run for another tenant returns it and that no update
or destroy for another tenant changes it. A leak SHALL fail naming the
resource and the action. A resource the helper cannot seed SHALL be
reported as skipped, by name.

A resource SHALL count as declaring tenant isolation when it declares Ash
multitenancy, by attribute or by context, as well as when it declares the
tenant isolation section. A caller MAY name the resources to prove
instead of the domains. A run that checks no action SHALL fail, naming
the domains and each skipped resource with its reason (`verification/FR-006`).

A read action that, run for a tenant with that tenant's scope, does not
return the row seeded for that tenant SHALL fail the helper, naming the
resource and the read, unless the caller names the resource in `skip:`
with a reason.

#### Scenario: a leaking read fails {#testing/FR-296/S1}
- **WHEN** a resource's read action loses the tenant filter
- **THEN** the helper fails naming that resource and action

#### Scenario: an isolated domain passes {#testing/FR-296/S2}
- **WHEN** every isolated resource's actions keep the tenant
- **THEN** the helper passes and lists any skipped resource

#### Scenario: attribute multitenancy without the section is proven {#testing/FR-296/S3}
- **GIVEN** a domain whose resources declare `multitenancy strategy: :attribute` and no tenant isolation section
- **WHEN** the helper runs over it, and again after one resource's read action loses the tenant filter
- **THEN** the first run lists each resource's read, update and destroy as checked, and the second fails naming that resource and action

#### Scenario: a proof over nothing fails {#testing/FR-296/S4}
- **GIVEN** a domain with no tenant-scoped resource, and another whose every resource is skipped
- **WHEN** the helper runs over each
- **THEN** both runs fail, the first naming the domain and the second naming each resource with its skip reason

#### Scenario: named resources {#testing/FR-296/S5}
- **GIVEN** a domain with tenant-scoped resources R1 and R2
- **WHEN** the helper runs with `resources: [R1]`
- **THEN** it proves R1's actions and none of R2's

#### Scenario: a read that hides its own tenant's row fails {#testing/FR-296/S6}
- **GIVEN** a tenant-scoped resource whose read policy admits only another tenant's rows
- **WHEN** the helper runs over it, and again with the resource named in `skip:` with a reason
- **THEN** the first run fails naming the resource and its read, and the second lists the resource as skipped with that reason

### Requirement: `testing/FR-301` — the codemap table is generated

The codemap's package and context table SHALL be generated from the
project's packages, domains, layers and moduledocs, and the gate SHALL
report the table when it differs from a fresh generation.

#### Scenario: a new context appears in the map {#testing/FR-301/S1}
- **WHEN** a context is added and `--write` runs
- **THEN** the table has its row with path, layer and first moduledoc sentence

#### Scenario: a stale table is reported {#testing/FR-301/S2}
- **WHEN** a context is renamed without `--write`
- **THEN** `--check` reports the stale row

### Requirement: `testing/FR-298` — requirement ids cited in source are held by a spec

The OpenSpec check SHALL count, per namespace, the requirement ids cited in
tracked source that no living spec, active change or upstream spec holds,
and SHALL fail when a namespace's count exceeds its committed ceiling. The
next-id allocator SHALL never answer a number that tracked source cites.

#### Scenario: a new unheld citation fails {#testing/FR-298/S1}
- **WHEN** a source file cites a requirement id no spec holds, raising its namespace's count above the ceiling
- **THEN** the check fails naming the file and the id

#### Scenario: allocation skips a cited number {#testing/FR-298/S2}
- **WHEN** source cites `deployment/FR-075` and no spec holds it
- **THEN** the next deployment id is above every cited and held number

### Requirement: `testing/FR-299` — complexity is ratcheted per package

The gate SHALL measure, per package, modules over 400 lines, functions over
40 lines, moduledocs over 15 lines, application config keys read,
environment variables read, and behaviours with one implementation and no
test double, and SHALL report each measure above its committed ceiling,
naming the files. Writing the ceiling SHALL only lower it.

#### Scenario: a module grows past the ceiling {#testing/FR-299/S1}
- **WHEN** a commit makes one more module exceed 400 lines than the ceiling allows
- **THEN** the step reports the measure and names the module

#### Scenario: writing never raises {#testing/FR-299/S2}
- **WHEN** `--write` runs while a measure is above its row
- **THEN** the row keeps its value

### Requirement: `testing/FR-297` — dependency advisories are reported against an accepted list

The gate SHALL report, and SHALL NOT fail on, any advisory or retired package
in the project's locked dependencies that the committed accepted list does
not name, naming the package, the advisory and the in-range version that
clears it when one exists. It SHALL fail on an accepted row without a
package and a reason. An accepted row whose advisory no longer applies SHALL
be reported as stale.

#### Scenario: a new advisory fails {#testing/FR-297/S1}
- **WHEN** a locked package gains an advisory not on the accepted list
- **THEN** the step passes reporting the package and the advisory

#### Scenario: an accepted advisory passes {#testing/FR-297/S2}
- **WHEN** the only advisories are on the accepted list
- **THEN** the step passes and prints the accepted count

### Requirement: `testing/FR-307` — declared and used registry keys agree

The gate SHALL compare, for Oban queues, config keys, runtime environment
variables and test subjects, the keys each registry declares with the keys
code uses, SHALL fail on a key declared and never used or used and never
declared unless the baseline holds it, and SHALL fail on a worker that
runs on a queue only another extension declares.

#### Scenario: a worker on another extension's queue fails {#testing/FR-307/S1}
- **WHEN** a platform worker declares `queue: :hosting_reconcile` and only the hosting extension declares that queue
- **THEN** the step fails naming the worker and both extensions

#### Scenario: a key set and never read fails {#testing/FR-307/S2}
- **WHEN** `config/config.exs` sets a key no code reads
- **THEN** the step fails naming the key and its location

#### Scenario: an env var missing from the template fails {#testing/FR-307/S3}
- **WHEN** `runtime.exs` reads an env var the env template does not list
- **THEN** the step fails naming the variable

#### Scenario: a test of a deleted module fails {#testing/FR-307/S4}
- **WHEN** a test file names a module that is no longer compiled
- **THEN** the step fails naming the file and the module

### Requirement: `testing/FR-291` — the surface gate counts every configuration and OS-environment read

The `package_surface` step SHALL count a package's reads through its config
wrapper as configuration reads, and SHALL report, by file and line, each
OS-environment read in a package's `lib/` outside the exempt paths that
`platform/FR-070` names.

#### Scenario: a wrapper read is counted {#testing/FR-291/S1}
- **WHEN** a package module reads a key through `Lagrange.Config.get_env/3`
- **THEN** the step's env rows for that package include the key

#### Scenario: a runtime OS read is reported {#testing/FR-291/S2}
- **WHEN** a module under `packages/lagrange_kernel/lib/lagrange/` calls `System.get_env/1`
- **THEN** the step reports the file, the line and the variable

#### Scenario: a read inside a string or an exempt path is not reported {#testing/FR-291/S3}
- **WHEN** `System.get_env/1` appears only inside a heredoc of a raise message, as in `accounts/identity_url.ex`, or in `packages/lagrange_kernel/lib/mix/tasks/lagrange.db.preflight.ex`
- **THEN** the step reports no OS-env read for either file

### Requirement: `testing/FR-303` — a stale baseline or ceiling row fails the gate

Every gatehouse step that reads a baseline or a ceiling SHALL fail on a row
that no longer holds, naming it: a baseline row whose subject is gone or
whose recorded violation is gone, and a ceiling row whose path is gone.
Rewriting with `--write` SHALL drop such rows and leave every other row
unchanged. Rows of kinds that record history SHALL not be judged.

#### Scenario: a deleted function's row fails {#testing/FR-303/S1}
- **WHEN** `surface.baseline` lists `Lagrange.Billing.account_for/1` and no module defines it
- **THEN** `package_surface` fails naming the row

#### Scenario: a fixed violation's row fails {#testing/FR-303/S2}
- **WHEN** a row records `unused` for a function another package now calls
- **THEN** the step fails naming the row and the calling module

#### Scenario: a ceiling for a missing path fails {#testing/FR-303/S3}
- **WHEN** a ceiling row names a path that does not exist
- **THEN** the step fails naming the row

#### Scenario: rewriting drops stale rows only {#testing/FR-303/S4}
- **WHEN** `--write` runs on a file holding one stale row and one current row
- **THEN** the stale row is gone and the current row is unchanged

### Requirement: `testing/FR-305` — public functions are classified by compiler caller data

The surface step SHALL classify every public function from the compiler's
call data as dead, test-only, own-package, cross-package, product or
callback. The baseline SHALL hold only dead, test-only and product rows and
the own-package rows it held when this requirement landed; any other
documented own-package function SHALL be hidden from the documented API, or
the step SHALL fail naming it. A product row SHALL keep its class when no
product checkout is present, reported as unverified. The rows that fail the
step SHALL be judged from the tree alone: a row only a product checkout
contradicts SHALL be reported and SHALL NOT fail the step, so one tree gets one
verdict whatever an earlier run left on disk.

#### Scenario: an aliased call counts {#testing/FR-305/S1}
- **WHEN** another package calls a function only through an `alias`
- **THEN** the function is cross-package and has no baseline row

#### Scenario: an own-package function must be hidden {#testing/FR-305/S2}
- **WHEN** a documented public function is called only inside its package
- **THEN** the step fails naming it and suggesting `@doc false`

#### Scenario: a behaviour callback is not dead {#testing/FR-305/S3}
- **WHEN** a function implements a behaviour listed in `callbacks:` and has no caller
- **THEN** it is a callback and has no baseline row

#### Scenario: a product checkout leaves the verdict alone {#testing/FR-305/S4}
- **WHEN** a product checkout starts calling a function the baseline holds as dead, and stops calling one it holds as product
- **THEN** the step passes, as it does with no checkout, and reports both rows; a row naming a function the tree no longer defines still fails it

### Requirement: `testing/FR-306` — a new uncalled public function fails at the commit that adds it

The pre-commit gate SHALL fail on an added public function with no caller
in library code outside its module unless it implements a callback, is
hidden from the documented API, or is named in the package's usage rules,
and SHALL fail on an added zero-arity function returning a bare module
attribute that only tests call, each with a fix hint.

#### Scenario: an uncalled new function fails {#testing/FR-306/S1}
- **WHEN** a diff adds `def thresholds, do: @thresholds` called only from a test
- **THEN** precommit fails naming the function and the hint

#### Scenario: a called new function passes {#testing/FR-306/S2}
- **WHEN** the same diff adds a caller in another module's `lib/` code
- **THEN** the rule passes

#### Scenario: existing code is not judged {#testing/FR-306/S3}
- **WHEN** a diff touches a file with an old uncalled public function and adds none
- **THEN** the rule passes

### Requirement: `testing/FR-293` — a product's references to internal framework modules only fall

The gate SHALL count the distinct framework modules a product names whose
tier is internal, and SHALL fail when the count exceeds the product's
committed ceiling, naming each new module and the file that names it. When
the count falls below the ceiling, the gate SHALL pass and print the lower
ceiling to commit.

#### Scenario: a new internal reference fails {#testing/FR-293/S1}
- **WHEN** a product file names an internal framework module not named before, raising the count above the ceiling
- **THEN** the gate fails naming that module and file

#### Scenario: a falling count passes {#testing/FR-293/S2}
- **WHEN** a product stops naming an internal module
- **THEN** the gate passes and prints the lower ceiling

#### Scenario: a missing ceiling file fails with the count to commit {#testing/FR-293/S3}
- **WHEN** the gate runs in a product with no ceiling file at the given path
- **THEN** it fails naming the path and today's count

#### Scenario: a swap at equal count passes and names the new module {#testing/FR-293/S4}
- **WHEN** a product drops one internal reference and adds another in the same diff
- **THEN** the gate passes and prints the newly named module and its file

#### Scenario: the framework is found where the product's build finds it {#testing/FR-293/S5}
- **WHEN** a product points its Lagrange dependency at a path other than `deps/lagrange`, as axonn does with `LAGRANGE_PATH`
- **THEN** the gate reads module tiers from that path

### Requirement: `testing/FR-304` — every tenant table has a policy, proven with RLS on

The gate SHALL fail when a tenant table has no derived policy or a derived
policy names no tenant table, naming each. The test kit's isolation helper
SHALL run with row-level security enabled.

The helper SHALL find the tenant tables by the policy name, and set the
tenant through the setting, that the product declares once in its test
configuration; with none declared they SHALL be `lagrange_tenant` and
`lagrange.tenant`. When the run's role owns the tenant tables, or may take
a role the product names that owns them, the helper SHALL enable and force
row-level security on them for the test's transaction only. Otherwise it
SHALL alter no table and SHALL require row-level security already enabled
and forced on each tenant table, and the proof SHALL run as the product's
role runs, with the policy and the action together. A tenant table the
helper can neither alter nor finds forced SHALL fail the helper before any
proof, naming the table and both ways to meet the rule, instead of the
database's permission error.

#### Scenario: a table without a policy fails {#testing/FR-304/S1}
- **WHEN** a tenant resource opts out of the transformer
- **THEN** the gate fails naming its table

#### Scenario: an orphan policy fails {#testing/FR-304/S2}
- **WHEN** a migration keeps a policy for a table no resource declares
- **THEN** the gate fails naming the policy

#### Scenario: the helper runs with RLS on {#testing/FR-304/S3}
- **WHEN** `LagrangeTestKit.TenantIsolation.assert_isolated/2` runs
- **THEN** row-level security is enabled on every tenant table for its duration

#### Scenario: the product's own policy name {#testing/FR-304/S4}
- **GIVEN** tenant tables whose policy is named `tenant_isolation`, and a test configuration that declares that name and the setting the policy reads
- **WHEN** the helper runs
- **THEN** those tables are its tenant tables, and a read action that loses the tenant filter fails naming the resource and the action

#### Scenario: a non-owner role over forced row-level security {#testing/FR-304/S5}
- **GIVEN** tenant tables owned by another role with row-level security enabled and forced, and a run's role that neither owns them nor bypasses row-level security
- **WHEN** the helper runs over a domain whose actions keep the tenant
- **THEN** it passes and runs no `ALTER TABLE`

#### Scenario: a table neither owned nor forced {#testing/FR-304/S6}
- **GIVEN** the same role, and one tenant table whose row-level security is enabled but not forced
- **WHEN** the helper runs
- **THEN** it fails before any proof, naming that table, forced row-level security and the owner role option

### Requirement: `testing/FR-294` — every package ships its usage rules

The gate SHALL fail on a framework package that has a `lib/` directory and
no `usage-rules.md`, naming the package. It SHALL also fail on a package
that defines a Spark DSL extension and has no `spark.cheat_sheets` alias,
naming the package and the extension.

#### Scenario: a package without usage rules fails {#testing/FR-294/S1}

- **WHEN** a package has a `lib/` and no `usage-rules.md`
- **THEN** the gate fails naming that package

#### Scenario: a DSL without a cheat sheet fails {#testing/FR-294/S2}

- **WHEN** a package defines a Spark extension and its `mix.exs` has no `spark.cheat_sheets` alias
- **THEN** the gate fails naming the package and the extension

### Requirement: `testing/FR-300` — deprecations expire

Every `@deprecated` attribute SHALL name a replacement and a removal date.
The gate SHALL report each deprecation past its date and one without a
date, and the prepush gate SHALL fail on a deprecation more than 30 days
past its date.

#### Scenario: an expired deprecation is reported {#testing/FR-300/S1}

- **WHEN** a function's `@deprecated` date has passed
- **THEN** the step reports the function and its date

#### Scenario: a dateless deprecation is reported {#testing/FR-300/S2}

- **WHEN** a `@deprecated` has no removal date
- **THEN** the step reports it

### Requirement: `testing/FR-302` — a maintenance pass stays local

The maintenance task SHALL commit ratchet, dependency and map updates on a
new local branch, one commit per job, SHALL leave out a job whose gate
fails and name it in the summary, and SHALL never push, merge or change
the branch it started from.

#### Scenario: a failing bump is left out {#testing/FR-302/S1}

- **WHEN** the in-range dependency bump breaks `precommit`
- **THEN** the branch has no bump commit and the summary names the failure

#### Scenario: nothing is published {#testing/FR-302/S2}

- **WHEN** the task finishes
- **THEN** no remote ref and no local branch other than `maintenance/<date>` has changed

#### Scenario: a scheduler reads the outcome {#testing/FR-302/S3}

- **WHEN** the task runs with `--json`
- **THEN** standard output is one JSON object naming the branch, each commit and each left-out job with its reason

#### Scenario: a second run the same day or on a dirty tree changes nothing {#testing/FR-302/S4}

- **WHEN** the task runs while `maintenance/<date>` already exists, or while the working tree has uncommitted changes
- **THEN** it exits non-zero naming the branch or the dirty paths
- **AND** no ref and no file changes

#### Scenario: dead functions are deleted one commit each {#testing/FR-302/S5}

- **WHEN** the classification finds two dead functions and deleting the second breaks `precommit`
- **THEN** the branch has one deletion commit for the first, and the summary names the second with the failure

### Requirement: `testing/FR-309` — the framework tree names no old product

`mix precommit` SHALL fail on a tracked line that says `axonn`, in any case,
unless the line is in a CHANGELOG, in an OpenSpec change, or a row of `ops/baselines/old_names.tsv` covers it. Each row names a path glob, a
pattern and the reason the name stays.

#### Scenario: a new old name fails the gate {#testing/FR-309/S1}
- **WHEN** a package file gains a line naming `AXONN_NEW_KNOB`
- **THEN** the `source_rules` step reports that file and line

#### Scenario: an allowlisted name passes {#testing/FR-309/S2}
- **WHEN** a row covers a line's path and pattern
- **THEN** the step reports nothing for it

#### Scenario: a document is read too {#testing/FR-309/S3}
- **WHEN** a file under `docs/` or `openspec/specs/` gains a line naming `axonn`
- **THEN** the step reports that file and line

### Requirement: `testing/FR-901` — the test and gate load is sized from the machine it runs on

The lane runner SHALL size its load at run time from one budget: the CPU
count scaled by its idle share (never the load average, which disk indexing
inflates), the available memory (macOS `vm_stat` free, inactive and speculative
pages; Linux `MemAvailable`, or a lower cgroup limit), the Docker VM's memory
and CPUs, and the test database's connections. Units SHALL be the smallest of
the CPU bound, the available memory less a reserve divided by the unit's
cost, and the database bound. A unit's cost SHALL be its kind's peak in the
memory baseline, or a conservative estimate when the baseline has none. The
cases SHALL be spread over the units so their total matches the CPU budget,
fewer units with more cases preferred. A unit SHALL start only while live
free memory less the reserve and the costs of units still starting covers its
cost, and always when none runs. An env var SHALL pin each input it names.
The run SHALL print the budget and its binding bound in one line.
`package_repeat`, `product_repeat`, `boundary.packages` and sobelow SHALL take
their units from the same pool.
Across every lane runner on the machine, the running test lanes SHALL NOT
outnumber the CPUs, unless `GATEHOUSE_MACHINE_SLOTS` pins another count. A
lane SHALL wait for a free machine slot before it starts, and a lane that dies
SHALL free its slot.

#### Scenario: memory binds before the CPU {#testing/FR-901/S1}
- **WHEN** the budget is computed for 14 CPUs, 9 GB available, a 2 GB reserve and lanes that peak at 1.5 GB
- **THEN** it gives 4 lanes, says they are memory-bound, and gives each 5 of the 21 cases

#### Scenario: an env var pins the budget {#testing/FR-901/S2}
- **WHEN** the lane count is pinned to 2
- **THEN** the budget gives 2 lanes whatever the machine reports, and says they are pinned

#### Scenario: a unit waits for free memory {#testing/FR-901/S3}
- **WHEN** one unit runs and live free memory is below the reserve plus the next unit's cost
- **THEN** the next unit waits until memory frees or the running unit ends

#### Scenario: a busy CPU bounds by its idle share {#testing/FR-901/S4}
- **WHEN** the budget is computed for 14 CPUs half idle and memory to spare
- **THEN** it counts 7 idle schedulers, 10 cases, and 2 lanes

#### Scenario: two runners share one cap {#testing/FR-901/S5}
- **WHEN** two lane runners on a machine with 4 CPUs each plan 3 lanes and start together
- **THEN** at most 4 lanes run at once across both, and each waiting lane starts when one ends

#### Scenario: a killed lane frees its slot {#testing/FR-901/S6}
- **WHEN** every machine slot is held and one lane's process is killed with `SIGKILL`
- **THEN** a waiting lane starts at once

### Requirement: `testing/FR-908` — child VMs of a gate do not busy-wait

The gate and lane runners SHALL start every child VM with scheduler
busy-wait off (`+sbwt none +sbwtdcpu none +sbwtdio none` in `ERL_AFLAGS`)
and SHALL set `MIX_OS_DEPS_COMPILE_PARTITION_COUNT` to the budget's units,
keeping a value the operator already set. Releases SHALL NOT carry either.

#### Scenario: child env set, operator value kept {#testing/FR-908/S1}
- **WHEN** the runner exports the child env with `ERL_AFLAGS` already set and no partition count, then again with a partition count set
- **THEN** the busy-wait flags are appended once, the partition count is the budget's units the first time and the operator's the second

### Requirement: `testing/FR-909` — a worktree reuses the main checkout's dependency builds

When a package lane's test build lacks a Hex dependency that no sibling
package has built, and the root is a linked git worktree, the lane runner
SHALL seed it from the main checkout's package builds by copy-on-write
clone, never by symlink.

#### Scenario: a linked worktree seeds from the main checkout {#testing/FR-909/S1}
- **WHEN** the main checkout has a package built with a dependency and the worktree's package has none
- **THEN** seeding gives the worktree's package that dependency's build

### Requirement: `testing/FR-919` — a row that covers nothing fails the gate

The `source_rules` gate step SHALL report a row of
`ops/baselines/old_names.tsv` that covers no tracked line, so a renamed value
cannot leave a row behind that would excuse its return.

#### Scenario: a dead row is reported {#testing/FR-919/S1}
- **WHEN** a row's glob and pattern match no line
- **THEN** the step reports that row by its line in the allowlist

### Requirement: `testing/FR-292` — a tooling variable has one name

A tooling or test variable SHALL be read only under its `LAGRANGE_` name, and
framework code that sets it for a child process SHALL set that name. The advisory
lock that serializes test-role setup SHALL be `lagrange_test_roles`.

#### Scenario: the old name is not read {#testing/FR-292/S1}

- **WHEN** a product suite exports only `AXONN_TEST_DB_PORT`
- **THEN** the test kit does not connect on that port

#### Scenario: the new name wins {#testing/FR-292/S2}

- **WHEN** both `LAGRANGE_TEST_DB_PORT` and `AXONN_TEST_DB_PORT` are set and differ
- **THEN** the test kit uses `LAGRANGE_TEST_DB_PORT`

#### Scenario: suites on the old and new pin share one Postgres {#testing/FR-292/S3}

- **WHEN** a suite on the old pin and a suite on the renaming pin set up test roles on one Postgres at the same time
- **THEN** their role setup runs one after the other

### Requirement: `testing/FR-935` — heavy runs on one machine take turns

A full run of the test lanes, a push gate, the canary run after a push, a Molecule scenario and a
test's image build SHALL run across every worktree on the machine no more than
`GATEHOUSE_HEAVY_RUNS` at a time (default 1; an unset value, a non-integer or a value below 1 is
1), the next waiting and printing who holds the lock. Inside a run, its container scenarios and
image builds SHALL take turns with each other, so the Docker VM's peak is the largest of them and
not their sum, while its lanes still run side by side. The lock SHALL be held only by the process
doing the work, and the kernel SHALL free it the moment that process dies, with nothing left for
anyone to kill or clean up. A light run, `mix test`, `mix test.affected` without `--gate` and
`mix precommit` among them, SHALL start and finish while a heavy run holds the machine and SHALL
NOT wait on one.

#### Scenario: a second test while one runs {#testing/FR-935/S1}
- **WHEN** a caller holds the lock and a second caller asks for it
- **THEN** the second waits until the first is out, and a first caller that raises still frees it

#### Scenario: a waiter says who it waits for {#testing/FR-935/S2}
- **WHEN** a heavy run asks for the lock another process holds
- **THEN** it prints the holder's label, pid and directory before the holder is out

#### Scenario: a killed holder frees the lock {#testing/FR-935/S3}
- **WHEN** a holder running a fake heavy command is killed with `SIGKILL` while that command lives on
- **THEN** a waiter takes the lock at once, and nothing killed the command or removed a file for it

#### Scenario: a run's children do not wait on the run {#testing/FR-935/S4}
- **WHEN** a child of a holder asks for a whole run, and two of its children each ask for a turn
- **THEN** the first runs at once, and the two turns run one after the other

#### Scenario: a child that outlived its holder queues {#testing/FR-935/S5}
- **WHEN** a holder is dead and a process it started asks for a turn while another run holds the lock
- **THEN** that process waits for the other run

#### Scenario: the heavy commands take it {#testing/FR-935/S6}
- **WHEN** `mix gatehouse.heavy`, `mix test.lanes`, `mix test.lanes --full` or `mix prepush` runs while another run holds the lock
- **THEN** each waits, a `--dry-run` or a lane set does not, and `mix gatehouse.heavy` exits with its command's status

#### Scenario: a Molecule scenario takes a turn and a stub does not {#testing/FR-935/S7}
- **WHEN** `LagrangeHost.Molecule.run/4` runs while another run holds the lock
- **THEN** with a fake `docker` on the path it calls nothing until the lock frees, and with a stub `:runner` it does not wait

#### Scenario: a light run waits on no heavy run {#testing/FR-935/S19}
- **WHEN** a heavy run holds the machine and a test suite starts, and a `mix precommit` runs
- **THEN** the suite starts at once and every step of the precommit runs, each without waiting

#### Scenario: the count of heavy runs is configurable {#testing/FR-935/S20}
- **WHEN** `GATEHOUSE_HEAVY_RUNS` is 2 and three heavy runs ask for the lock, and again with the variable unset, 0 or not an integer and two ask
- **THEN** the first two of the three run side by side, the third waits until one is out, a child of the second holder is inside its run, and with the variable unset, 0 or not an integer the second waits for the first

### Requirement: `testing/FR-934` — a seeded build is finished and whole

The lane runner SHALL seed a package's test build only from a dependency build that holds its `ebin/<dep>.app`. A copy SHALL land whole or not at all. A copy that fails SHALL NOT fail the step, and SHALL leave the package to compile that dependency. Two seedings of one package that run at once, in one process or in two, SHALL each return, and the package SHALL hold one whole copy.

#### Scenario: a build another step is still compiling {#testing/FR-934/S1}
- **WHEN** the only source for a dependency has `ebin` but no `.app` yet
- **THEN** seeding leaves the package without that dependency's build

#### Scenario: a copy that fails {#testing/FR-934/S2}
- **WHEN** a file of the source cannot be read during the copy
- **THEN** seeding returns, and the package's build holds neither the dependency nor a partial copy

#### Scenario: two seedings of one package at once {#testing/FR-934/S3}
- **WHEN** four tasks of one VM seed the same package from the same source at once
- **THEN** each returns `:ok`, and the package holds the dependency's build whole and no partial copy

### Requirement: `testing/FR-936` — container tests run when asked and in the push gate's tier

`:integration_docker` tests SHALL NOT run from a plain `mix test` in `lagrange_host`, `ops` or
`lagrange_browser`, nor from `mix test.affected`. They SHALL run when named by `--only` or
`--include`, from `mix test.tiers`, and from `mix prepush` through `mix test.affected --gate`. A
machine with no Docker daemon SHALL print that the tier did not run.

#### Scenario: a plain run starts no container {#testing/FR-936/S1}
- **WHEN** `mix test` runs a Molecule test file in `lagrange_host` with a `docker` on the path that records each call
- **THEN** the test is excluded and `docker` is never called

#### Scenario: affected lanes hold the tier back and the gate runs it {#testing/FR-936/S2}
- **WHEN** the lanes are built for `mix test.affected` and for `--gate`
- **THEN** every affected lane excludes `integration_docker` and leaves out a file whose module carries it, and the gate adds a lane per package with `--only integration_docker`

#### Scenario: no daemon, no lane {#testing/FR-936/S3}
- **WHEN** the tier's probe answers false
- **THEN** the gate adds no Docker lane and prints that the tier did not run

### Requirement: `testing/FR-923` — a step's recorded outcome is what happened

The gate summary and the ledger SHALL record a step that found a problem and does not block as `warned`. A rerun SHALL NOT reuse a recorded outcome when the state that step inspected has changed, including another checkout it inspects.

#### Scenario: a canary failure {#testing/FR-923/S1}
- **WHEN** a product's precommit fails during the canary run after a push
- **THEN** the canary's ledger row and its report say `warned`, name the failed product step, and the push stays landed

#### Scenario: a product moved between two runs {#testing/FR-923/S2}
- **WHEN** the canary reran with the same framework source and a new product commit
- **THEN** the step runs again and does not report an earlier result

#### Scenario: a clean clone {#testing/FR-923/S3}
- **WHEN** the canary runs a product's precommit in a fresh clone
- **THEN** no step reports unaffected because of an empty diff

### Requirement: `testing/FR-1025` - test files compile with warnings as errors

Every lane of the gate that runs a package's tests SHALL compile that
package's test files with warnings treated as errors. A warning in a
test file or a test support file SHALL fail the lane, naming the file
and the line. A package whose test files compile without a warning
SHALL pass this check unchanged.

#### Scenario: an unused default in a test helper {#testing/FR-1025/S1}
- **GIVEN** a package test file whose private helper declares a default argument no caller omits
- **WHEN** the gate's lane runs that package's tests
- **THEN** the lane fails naming the file, the line and the unused default

#### Scenario: a clean suite {#testing/FR-1025/S2}
- **GIVEN** a package whose test files compile without a warning
- **WHEN** the gate's lane runs its tests
- **THEN** the lane's result is the tests' result alone

### Requirement: `testing/FR-1003` — a session prepares the checkout it opens in

The `gatehouse-openspec` plugin's `SessionStart` hook SHALL find the
checkout from the hook input's `cwd` and run `mix deps.get`, `mix compile`
and `mix gatehouse.githooks` there. It SHALL compile with `MIX_ENV=test`,
the env `mix precommit` runs in, and run no compile in another env. When
all three pass, it SHALL write a stamp under `_build/` holding the hash of
`mix.lock` and that env; a later session whose stamp matches and whose
`deps/` exists SHALL run only `mix gatehouse.githooks`. When a step fails,
the session SHALL start and the hook's context SHALL name the checkout and
the failed step. The hook SHALL stop waiting after 240 seconds, leave the
remaining steps running in the background, writing their output to a log
under `_build/` and the stamp when they pass, and its context SHALL name
the checkout, the step still running and the log. The hook SHALL be
declared with a five-minute timeout, past which the session starts without
it.

#### Scenario: a fresh linked worktree {#testing/FR-1003/S1}
- **WHEN** a session opens in a linked worktree with an empty `deps/` while `$CLAUDE_PROJECT_DIR` names the main checkout
- **THEN** the worktree's `deps/` holds the lock's deps and the main checkout is unchanged

#### Scenario: no network {#testing/FR-1003/S2}
- **WHEN** `mix deps.get` fails
- **THEN** the session starts and the context names the checkout and `mix deps.get`

#### Scenario: a slow preparation does not hold the session {#testing/FR-1003/S4}
- **GIVEN** a `mix compile` that runs for longer than the hook's 240-second wait
- **WHEN** a session opens
- **THEN** the hook ends within the wait, its context names the checkout, `mix compile` and the log, and the stamp appears once the background steps pass

#### Scenario: a prepared checkout is not prepared again {#testing/FR-1003/S5}
- **GIVEN** a stamp holding the hash of the checkout's `mix.lock` and `test`, and a `deps/` directory
- **WHEN** a session opens
- **THEN** `mix gatehouse.githooks` is the only `mix` command the hook runs

#### Scenario: a changed lock prepares again {#testing/FR-1003/S6}
- **GIVEN** a stamp holding the hash of an earlier `mix.lock`
- **WHEN** a session opens
- **THEN** `mix deps.get` and `mix compile` run, and the stamp holds the hash of the current `mix.lock`

#### Scenario: the hook compiles in the gates' env {#testing/FR-1003/S7}
- **WHEN** the hook runs `mix compile` with no `MIX_ENV` in its environment
- **THEN** `mix compile` runs with `MIX_ENV=test`, and no `mix` command runs with another env

### Requirement: `testing/FR-1112` - a push to main runs the process check, then precommit, and reads no prepush record

The repository's `.githooks/pre-push` SHALL run `mix openspec.check --all` for a push that updates or deletes any ref under `refs/heads/` or `refs/tags/`, and SHALL run nothing and exit 0 for a push of only other refs. For a push that updates `refs/heads/main` or `refs/heads/master` to a commit, it SHALL then run `mix precommit`, which returns at once on a tree that already passed (`testing/FR-1113`). It SHALL NOT run `mix gatehouse.passed` or `mix prepush`. Its exit status SHALL be that of the first command that fails.

#### Scenario: a push to main runs openspec.check, then precommit {#testing/FR-1112/S1}
- **GIVEN** a repository whose head has no recorded prepush pass
- **WHEN** the hook receives a push of that head to `refs/heads/main`
- **THEN** `mix openspec.check --all` runs, then `mix precommit`, no `gatehouse.passed` or `prepush` runs, and the hook exits 0

#### Scenario: a failed check refuses the push {#testing/FR-1112/S2}
- **GIVEN** `mix openspec.check` exits 1
- **WHEN** the hook receives a push to `refs/heads/main` or to another branch
- **THEN** the hook exits 1, and `mix precommit` does not run

#### Scenario: other pushes and deletions skip precommit; a red precommit refuses main {#testing/FR-1112/S3}
- **GIVEN** `mix openspec.check` passes
- **WHEN** the hook receives a push to another branch, or a deletion of `main`, or a push to `main` while `mix precommit` exits 1
- **THEN** the first two run no `mix precommit` and exit 0, and the third exits 1

#### Scenario: a push of only claim refs runs no check {#testing/FR-1112/S4}
- **GIVEN** `mix openspec.check` would exit 1
- **WHEN** the hook receives a push of only `refs/ids/testing/FR-1` or `refs/claims/x`
- **THEN** no `mix` command runs and the hook exits 0, while a push of a tag in the same repository runs `mix openspec.check`

### Requirement: `testing/FR-928` — test code is not compiled into a release

A package's test code SHALL live outside its `lib` directory, SHALL compile only in test and SHALL still reach a dependent product's test build. A test module SHALL NOT appear in the package's production API snapshot.

#### Scenario: a test module in lib {#testing/FR-928/S1}
- **WHEN** a `lib` file wraps a module in a test-environment check
- **THEN** the gate fails and names the file

#### Scenario: the snapshot {#testing/FR-928/S2}
- **WHEN** the production snapshot is regenerated
- **THEN** it holds no test kit module, and the kit's own listing does

#### Scenario: a dependent product {#testing/FR-928/S3}
- **WHEN** a product's test build uses a package's test kit and its production release is built
- **THEN** the test build finds the kit, and the release holds none of it

### Requirement: `testing/FR-1005` — a diff names the scenarios it reaches

`mix host.scenarios affected RANGE` SHALL print each scenario whose converged roles hold a file the range changes, one per line. A role SHALL count as converged when `converge.yml` names it under `roles:`, through `include_role` or `import_role`, or through a converged role's `meta/main.yml` dependencies. A changed file under the Ansible tree outside every role SHALL name every scenario.

#### Scenario: a changed task file {#testing/FR-1005/S1}
- **GIVEN** a range changing one task file of a role only the `cohost` scenario converges
- **WHEN** `mix host.scenarios affected RANGE` runs
- **THEN** it prints `cohost` and no other scenario

#### Scenario: a role reached through a dependency {#testing/FR-1005/S2}
- **GIVEN** a range changing a role another role lists in `meta/main.yml`
- **WHEN** `mix host.scenarios affected RANGE` runs
- **THEN** it prints each scenario converging the depending role

#### Scenario: a file outside every role {#testing/FR-1005/S3}
- **GIVEN** a range changing a file under `group_vars`
- **WHEN** `mix host.scenarios affected RANGE` runs
- **THEN** it prints every scenario

### Requirement: `testing/FR-1226` - the refusal for a gate with no recorded pass names the unwrapped alias

When `mix gatehouse.passed GATE COMMIT` finds no recorded pass and the
project's `mix.exs` defines an alias named `GATE` whose steps do not end
with `gatehouse.passed.record GATE` and hold no `gatehouse.run GATE`, the
message SHALL say that the alias runs steps but records no pass, SHALL name
the `mix.exs` line where the alias starts, and SHALL name the step to
append. The exit status SHALL stay 1. With no such alias the message SHALL
be the one of `testing/FR-940`.

#### Scenario: an unwrapped alias is named {#testing/FR-1226/S1}
- **GIVEN** a project whose `mix.exs` defines `prepush: ["test", "format --check-formatted"]` on line 12 and no ledger
- **WHEN** `mix gatehouse.passed prepush HEAD` runs
- **THEN** it exits 1 and the message names `mix.exs:12` and `gatehouse.passed.record prepush`

#### Scenario: no alias keeps the old message {#testing/FR-1226/S2}
- **GIVEN** a project with no alias named `prepush` and no ledger
- **WHEN** the same command runs
- **THEN** it exits 1 with the message of `testing/FR-940` and no mention of an alias

### Requirement: `testing/FR-1227` - `Gatehouse.GateAlias.wrap/2` makes a green alias run record its pass

`Gatehouse.GateAlias.wrap(gate, steps)` SHALL return `steps` followed by
`"gatehouse.passed.record <gate>"`. A Mix alias stops at its first failing
step, so the record step SHALL run only after every step passed; on a dirty
tree it SHALL fail as `testing/FR-1191` does, and the failure SHALL name
that the steps passed and the pass was not recorded.

#### Scenario: a green wrapped run is found by the hook {#testing/FR-1227/S1}
- **GIVEN** a clean repository whose `prepush` alias is `GateAlias.wrap(:prepush, ["help"])`
- **WHEN** `mix prepush` runs and then `mix gatehouse.passed prepush HEAD`
- **THEN** both exit 0

#### Scenario: a red step records nothing {#testing/FR-1227/S2}
- **GIVEN** the same alias with a first step that fails
- **WHEN** `mix prepush` runs
- **THEN** it exits 1 and `_build/prepush.passed` holds no row

### Requirement: `testing/FR-1228` - hook setup warns about an unwrapped gate alias

`mix gatehouse.githooks` and `mix gatehouse.install` SHALL print the finding
of `testing/FR-1226` for each alias named `prepush` or `precommit` that is
unwrapped, and SHALL still exit 0.

#### Scenario: setup names the alias {#testing/FR-1228/S1}
- **GIVEN** a project with an unwrapped `prepush` alias
- **WHEN** `mix gatehouse.githooks` runs
- **THEN** its output names the `mix.exs` line and the step to append, and it exits 0

### Requirement: `testing/FR-1277` - a gate run waiting for a seat is served in arrival order

A gate run that waits for a heavy-run seat SHALL be admitted in the order it
began waiting. When a holder dies, the seat SHALL go to the oldest waiter. A
waiter whose process is gone SHALL not hold up those behind it.

#### Scenario: arrival order {#testing/FR-1277/S1}
- **GIVEN** one seat held, and runs A, B and C that began to wait in that order, C retrying fastest
- **WHEN** the seat frees three times
- **THEN** A, B and C take it in that order

#### Scenario: a waiter keeps its place when the holder dies {#testing/FR-1277/S2}
- **GIVEN** one seat held by H, waiters A then B, and a later run D
- **WHEN** H is killed with SIGKILL
- **THEN** A takes the seat, then B, then D

#### Scenario: a dead waiter leaves the queue {#testing/FR-1277/S3}
- **GIVEN** one seat held, waiters A then B, and A killed while it waits
- **WHEN** the seat frees
- **THEN** B takes it within five seconds

### Requirement: `testing/FR-1229` - the lanes of one directory share one compile

The lane runner SHALL compile, in the test env, each directory its lanes
run in once before the first lane of that directory starts, and each
lane SHALL then run without compiling its dependencies, over a build its
own compile finds fresh, so that no lane writes the consolidated
protocols of a build it shares with another lane. A compile that a
lane's suite runs in its own process SHALL then change nothing and SHALL
leave the build on the code path, whatever the test's working directory. This
SHALL hold for every lane of a directory, whether it is a partition of
one lane or a lane of another rank. A directory whose compilation fails
SHALL start none of its lanes, and the run SHALL name the directory and
the compiler's output.

#### Scenario: the shards of one directory share one compile {#testing/FR-1229/S3}
- **GIVEN** a fixture lane table with one directory, a path dependency and a protocol, whose lanes over one `_build/test` are 8 shards: partitions of one lane and lanes of two ranks
- **WHEN** the lane runner runs the 8 shards side by side, 20 times
- **THEN** every shard of every run exits 0, a module of the app that no test loaded before an in-process compile from another directory still loads after it, the consolidated directory's files keep the modification time they had when the first shard started, and no output holds a `File.Error` or a failure to load a protocol module

#### Scenario: a directory that does not compile starts no shard {#testing/FR-1229/S4}
- **GIVEN** the fixture of S3 with a compile error in its `lib/`
- **WHEN** the lane runner runs it
- **THEN** no `mix test` of that directory starts, and the run fails naming the directory and the compile error

### Requirement: `testing/FR-1230` - a build race is an environment end that runs once more

A gate step or loop check that fails with a file error on a path under a
build's consolidated protocols SHALL end `environment`, naming the path,
and SHALL run once more at once.
A second failure SHALL be reported as the step's failure.

#### Scenario: a race then a pass {#testing/FR-1230/S1}
- **GIVEN** a step whose first run fails with a file error under `_build/dev/lib/app/consolidated/` and whose second run passes
- **WHEN** the gate runs it
- **THEN** the step passes and the run records one `environment` end naming the path

#### Scenario: a fault that stays {#testing/FR-1230/S2}
- **GIVEN** a step that fails with that error twice
- **WHEN** the gate runs it
- **THEN** the step fails with the second run's output

### Requirement: `testing/FR-1186` - a step's pass is reused on the content of the paths it reads

A gate step that declares `paths:` SHALL have a content key: a hash over the sorted relative paths and blob ids of the files its globs match in the tree being judged (`testing/FR-1343`) and of `.gatehouse.exs` and the `tests:` globals, the step's name, its `inputs` string (`nil` gives no key), and the build of its check. When such a step passes or warns, its key SHALL be recorded in the pass store under the repository's git common directory, with the warning text if there is one. A run in any worktree of the repository SHALL report the step as `cached` (`testing/FR-1343`), keeping that warning, when its key has a recorded entry and the worktree ledger of `verification/FR-069` does not already skip it. A failure, an `:environment` end and an interrupted run SHALL record no key. `--all` SHALL neither read nor skip on a key.

#### Scenario: a land tree reuses a lane's pass {#testing/FR-1186/S1}
- **GIVEN** two worktrees of one fixture repository, and a step with `paths: ["docs/**/*.md"]` that passed in the first
- **WHEN** the second worktree holds the same `docs/` contents and a different `lib/`, and the gate runs there
- **THEN** the step is reported `cached` and its check does not run

#### Scenario: a changed matched file reruns the step {#testing/FR-1186/S2}
- **GIVEN** the state of S1
- **WHEN** one file under `docs/` changes in the second worktree and the gate runs
- **THEN** the step runs

#### Scenario: a changed check or input reruns the step {#testing/FR-1186/S3}
- **GIVEN** the state of S1
- **WHEN** the step's `inputs` string changes, or its check module is rebuilt with other code, and the gate runs
- **THEN** the step runs

#### Scenario: a failure and a full run record nothing {#testing/FR-1186/S4}
- **GIVEN** a step with `paths:` that fails
- **WHEN** the gate runs twice on the same files, then once with `--all` after the step is fixed
- **THEN** the step runs all three times and the store holds no key for it

#### Scenario: a precommit reuses a key {#testing/FR-1186/S5}
- **GIVEN** a lane whose diff against the base reaches a step with `paths: ["docs/**/*.md"]`, and a key recorded for the current `docs/` contents
- **WHEN** a commit changes only `lib/` and `mix precommit` runs
- **THEN** the step is reported `cached` and its check does not run, and a precommit that runs it records its key

### Requirement: `testing/FR-1187` - a full run that contradicts a recorded key drops it

When a `--all` run fails a step whose current content key has a recorded pass, the run SHALL print the step and the key as a key miss, SHALL remove the key, and SHALL begin the detail of the step's `failed` row in the catch ledger with `key miss`. The step's failure SHALL stand as it would without the key.

#### Scenario: a glob that leaves out a read file {#testing/FR-1187/S1}
- **GIVEN** a step with `paths: ["docs/*.md"]` whose check also reads `docs/index.txt`, and a recorded key for the current `docs/*.md` contents
- **WHEN** `docs/index.txt` is broken and the gate runs with `--all`
- **THEN** the step fails, the run prints a key miss naming it, the key is gone from the store and the step's `failed` row in the catch ledger begins with `key miss`

### Requirement: `testing/FR-1307` - a session never builds through a link to another checkout

Before its first `mix` step, the plugin's `SessionStart` hook SHALL
replace each of the checkout's `deps` and `_build` that is a symbolic
link by a copy of the directory the link resolves to, copy-on-write where
the disk allows, and SHALL leave that directory unchanged. A link whose
target does not exist SHALL be removed, and the step then starts from an
empty directory. The hook's context SHALL name each link it replaced and
its target.

#### Scenario: a linked _build is copied, its target untouched {#testing/FR-1307/S1}
- **GIVEN** a linked worktree whose `_build` is a symbolic link to the main checkout's `_build`, which holds a marker file, and a `mix` stub that writes a file into `_build/` on `compile`
- **WHEN** a session opens in the worktree
- **THEN** the worktree's `_build` is a directory holding the marker and the stub's file, the main checkout's `_build` holds the marker and not the stub's file, and the context names the link and its target

#### Scenario: a dangling link starts empty {#testing/FR-1307/S2}
- **GIVEN** a worktree whose `_build` links to a path that does not exist
- **WHEN** a session opens in it
- **THEN** `_build` is a directory of the worktree's own and the steps ran

### Requirement: `testing/FR-1324` - cancel stops a running heavy run and frees its seat

`mix gatehouse.heavy cancel ID` on a running run SHALL stop the run's
command and every process descended from it, TERM first and KILL for any
that lives 10 seconds on, release the run's seat, and record the ticket as
ended with exit 130 and the note in the run's log, within 15 seconds of
the call. `wait ID` SHALL then return 130. A queued run SHALL be cancelled
as before. An ended or lost run SHALL be refused, exit 2, and left as it
is. A run that ends on its own as the cancel arrives SHALL keep its own
exit code and the cancel SHALL succeed.

#### Scenario: a running run and its children stop {#testing/FR-1324/S1}
- **GIVEN** a running run whose command starts a child process and a grandchild that sleep
- **WHEN** `cancel ID --note "bad base"` runs
- **THEN** within 15 seconds no process of the tree lives, the ticket is `ended` with exit 130, the log holds `bad base`, and `wait ID` exits 130

#### Scenario: the seat is free at once {#testing/FR-1324/S2}
- **GIVEN** one seat, a running run and a queued run behind it
- **WHEN** the running run is cancelled
- **THEN** the queued run is admitted and runs to its end without the orchestrator touching a pid

#### Scenario: a command that ignores TERM is killed {#testing/FR-1324/S3}
- **GIVEN** a running run whose command traps TERM and sleeps
- **WHEN** it is cancelled
- **THEN** it is KILLed after the grace, the ticket is `ended` with exit 130, and the seat is free

#### Scenario: an ended or lost run is refused {#testing/FR-1324/S4}
- **GIVEN** an ended run and a lost run
- **WHEN** each is cancelled
- **THEN** each call exits 2 naming the state and the ticket is unchanged

#### Scenario: a run that ends as the cancel arrives {#testing/FR-1324/S5}
- **GIVEN** a running run whose command exits 0 between the cancel's read of the ticket and its first signal
- **WHEN** the cancel completes
- **THEN** it succeeds, signals no process, and the ticket keeps exit 0

### Requirement: `testing/FR-1325` - a new enqueue supersedes the older run of its key

`mix gatehouse.heavy enqueue --supersede ...` SHALL, before it records the
new run, cancel by `testing/FR-1324` each queued or running run whose
command equals the new command and whose worktree root equals the new
run's or whose branch equals the new run's branch, a branch other than
`main`. Each cancelled run's log SHALL end with `superseded by <new id>`,
its ticket SHALL be `ended` with exit 130, and the new run SHALL be queued
behind no cancelled run. A run of another command, a run of `main` and a
run of another worktree and branch SHALL be left untouched. An enqueue
without `--supersede` SHALL cancel nothing but the queued ancestors of
`deployment/FR-386`.

#### Scenario: a running run of the same worktree is superseded {#testing/FR-1325/S1}
- **GIVEN** a running `mix prepush` run of a worktree
- **WHEN** `enqueue --supersede -- mix prepush` runs in the same worktree
- **THEN** the old run's log ends with `superseded by <new id>`, its ticket is `ended` with exit 130, its process tree is gone, and the new run is admitted and runs

#### Scenario: a queued run of the same branch in another worktree {#testing/FR-1325/S2}
- **GIVEN** a queued `mix prepush` run on branch `lane/x` of one worktree
- **WHEN** the same command is enqueued with `--supersede --branch lane/x` from another worktree
- **THEN** the queued run is `ended` with exit 130 and the note naming the new id

#### Scenario: another command or `main` is untouched {#testing/FR-1325/S3}
- **GIVEN** a running `mix test.lanes` run of the worktree and a running `mix prepush` run on branch `main`
- **WHEN** `enqueue --supersede --branch main -- mix prepush` runs in the same worktree
- **THEN** both runs are still running

#### Scenario: no flag, no supersede {#testing/FR-1325/S4}
- **GIVEN** a running `mix prepush` run of a worktree
- **WHEN** the same command is enqueued without `--supersede`
- **THEN** the running run is untouched and the new run waits

#### Scenario: the key names a run of another worktree and branch {#testing/FR-1325/S5}
- **GIVEN** a running `mix prepush` run of another worktree on another branch
- **WHEN** `enqueue --supersede --branch lane/y -- mix prepush` runs
- **THEN** that run is untouched

### Requirement: `testing/FR-1340` - a landing prunes the worktrees it landed

After a branch lands, the lander SHALL run the prune of
`testing/FR-1060` on the worktrees of the landed branches that this
checkout's repository lists, and print what it removed and the bytes
freed. A worktree it keeps keeps for the reason `testing/FR-1060`
names. A worktree on another seat is not reached: that seat prunes it
on its next `mix gatehouse.lane.new` (`testing/FR-1341`) or its daily
run (`testing/FR-1342`). A prune that fails or that git refuses SHALL
NOT change the landing's result.

#### Scenario: the landed lane's worktree goes {#testing/FR-1340/S1}
- **GIVEN** a clean lane worktree whose branch the lander lands on the base
- **WHEN** the landing finishes
- **THEN** the worktree directory and its branch are gone and the output names the path and the bytes freed

#### Scenario: an unclean landed worktree stays {#testing/FR-1340/S2}
- **GIVEN** a landed lane whose worktree holds an untracked file git does not ignore
- **WHEN** the landing finishes
- **THEN** the worktree and its file remain, the output names it with `unclean`, and the landing's result is success

#### Scenario: other worktrees are not touched by a landing {#testing/FR-1340/S3}
- **GIVEN** a finished worktree of an earlier landing whose branch is not in this landing
- **WHEN** the landing finishes
- **THEN** that worktree remains

### Requirement: `testing/FR-1341` - `mix gatehouse.lane.new` makes room first

When the free bytes of the volumes `Gatehouse.Disk.status/2` reads are
below the floor of the `prepush` kind, `mix gatehouse.lane.new` SHALL
run the prune of `testing/FR-1060` on every worktree of the repository
before it creates the lane, and print the bytes freed. When the room is
at or above the floor, or `GATEHOUSE_DISK_FLOOR=0`, or the reading
fails, it SHALL NOT prune. The lane is created in every case the
existing refusals of `testing/FR-1109` allow; a prune that frees
nothing does not refuse it.

#### Scenario: below the floor, finished worktrees go first {#testing/FR-1341/S1}
- **GIVEN** a disk reading below the prepush floor and a landed clean worktree
- **WHEN** `mix gatehouse.lane.new NAME` runs
- **THEN** the landed worktree is gone before the new lane's worktree exists, and the new lane is created

#### Scenario: above the floor, nothing is pruned {#testing/FR-1341/S2}
- **GIVEN** a disk reading above the floor and a landed clean worktree
- **WHEN** `mix gatehouse.lane.new NAME` runs
- **THEN** the landed worktree remains and the new lane is created

#### Scenario: nothing to prune still creates the lane {#testing/FR-1341/S3}
- **GIVEN** a disk reading below the floor and no finished worktree
- **WHEN** `mix gatehouse.lane.new NAME` runs
- **THEN** the lane is created and the output says that nothing was freed

### Requirement: `testing/FR-1342` - each seat prunes daily from an installed agent

`mix gatehouse.seat.install` SHALL add the main checkout of the current
repository to the seat's registry (`~/.config/lagrange/seat-repos`, one
absolute path per line, no duplicate) and, on macOS, write the user
LaunchAgent `dev.lagrange.seat.prune` that runs `mix gatehouse.seat.prune`
every day, with its standard output and error in
`~/Library/Logs/lagrange/seat-prune.log`, then load it. A second run
SHALL leave the registry, the plist and the loaded agent unchanged and
say so. `mix gatehouse.seat.prune` SHALL run `mix gatehouse.lanes.prune`
in each registered repository, skip with a logged line a path that no
longer is a repository, continue after a failure, and exit 0. Where the
seat is not macOS, `seat.install` SHALL register the repository, write no
plist and say that landing and `lane.new` prune there. The daily run
uses the prune of `testing/FR-1060`, so it SHALL never remove an
unclean, unmerged, locked or current worktree.

#### Scenario: install registers and writes the agent {#testing/FR-1342/S1}
- **GIVEN** a macOS seat with an empty home directory and one repository
- **WHEN** `mix gatehouse.seat.install` runs
- **THEN** the registry holds the repository's main checkout, the plist exists with the daily schedule and the log path, and the agent was loaded through `launchctl`

#### Scenario: a second install changes nothing {#testing/FR-1342/S2}
- **GIVEN** the seat after S1
- **WHEN** `mix gatehouse.seat.install` runs again, from a linked worktree of the same repository
- **THEN** the registry, the plist bytes and the `launchctl` calls are unchanged and the output says it was already installed

#### Scenario: the daily run prunes each registered repository and keeps what is not finished {#testing/FR-1342/S3}
- **GIVEN** two registered repositories, each with one landed clean worktree, one unclean landed worktree and one unmerged worktree, and a third registered path that does not exist
- **WHEN** `mix gatehouse.seat.prune` runs
- **THEN** the two landed clean worktrees are gone, the other four remain, the missing path is logged and skipped, and the exit status is 0

#### Scenario: a seat that is not macOS gets no plist {#testing/FR-1342/S4}
- **GIVEN** an OS other than macOS
- **WHEN** `mix gatehouse.seat.install` runs
- **THEN** the repository is registered, no plist is written, and the output names landing and `lane.new` as the pruning paths

### Requirement: `testing/FR-1339` - a new lane is warmed from its checkout

`mix gatehouse.lane.new` SHALL give the lane's worktree its `deps/` and `_build/` through `Gatehouse.OpenSpec.Warm.warm/2` from the invoking checkout, so the lane's links resolve and its check passes when it is created. A failure of the warm step SHALL be a note on stderr and SHALL NOT fail the lane's creation.

#### Scenario: a created lane passes the check {#testing/FR-1339/S1}
- **GIVEN** a checkout with a built `_build/` and a native dependency holding its shared object
- **WHEN** a lane is created from it
- **THEN** `Warm.check/1` on the lane's worktree returns no finding

#### Scenario: a missing artifact is built in the lane alone {#testing/FR-1339/S2}
- **GIVEN** a checkout whose native dependency has no shared object, and a `mix` stub that records its arguments
- **WHEN** a lane is created from it
- **THEN** the stub ran `deps.compile` for that dependency only

#### Scenario: a failed warm step does not fail the lane {#testing/FR-1339/S3}
- **GIVEN** a checkout the warm step refuses
- **WHEN** a lane is created from it
- **THEN** the worktree exists, stderr names the refusal, and the call returns `{:ok, path}`

### Requirement: `testing/FR-1326` - one command warms a worktree's build

`mix gatehouse.worktree.warm [DIR] [--from SIBLING]` SHALL create or
refresh the `deps/` and `_build/` of the worktree `DIR` (default the
current one) from the sibling worktree or main checkout `SIBLING` when its
`mix.lock` is byte-equal to `DIR`'s, repair the links of `_build/*/lib/*/`
so each resolves in `DIR`, run `mix deps.compile DEP --force` for each
native dependency whose built artifact is missing and for no other, and
write the once-per-lock stamp, so no step of the prepare or the gates
compiles a dependency again. With a `mix.lock` that differs it SHALL fetch
and compile as a cold preparation does and say so. It SHALL change no
tracked file and no git state of `DIR`, and run again with nothing changed
it SHALL copy nothing.

#### Scenario: a lock-equal sibling is copied whole {#testing/FR-1326/S1}
- **GIVEN** a sibling with a built `_build/` and a `deps/` whose native dependency holds its shared object, and a new worktree with the same `mix.lock`
- **WHEN** `mix gatehouse.worktree.warm DIR --from SIBLING` runs
- **THEN** `DIR` holds both trees, each `_build/*/lib/*/` link resolves in `DIR`, no `deps.compile` ran, and the stamp is written

#### Scenario: a missing artifact is built, alone {#testing/FR-1326/S2}
- **GIVEN** a sibling whose `deps/` has two native dependencies, one without its shared object
- **WHEN** the warm command runs with a `mix` stub that records its arguments
- **THEN** the stub ran `deps.compile` for that dependency only, and the check passes afterwards

#### Scenario: a different lock falls back to a cold preparation {#testing/FR-1326/S3}
- **GIVEN** a sibling whose `mix.lock` differs from `DIR`'s
- **WHEN** the warm command runs
- **THEN** it says on stderr that the locks differ, copies no `_build/`, and runs `deps.get` and the compile through the stub

#### Scenario: a refresh is idempotent and touches no source {#testing/FR-1326/S4}
- **GIVEN** a worktree warmed by S1 with an uncommitted source edit
- **WHEN** the command runs again
- **THEN** it copies nothing, the edit and `git status` are unchanged, and it exits 0

#### Scenario: a directory that is not a worktree is refused {#testing/FR-1326/S5}
- **WHEN** `DIR` is not a worktree of the repository, or the source has no `_build/`
- **THEN** the command exits 1 naming `DIR` or the source and changes nothing

### Requirement: `testing/FR-1327` - a missing dependency artifact is refused within seconds

`mix gatehouse.worktree.check [DIR]` SHALL read, with no `mix` started and
no file content read, each link under `_build/*/lib/*/` and the `priv/`
of each native dependency (one whose sources hold `c_src`, a `Makefile` or
a `priv/native` directory), and exit 1 naming each dependency and its fix
when a `_build/*/lib/*/` link whose target is under a `deps/` directory is
missing, or a native dependency has a `priv/` that holds no file at all, in
`deps/<dep>` and in each build's `priv/`. `Ops.Starter.check/2` SHALL run the same check before it generates the
starter and raise with its findings, so the failure does not wait for the
starter's compile.

#### Scenario: a warm tree passes {#testing/FR-1327/S1}
- **GIVEN** a tree whose links resolve and whose native dependency holds its shared object
- **WHEN** the check runs
- **THEN** it exits 0 and prints nothing

#### Scenario: a dangling priv link names the dependency {#testing/FR-1327/S2}
- **GIVEN** a `_build/test/lib/picosat_elixir/priv` link into a `deps/picosat_elixir/priv` that does not exist
- **WHEN** the check runs
- **THEN** it exits 1 and its output names `picosat_elixir` and `mix gatehouse.worktree.warm`

#### Scenario: a native dependency with no shared object {#testing/FR-1327/S3}
- **GIVEN** `deps/brotli` holds `c_src/` and an empty `priv/`
- **WHEN** the check runs
- **THEN** it exits 1 and its output names `brotli` and `mix deps.compile brotli --force`

#### Scenario: the check starts nothing {#testing/FR-1327/S4}
- **GIVEN** a `mix` on the path that fails when run
- **WHEN** the check runs over a tree of 300 dependencies
- **THEN** that `mix` never ran

#### Scenario: the starter refuses before it generates {#testing/FR-1327/S5}
- **GIVEN** a tree the check refuses
- **WHEN** `Ops.Starter.check/2` runs
- **THEN** it raises with the check's findings and `tmp/starter` is not generated

### Requirement: `testing/FR-1175` - a cloned build's links resolve as in the checkout

When the hand-back of `testing/FR-1034` or the background commit gate
of `testing/FR-1033` clones a checkout's `_build/` into a throwaway
worktree, each symlink under the clone's `_build/*/lib/*/` that does
not resolve there SHALL be replaced by the absolute path its twin in
the checkout's `_build/` resolves to, before any gate command runs. A
link that resolves in the throwaway worktree SHALL be kept. The
background gate SHALL apply this on every commit it judges, also in a
shadow kept from an earlier commit. The hand-back SHALL also give the
throwaway worktree a `deps` link to the lane's `deps/`, so a gate that
reads `deps/` under the tree's root reads the lane's.

#### Scenario: a link through a linked deps/ resolves in the hand-back {#testing/FR-1175/S1}
- **GIVEN** a lane whose `deps` is a symlink to a directory outside it, a `_build` link to a dependency's `include/` relative through that directory, and a path dependency's `priv/` link into the lane's sources, with a file under `priv/` only the base has
- **WHEN** the lane is handed back with checks that read both links
- **THEN** the dependency's header is read, the `priv/` link reads the merged tree's file, and the hand-back passes

#### Scenario: the shadow's links resolve, also when the shadow is kept {#testing/FR-1175/S2}
- **GIVEN** a checkout nested one level deeper than the shadow, whose `_build` holds a link out through a linked `deps/` and a link into its own `deps/`
- **WHEN** a commit is judged, a link of the kept shadow is broken, and a second commit is judged
- **THEN** both verdicts are `ok`

#### Scenario: a check reads the tree's own deps/ {#testing/FR-1175/S3}
- **GIVEN** a lane with a `deps/` directory its git ignores
- **WHEN** the lane is handed back with a check that reads a file under `deps/` relative to the merged tree's root
- **THEN** the file is read and the hand-back passes

### Requirement: `testing/FR-1055` - a gate run lists the repository once

Within one gate run, the steps that run in the gate's VM SHALL share one
listing of the repository's files and one diff against the base, each
read by a single `git` process. A step that scans a directory SHALL
filter the shared listing by the directory's prefix and SHALL report the
findings it reported when it listed the directory itself.

#### Scenario: one listing for every scanner {#testing/FR-1055/S1}
- **GIVEN** a fixture repository with three packages, a tracked file, an untracked file and an ignored file in each, and a `git` on the PATH that counts its calls
- **WHEN** `source_rules`, `registries`, `dead_paths` and `package_surface` run in one gate run
- **THEN** `git ls-files` runs once and `git diff` runs at most once per argument list, and each step reports the findings it reports on `main`

#### Scenario: a nested repository is still its own {#testing/FR-1055/S2}
- **GIVEN** the fixture of S1 with a nested git repository under one package
- **WHEN** the steps of S1 run
- **THEN** the nested repository's files are listed as they are on `main`

### Requirement: `testing/FR-1056` - the text step skips a file with no Cyrillic byte

The `text` step SHALL split into lines and match only the files that
hold a UTF-8 lead byte of a Cyrillic block it checks, and SHALL report
the findings it reports on `main` for every file.

#### Scenario: same findings, fewer reads {#testing/FR-1056/S1}
- **GIVEN** a fixture tree with an ASCII file, a file with Cyrillic on line 3, a file with a non-Cyrillic multibyte character, and a binary file
- **WHEN** the `text` step runs
- **THEN** it reports the Cyrillic file at line 3 and nothing else, as on `main`, and the line matcher runs on that file only

### Requirement: `testing/FR-1354` - a session stops its own heavy run by its id

`mix gatehouse.heavy cancel ID [--note TEXT]` SHALL stop a running run as well as end a queued one (`deployment/FR-393`): the run's command and every process it started SHALL get TERM and, 10 seconds on, KILL, and the cancel SHALL return once the run ended. The run SHALL end with exit 130, and its log and the ending line of `wait` SHALL name the cancelling process's pid, command line and working directory, and the note. Its seat SHALL go to the next queued run. A run that is `ended`, `lost` or `superseded`, and an unknown id, SHALL be refused with exit 2 and left as they are.

#### Scenario: a running run is cancelled by its id {#testing/FR-1354/S1}
- **GIVEN** one seat, run A running a command that started a child process, and run B queued
- **WHEN** `mix gatehouse.heavy cancel A --note "wrong sha"` runs from directory D
- **THEN** it exits 0 after A ended, `wait A` exits 130 and its ending names the cancel's pid, `cancel`, D and `wrong sha`, A's command and its child are gone, and B starts

#### Scenario: an ended run is left as it is {#testing/FR-1354/S2}
- **GIVEN** run A that ended with exit 3
- **WHEN** `mix gatehouse.heavy cancel A` runs
- **THEN** it exits 2 naming `ended`, and A's ticket is unchanged

### Requirement: `testing/FR-1355` - a signalled heavy run ends red and names who sent the signal

A queued run's command SHALL run under a guard process whose arguments hold the command's words, so that a signal sent to the processes whose command line matches the command reaches the guard too. When the guard gets TERM, INT, HUP or QUIT, it SHALL record the signal and the sender's pid, and the sender's command line and working directory when the system still shows that process, and SHALL pass the signal to the command and every process it started. Such a run SHALL end with exit 128 plus the signal's number even when its command exits 0, and its log and the ending line of `wait` SHALL name the signal and the sender. A command that prints the BEAM's `SIGTERM received - shutting down` and exits 0 SHALL end with exit 143 and name `SIGTERM` from an unknown sender. A stop the queue makes itself (a timeout, a cancel, a hang) SHALL be named as that stop, not as a signal.

#### Scenario: a kill by pattern names its sender {#testing/FR-1355/S1}
- **GIVEN** run A holding the seat
- **WHEN** a process whose working directory is D sends TERM to every process whose command line holds A's command, as `pkill -f` does, and stays alive
- **THEN** `wait A` exits 143, and its ending line and A's log name `SIGTERM`, the sender's pid, its command line and D

#### Scenario: a command that exits 0 on the signal is red {#testing/FR-1355/S2}
- **GIVEN** run A whose command exits 0 on TERM
- **WHEN** a process sends TERM to A's guard alone
- **THEN** A's command gets the signal, and `wait A` exits 143 naming the sender's pid

#### Scenario: a BEAM that shut down on TERM is red {#testing/FR-1355/S3}
- **GIVEN** run A whose command prints `SIGTERM received - shutting down` and exits 0, and no signal to A's guard
- **WHEN** A ends
- **THEN** `wait A` exits 143 and its ending names `SIGTERM` from an unknown sender

### Requirement: `testing/FR-1356` - the queue ends a heavy run that hangs

A running run whose command, with every process it started, has printed nothing and used under 1% of one core for the last `hang_minutes` minutes SHALL be stopped as a cancel stops one (`testing/FR-1354`). `hang_minutes` is read from `heavy_run: [hang_minutes: N]` in `.gatehouse.exs` of the run's root when it is enqueued, 30 when absent, and 0 turns the check off. The run SHALL end with exit 124 and `hung` in its ticket, its log and the ending line of `wait` SHALL say that it printed nothing and used no CPU for N minutes, and a `heavy_end` event with `end: hung` SHALL be appended to its root's event file. Its seat SHALL go to the next queued run. A run that prints, uses CPU or starts or ends a process within each span of N minutes SHALL NOT be stopped.

#### Scenario: a silent idle run is ended {#testing/FR-1356/S1}
- **GIVEN** `hang_minutes: 0.05`, run A whose command prints one line and then blocks on a read, and run B queued
- **WHEN** A prints nothing and uses no CPU for 3 seconds
- **THEN** A ends with exit 124, `wait A` says it hung, A's command is gone, a `heavy_end` event with `end: hung` is in the root's event file, and B starts

#### Scenario: a busy or talking run is left alone {#testing/FR-1356/S2}
- **GIVEN** `hang_minutes: 0.05` and three seats, run A whose command uses CPU and prints nothing, run B whose command prints a line every 0.2 seconds, then an idle run C
- **WHEN** C ends as hung
- **THEN** A and B are still running

#### Scenario: the check turned off {#testing/FR-1356/S3}
- **GIVEN** two seats, an idle run A enqueued under `hang_minutes: 0`, then an idle run C enqueued under `hang_minutes: 0.05`
- **WHEN** C ends as hung
- **THEN** A is still running

### Requirement: `testing/FR-1357` - a reach replay leaves no fault behind

`mix gatehouse.reach.replay` (`testing/FR-1298`) SHALL refuse to start, exit non-zero and name the paths when git reports a changed or untracked file in its tree. It SHALL write back each file it put a fault in however its process ends, a raise, a signal or `SIGKILL` included, unless that file no longer holds the fault.

#### Scenario: a dirty tree is refused {#testing/FR-1357/S1}
- **GIVEN** the fixture of `testing/FR-1298/S1` with an uncommitted change to `<fx>/lib/fx/a.ex`
- **WHEN** `mix gatehouse.reach.replay --count 1 --seed 1` runs
- **THEN** it exits non-zero naming `<fx>/lib/fx/a.ex`, runs no test, and the file holds the uncommitted change

#### Scenario: a killed replay restores its fault {#testing/FR-1357/S2}
- **GIVEN** a replay in its own process whose fault is on disk while its test run waits
- **WHEN** that process is killed with `SIGKILL`
- **THEN** the faulted file holds its committed content again and `git status` reports no change

### Requirement: `testing/FR-1294` - a gatehouse test that races the gate waits on its state, not on a window

A gatehouse test that asserts on work done by another process SHALL wait on
the state it proves (a message, an event, a count) and SHALL bound the wait by
a ceiling that only ends a hung run. A fixed window shorter than the work can
take under the host's load SHALL NOT decide the test. A check that something
did not happen SHALL be a quiescence check after the positive state.

#### Scenario: the gate hands the next step on under load {#testing/FR-1294/S1}
- **GIVEN** `packages/gatehouse/test/gatehouse/gates_beside_test.exs` S1 and busy-loop processes at three times the core count
- **WHEN** the test runs 20 times with its seed
- **THEN** it passes every run, and `package_repeat` still starts only after `affected` ends

#### Scenario: the red is published before the later step ends {#testing/FR-1294/S2}
- **GIVEN** `first_red_test.exs` `testing/FR-1238/S1` and an event write delayed by 3 seconds
- **WHEN** the test runs
- **THEN** it passes, and the event is read while the later step still runs

#### Scenario: freed cores start the queued lanes {#testing/FR-1294/S3}
- **GIVEN** `live_admission_test.exs` `testing/FR-1242/S1` and the pool's recheck delayed by 1 second
- **WHEN** the test runs
- **THEN** it passes, and exactly five lanes start and a sixth does not

### Requirement: `testing/FR-1380` - a tag-filtered lane is cut by its tagged files and never red for running none

A base lane whose args filter with `--only TAG` SHALL take into a step's
items only the selected files that can hold a test tagged TAG, read from
the source without running: a file that names TAG, or whose closure holds a
file other than a test helper that sets a tag and names TAG. It SHALL NOT
leave out a file whose tests carry TAG through a case template. A lane left
with no file SHALL be dropped. An item that names test files, filters with
`--only`, and whose `mix test` selected no test of them SHALL pass with zero
tests; an item with a failed test SHALL fail.

#### Scenario: the cut takes the tagged files {#testing/FR-1380/S1}
- **GIVEN** a `--only storage` lane and seven selected files, one with a test tagged `:storage`, one whose case template tags its module `storage: true`, and five with no tagged test, each predicted at 60 s on a cap of 4
- **WHEN** the queue is built
- **THEN** the lane's items hold exactly the two tagged files, and a selection of only the five untagged files makes no item of that lane

#### Scenario: an item whose filter selects no test {#testing/FR-1380/S2}
- **GIVEN** two `--only storage` items, one of a file that names `storage:` in a map and holds no tagged test, the other of a file with a passing tagged test
- **WHEN** the items run
- **THEN** the run is green, and the same items with the tagged test failing are red

### Requirement: `testing/FR-1286` - a gate defined as a mix alias records its pass or the check names the missing step

For each gate that the trunk pre-push hook reads with `mix gatehouse.passed GATE`, `precommit` and `prepush` (`testing/FR-1190`), `mix gatehouse.alias.check` SHALL resolve the gate's mix alias in the product's `mix.exs`. When the gate is an alias list whose last element is not `gatehouse.passed.record GATE`, or is a single string or function, the check SHALL fail naming the product, the alias, the gate and the line to add. A gate that Gatehouse runs itself is out of scope. `mix precommit` of a product SHALL run the check as a step, and the pre-push hook's refusal for a gate with no record SHALL name the same missing step.

#### Scenario: a prepush alias without the record step fails {#testing/FR-1286/S1}
- **GIVEN** a fixture product whose `prepush` alias is `["test", "format --check-formatted"]`
- **WHEN** `mix gatehouse.alias.check` runs
- **THEN** it exits 1 and its text names `prepush` and `gatehouse.passed.record prepush`

#### Scenario: an alias that ends with the record passes {#testing/FR-1286/S2}
- **GIVEN** the same alias ending with `"gatehouse.passed.record prepush"`
- **WHEN** the check runs
- **THEN** it exits 0

#### Scenario: a record in the middle fails {#testing/FR-1286/S3}
- **GIVEN** an alias with `gatehouse.passed.record prepush` followed by another step
- **WHEN** the check runs
- **THEN** it exits 1, because a step after the record can still fail a tree the record called green

#### Scenario: the hook names the cause {#testing/FR-1286/S4}
- **GIVEN** a push to `main` whose head has no recorded pass of a gate the hook reads, in a product that defines that gate as an alias
- **WHEN** the pre-push hook runs
- **THEN** its refusal names the alias gate and the `gatehouse.passed.record` step, not only the missing file

#### Scenario: a precommit alias without the record step fails {#testing/FR-1286/S5}
- **GIVEN** a fixture product whose `precommit` alias is `["compile", "test"]`, then the same alias ending with `"gatehouse.passed.record precommit"`
- **WHEN** `mix gatehouse.alias.check` runs on each
- **THEN** the first exits 1 naming the `precommit` alias and `gatehouse.passed.record precommit`, and the second exits 0

### Requirement: `testing/FR-1374` - `--since-base` selects by the diff from the base's fork

`mix gatehouse.affected --since-base` SHALL take the base from
`Gatehouse.Base.ref/1` and the fork from `Gatehouse.Base.fork/2`. When there
is a fork, it SHALL select every test file whose closure holds a file
changed between the fork and the working tree, untracked files not ignored
included, with the fork as the base the closure compares a changed file
with, and SHALL print one line `base: <base> (fork <sha>)`, the sha in full,
before the line that counts the selected files. A commit the base gained
after the fork SHALL NOT change the selection. `--dry-run`, `--explain`,
`--part` and `--gate` SHALL act on this selection as they act on the
selection of `--since`.

#### Scenario: the fork, not the tip, starts the diff {#testing/FR-1374/S1}
- **GIVEN** a git checkout on a branch cut from `main`, a branch commit that changes a file only test A reaches, and a later `main` commit that changes a file only test B reaches
- **WHEN** `mix gatehouse.affected --since-base --dry-run` runs with base `main`
- **THEN** it prints `base: main (fork <sha>)` with the sha of the branch's fork from `main`, selects A, and does not select B

#### Scenario: a base that moves on keeps the selection {#testing/FR-1374/S2}
- **GIVEN** the checkout of S1 and the selection `--since-base --dry-run` printed
- **WHEN** `main` gains another commit that changes a file every test reaches and the task runs again
- **THEN** the fork line names the same sha and the selection is the same

#### Scenario: the explanation names the branch's change {#testing/FR-1374/S3}
- **WHEN** `mix gatehouse.affected --since-base --explain --dry-run` runs on the checkout of S1
- **THEN** the line of A names the file the branch commit changed, and no line names the file only `main` changed

#### Scenario: function reach compares with the fork {#testing/FR-1374/S4}
- **GIVEN** the closure in `node` mode, a file whose function `f` the branch changed and whose function `g` only a later `main` commit changed, a test reaching `f` and another reaching only `g`
- **WHEN** `mix gatehouse.affected --since-base --explain --dry-run` runs with base `main`
- **THEN** the first test is selected with the cause naming `f`, and the second is not selected

#### Scenario: the base comes from the base resolution {#testing/FR-1374/S5}
- **GIVEN** `GATEHOUSE_BASE` set to a branch `develop` that the checkout's branch was cut from, and `.gatehouse.exs` naming `main`
- **WHEN** `mix gatehouse.affected --since-base --dry-run` runs
- **THEN** the fork line names `develop` and the fork of HEAD from `develop`

### Requirement: `testing/FR-1375` - without a fork the affected run selects every test

When `Gatehouse.Base.fork/2` returns no fork for the base, because the base
ref does not exist in the checkout or HEAD shares no commit with it,
`mix gatehouse.affected --since-base` SHALL print one line
`base: <base>, no fork: <reason>` with the reason `Gatehouse.Base.fork/2`
gives, SHALL select every test file with the cause `no fork`, and SHALL
end as a run of that selection, not with an exception.

#### Scenario: a missing base runs the whole suite {#testing/FR-1375/S1}
- **GIVEN** a git checkout with no ref named `nowhere`
- **WHEN** `mix gatehouse.affected --since-base --dry-run` runs with base `nowhere`
- **THEN** it prints `base: nowhere, no fork: ` and the reason, and selects every test file

#### Scenario: an unrelated history runs the whole suite {#testing/FR-1375/S2}
- **GIVEN** a git checkout whose base branch is an orphan branch that shares no commit with HEAD
- **WHEN** `mix gatehouse.affected --since-base --explain --dry-run` runs
- **THEN** it prints the no-fork line, selects every test file, and each selection line names the cause `no fork`

### Requirement: `testing/FR-1376` - `--since` and `--since-base` together are a usage error

`mix gatehouse.affected` given both `--since REF` and `--since-base` SHALL
stop before it builds a graph or selects a file, with an error that names
both flags and says to pass one, and SHALL run no test.

#### Scenario: both diff flags stop the task {#testing/FR-1376/S1}
- **WHEN** `mix gatehouse.affected --since main --since-base` runs
- **THEN** it raises a Mix error naming `--since` and `--since-base`, and no test runs

### Requirement: `testing/FR-1317` - a gate run waiting for a gate slot before compiling is served in arrival order

A gate run that finds every gate slot of `testing/FR-1181` held SHALL take a ticket before its first bind, a file named for its arrival time and OS pid in a directory beside the slot records of its pool. It SHALL bind a free port only while no older ticket of a live process could bind that same port. A ticket SHALL be removed when its run holds a slot, runs on the loop host (`testing/FR-1247`) or stops. A ticket whose process is gone SHALL be removed by the next waiter that reads it. When the directory cannot be written, the run SHALL print one line naming the directory and SHALL retry unordered. A run inside a holder or a heavy run SHALL take no ticket, as it takes no slot.

#### Scenario: arrival order {#testing/FR-1317/S1}
- **GIVEN** `GATEHOUSE_GATE_SLOTS=1`, the slot held, and gate runs A, B and C that began to wait in that order, C retrying every 10 ms and A every 500 ms
- **WHEN** the slot frees three times
- **THEN** A, B and C take it in that order

#### Scenario: a dead waiter leaves the line {#testing/FR-1317/S2}
- **GIVEN** the slot of S1 held, waiters A then B, and A killed with SIGKILL while it waits
- **WHEN** the slot frees
- **THEN** B takes it within 2 s and A's ticket is gone

#### Scenario: a heavy waiter does not block a port it cannot use {#testing/FR-1317/S3}
- **GIVEN** `GATEHOUSE_GATE_SLOTS=2`, both ports held, a heavy waiter H (which may use one port), then a gate waiter G
- **WHEN** the port that H may not use frees
- **THEN** G takes it, and H goes on waiting

#### Scenario: the directory cannot be written {#testing/FR-1317/S4}
- **GIVEN** the slot of S1 held, and `XDG_STATE_HOME` pointing at a read-only directory
- **WHEN** a gate run waits and the slot frees
- **THEN** the run prints one line naming the directory, takes the slot, and runs

#### Scenario: offload leaves the line {#testing/FR-1317/S5}
- **GIVEN** the slot of S1 held, a waiter A with a loop host offer that fires after 1 s, and a later waiter B
- **WHEN** A runs on the loop host, and the slot frees
- **THEN** A's ticket is gone and B takes the slot

### Requirement: `testing/FR-1502` - a remote run is cancelled with its heavy run, and an attach outlives a dropped connection

`mix gatehouse.remote cancel ID` SHALL stop the remote run ID and every
process of its heavy run, remove its ticket and free its seat, so the next
ticket is admitted. `mix gatehouse.remote attach ID` SHALL reconnect after a
dropped connection, for up to ten minutes, and SHALL exit with the run's exit
code when the run ends, or with a distinct code when the run cannot be found.

#### Scenario: a cancelled run frees its seat {#testing/FR-1502/S1}
- **GIVEN** a heavy queue with a running ticket whose command started a child process, and a second ticket waiting
- **WHEN** the first run is cancelled
- **THEN** no process of the first run is left, its ticket is gone, and the second ticket is admitted

#### Scenario: an attach reconnects after a drop {#testing/FR-1502/S2}
- **GIVEN** an attach whose connection drops once while the run goes on
- **WHEN** the run later ends with exit code 1
- **THEN** the attach reconnects and exits 1

### Requirement: `testing/FR-1492` - a starting lane holds its granted cores through its start overhead

A lane in the settle window SHALL count, for admission, the larger of the cores its processes used since it started and the cores its granted cases were computed from. A lane's settle window SHALL be the longest start overhead recorded for its directory, or the configured window before any is recorded.

#### Scenario: the first pass admits within the idle cores {#testing/FR-1492/S1}
- **GIVEN** 16 idle cores, a headroom of 2, memory to spare, and seven sized lanes waiting with no recorded start overhead
- **WHEN** the pool admits
- **THEN** the lanes it starts together hold no more cores than 16 less the headroom

#### Scenario: a quiet start keeps its cores until its overhead passes {#testing/FR-1492/S2}
- **GIVEN** a directory whose recorded start overhead is 90 s, and one of its lanes that has used 0.2 cores for 40 s
- **WHEN** a further lane waits
- **THEN** the starting lane still counts its granted cores

### Requirement: `testing/FR-1452` - a seat on this machine is not asked over ssh

The remote seats of a checkout (`testing/FR-1347`, `testing/FR-1437`) SHALL
leave out every seat whose host, after any `user@`, names the machine the
gate runs on: its hostname or the hostname's first label, `localhost`, or
an address of one of its interfaces. That machine is already the local seat,
so it SHALL NOT be asked over ssh as a remote one. A seat on another host
SHALL stay.

#### Scenario: the handback seat on this machine is dropped {#testing/FR-1452/S1}
- **GIVEN** a `handback:` host `dev1@HOST`, where HOST is this machine's hostname, and a host-file seat on another host
- **WHEN** the gate reads the remote seats
- **THEN** only the other host's seat is listed, and with a `handback:` host on another machine both are

#### Scenario: an address of this machine is dropped {#testing/FR-1452/S2}
- **GIVEN** seats at `dev1@127.0.0.1`, `dev1@localhost`, `gate@[::1]` and one on another host
- **WHEN** the gate reads the remote seats
- **THEN** only the seat on the other host is listed

### Requirement: `testing/FR-1498` - test database servers stay warm on a gate host

The shared test server SHALL stop itself after `LAGRANGE_TEST_PG_IDLE_MINUTES`
minutes with no client, 30 when unset, and SHALL NOT stop itself when it is
`0`; the `loop_host` role SHALL set `0` for loop accounts. A run that ends
with a server of its own SHALL drop its run databases and return the server
to the account's pool with its templates kept, and a run that needs a server
of its own SHALL take a free pooled server of the same size before starting
one. Two runs SHALL NOT hold one pooled server at once. A pooled server
unused for 30 minutes SHALL be removed.

#### Scenario: the next own-server run reuses the pooled server and its template {#testing/FR-1498/S1}
- **GIVEN** a run with `own: true` that ended and returned its server to the pool
- **WHEN** a second run with `own: true` and the same template starts
- **THEN** it connects to the same server, starts no container, and builds no template

#### Scenario: idle minutes of 0 keep the shared server up {#testing/FR-1498/S2}
- **GIVEN** `LAGRANGE_TEST_PG_IDLE_MINUTES=0`
- **WHEN** the shared server starts
- **THEN** its entrypoint runs no idle watch

### Requirement: `testing/FR-1501` - a test's key holds the dependency files its closure loads

The root `mix.lock` SHALL NOT be part of a test's closure key. A test's key
SHALL hold, for each module of a dependency its closure references, the
content hash of the file that defines that module at the locked revision,
and the lock entry of each Hex dependency that an app of the test reaches. A
`.heex` or `.eex` file of a dependency SHALL count as part of the module
whose `.ex` file sits beside it or embeds it. A pass recorded under one key
SHALL NOT count for another.

#### Scenario: a pin bump re-runs only the tests that load a changed file {#testing/FR-1501/S1}
- **GIVEN** a product with recorded passes for two test files, where one references a module of a git dependency and the other references none of it, and a pin bump that changes the file defining that module
- **WHEN** `mix test.affected` runs in its unpassed mode
- **THEN** the first test file runs and the second keeps its recorded pass

#### Scenario: a changed template reaches the tests that render its module {#testing/FR-1501/S2}
- **GIVEN** the same product where the pin bump changes only a `.heex` file beside the dependency module's `.ex` file
- **WHEN** `mix test.affected` runs in its unpassed mode
- **THEN** the test file that references the module runs

### Requirement: `testing/FR-1343` - every precommit step is reused on its input key

Each step of `precommit` other than `compile` SHALL have an input key:
a hash over the step's name, the build of its check (as in
`testing/FR-1186`), the project's `.gatehouse.exs` and `tests:` globals,
`GATEHOUSE_ACTOR` when the step declares `actor: true`, the step's
`inputs` string, the base commit when the step is scoped by the diff
(`scope:` or `plan:`), and the sorted paths and blob ids, read from the tree
being judged, of the files its `paths:` globs match. A step that declares no
`paths:` SHALL be keyed on every path of that tree. A step whose `inputs`
function returns `nil` SHALL have no key. When a step's key holds a recorded
pass in the store of `testing/FR-1186`, the run SHALL report the step as
`cached`, keeping the recorded warning, and SHALL NOT run its check; the
summary SHALL print `cached` and the first 12 characters of the key, and the
catch ledger SHALL get a row with status `cached` and 0 seconds. A step that
passes or warns SHALL record its key; a failure, an `environment` end and an
interrupted run SHALL record none. A key store or entry that cannot be read
SHALL count as no entry. `compile` SHALL run when a step that needs it runs,
and SHALL NOT run when every step that needs it is cached or unaffected.
`--all` SHALL neither read nor skip on a key. `mix gates.check` SHALL fail
on a step whose check module or run function's module calls
`Gatehouse.Actor` and that does not declare `actor: true`.

#### Scenario: a tasks.md tick runs only the steps that read it {#testing/FR-1343/S1}
- **GIVEN** a fixture repository whose precommit has `compile`, a step with `paths: ["lib/**"]` that needs `compile`, a step with `paths: ["openspec/**"]`, and a step with no `paths:`, and a green run on its tree
- **WHEN** one line of `openspec/changes/a/tasks.md` changes and precommit runs
- **THEN** the `openspec/**` step and the step with no `paths:` run, the `lib/**` step is reported `cached`, and `compile` does not run

#### Scenario: a rerun with nothing changed runs no check {#testing/FR-1343/S2}
- **GIVEN** the green run of S1
- **WHEN** precommit runs again, with no `--all`, in a second worktree of the same repository at the same tree
- **THEN** every step is reported `cached` or skipped by `testing/FR-1113`, and no step's check runs

#### Scenario: a changed input reruns the step {#testing/FR-1343/S3}
- **GIVEN** the green run of S1
- **WHEN** a file under `lib/` changes, or the step's check module is rebuilt with other code, or the base commit of a step with `scope:` moves, and precommit runs
- **THEN** that step runs

#### Scenario: an unreadable store runs every step {#testing/FR-1343/S4}
- **GIVEN** the green run of S1
- **WHEN** the key store directory is made unreadable and precommit runs
- **THEN** every step runs and the run passes

#### Scenario: a cached step is a ledger row {#testing/FR-1343/S5}
- **GIVEN** the run of S1 after the tick
- **WHEN** the catch ledger is read
- **THEN** it holds a `cached` row with 0 seconds for the `lib/**` step and no row for it with any other status from that run

#### Scenario: a failure records no key {#testing/FR-1343/S6}
- **GIVEN** a step with no `paths:` that fails
- **WHEN** precommit runs twice on the same tree
- **THEN** the step runs both times and the store holds no key for it

#### Scenario: an actor-judged step is keyed per actor {#testing/FR-1343/S7}
- **GIVEN** a step declaring `actor: true` that passed with no `GATEHOUSE_ACTOR`, and a step whose check module calls `Gatehouse.Actor` with no `actor: true`
- **WHEN** precommit runs with `GATEHOUSE_ACTOR=agent` on the same tree, and `mix gates.check` runs
- **THEN** the first step runs, and `mix gates.check` fails naming the second

### Requirement: `testing/FR-1345` - prepush and the hand-back reuse step passes

`mix prepush` and the whole-tree checks of `mix gatehouse.handback` SHALL
look up the input key of `testing/FR-1343` for each of their steps, computed
from the tree they judge and their own scope, and SHALL report a step whose
key holds a pass as `cached`, as precommit does. A step whose scope differs
between the gates (a diff-scoped precommit step and its whole-tree prepush
twin) SHALL have a different key in each, so a pass under one scope is never
reused under the other. A step that runs records its key as in precommit.

#### Scenario: prepush reuses a precommit pass {#testing/FR-1345/S1}
- **GIVEN** a fixture repository whose precommit and prepush both list a step with `paths: ["docs/**"]` and no `scope:`, and a green precommit on its tree
- **WHEN** `mix prepush` runs on the same tree
- **THEN** the step is reported `cached` and its check does not run

#### Scenario: a diff-scoped pass is not a whole-tree pass {#testing/FR-1345/S2}
- **GIVEN** a step with `scope:` that passed in precommit on the diff, while a file outside the diff breaks it
- **WHEN** `mix prepush` runs the step's whole-tree twin
- **THEN** the step runs and fails

#### Scenario: the hand-back's merge tree reuses the lane's pass {#testing/FR-1345/S3}
- **GIVEN** a lane whose precommit passed a step with `paths: ["docs/**"]`, and a base that gained commits outside `docs/`
- **WHEN** `mix gatehouse.handback` judges the merged tree
- **THEN** the step is reported `cached` there

### Requirement: `testing/FR-1500` - a test that fails alone names how its host differs

Each gate run SHALL record its environment: OS and architecture, scheduler
count, Elixir and OTP versions, the names of the environment variables set,
the executables found on `PATH` from a configured list, and whether Docker is
rootless. It SHALL NOT record or print any variable's value. When a test
fails alone and a recorded pass of the same test file exists from another
environment, the `fails alone` report SHALL list each field that differs
between the two records, a variable name present in only one of them
included.

#### Scenario: the report names a variable set only on the passing machine {#testing/FR-1500/S1}
- **GIVEN** a recorded pass of a test file from an environment that set `DEMO_MODE`, and a run where it is unset in which that test fails alone
- **WHEN** the run reports the failure
- **THEN** the `fails alone` report names `DEMO_MODE` as set only on the passing machine, and prints no value

#### Scenario: no pass on record, no difference line {#testing/FR-1500/S2}
- **GIVEN** a test that fails alone with no recorded pass of its file
- **WHEN** the run reports the failure
- **THEN** the report is as today, with no difference line

### Requirement: `testing/FR-1496` - a red the newest nightly proof of main shares is a base finding

When a suite step of a branch's `prepush` fails a test file, the newest
`green-full` record of the base's mirror failed the same file, and the
branch's diff from the base changes no file of that test file's closure, the
step SHALL report the file under base findings with the nightly's tip and
log, and SHALL NOT fail for it. A failure in a file whose closure the diff
changes SHALL fail the step. A record older than the base's tip by more than
one day, or one the step cannot read, SHALL name no base finding.

#### Scenario: main's own red does not fail a hotfix {#testing/FR-1496/S1}
- **GIVEN** a nightly record of main that failed test file `t`, and a branch whose diff touches no file of `t`'s closure and whose prepush fails `t`
- **WHEN** the suite step ends
- **THEN** it passes, and its report lists `t` under base findings with the nightly's tip

#### Scenario: a red in a touched closure is the branch's {#testing/FR-1496/S2}
- **GIVEN** the same record, and a branch whose diff changes a file in `t`'s closure
- **WHEN** the suite step fails `t`
- **THEN** the step fails

### Requirement: `testing/FR-1499` - a hotfix ticket is admitted first

A prepush run with `--hotfix`, local or remote, SHALL mark its heavy ticket
as a hotfix. When a seat is free, the heavy queue SHALL admit the oldest
admissible hotfix ticket before any ticket that is not one, and SHALL NOT
stop a running run for it. Among tickets that are not hotfixes the order
SHALL stay oldest first. The queue status SHALL mark each hotfix ticket.

#### Scenario: a hotfix overtakes older tickets {#testing/FR-1499/S1}
- **GIVEN** a queue with one busy seat and two queued tickets, then a hotfix ticket queued after them
- **WHEN** the seat frees
- **THEN** the hotfix ticket is admitted, and the two older tickets keep their order behind it

#### Scenario: a running run is not stopped {#testing/FR-1499/S2}
- **GIVEN** a queue whose only seat runs a ticket
- **WHEN** a hotfix ticket is queued
- **THEN** the running ticket runs to its end and the hotfix ticket waits for the seat

### Requirement: `testing/FR-1388` - a gate step records the CPU seconds it used

Each `gate_step` event SHALL hold `cpu_s`, the CPU seconds the step used: the user and system time of every OS process the step started, counted to each process's last reading, plus the BEAM's own CPU time while the step ran, shared among the steps running at the same time in proportion to their reductions. A step whose CPU could not be read SHALL write no `cpu_s`, not 0.

#### Scenario: a step that starts busy children counts their CPU {#testing/FR-1388/S1}
- **GIVEN** a fixture step that starts two OS processes, each busy on one core for 3 s, and waits for both
- **WHEN** the gate runs it
- **THEN** its `gate_step` event holds a `cpu_s` of at least 5 and a `seconds` of under 5

#### Scenario: a step that only waits uses almost none {#testing/FR-1388/S2}
- **GIVEN** a fixture step that sleeps 3 s
- **WHEN** the gate runs it
- **THEN** its `gate_step` event holds a `cpu_s` under 0.5

### Requirement: `testing/FR-1386` - every step of a gate run is one event, with the time it waited

A gate run SHALL append one `gate_step` event for every step of its plan, whether or not the step ran. A step that did not run SHALL write its status (`cached`, `unaffected`, `earlier` or `environment`) and `seconds` 0. A step that ran SHALL also write `queued_ms`, the milliseconds from the moment it could start, when the run began and every step it waits on had ended, to the moment it started.

#### Scenario: a cached step is counted per step {#testing/FR-1386/S1}
- **GIVEN** a gate of three steps where `format` is cached and `credo` and `compile` run
- **WHEN** the gate runs
- **THEN** three `gate_step` events are appended, `format` with status `cached` and seconds 0

#### Scenario: a step that waits for a slot records the wait {#testing/FR-1386/S2}
- **GIVEN** a gate with one slot and two independent steps of 2 s each
- **WHEN** the gate runs
- **THEN** the step that started second holds a `queued_ms` of at least 1900 and the first one under 200

### Requirement: `testing/FR-1387` - a gate run records the environment it ran in

Each `gate_run` event SHALL hold `env`, a hash over the Elixir, Erlang/OTP and Node versions the run used, the dependency lock files of the checkout, and the digest of the container image when the run was in one. Two runs in the same environment SHALL write the same `env`.

#### Scenario: a changed toolchain changes the fingerprint {#testing/FR-1387/S1}
- **GIVEN** two runs of one gate on one tree, the second with a different OTP version
- **WHEN** both runs end
- **THEN** their `gate_run` events hold different `env` values, and a third run like the first holds the first one's value

### Requirement: `testing/FR-1476` - the overload rerun of a light gate's step stays light

When an overload rerun (`testing/FR-1349`) of a step of a light gate
(`testing/FR-935`, `mix precommit`) runs on a remote seat, it SHALL be sent
as the gate `precommit-step:NAME`. `lagrange-lane-gate` SHALL run that gate
as `mix gatehouse.step NAME --all` in a lane-gate seat, with the
precommit's idle-core floor and `LANE_GATE_MAX_S_PRECOMMIT`, and SHALL NOT
run it inside `mix gatehouse.heavy`. The rerun of a heavy gate's step SHALL
stay `step:NAME` (`deployment/FR-422`).

#### Scenario: a precommit step reruns on a busy check host at once {#testing/FR-1476/S1}
- **GIVEN** a precommit whose step `test` failed over the ceiling, and a check host whose heavy queue holds two prepushes and queues three
- **WHEN** the rerun goes to the check host
- **THEN** the entry is asked for `precommit-step:test`, the rerun's log has no `queued` line of a heavy run, and the step's result names the check host

#### Scenario: a prepush step reruns in the heavy queue {#testing/FR-1476/S2}
- **GIVEN** a prepush whose step `test` failed over the ceiling
- **WHEN** the rerun goes to the check host
- **THEN** the entry is asked for `step:test` and runs it inside `mix gatehouse.heavy`

### Requirement: `testing/FR-1477` - a heavy run's own wait notes are not activity

The bound of a holder (`testing/FR-1416`) SHALL NOT count the heavy run's
own wait notes, `heavy run: LABEL is waiting for HOLDER` and `machine
slots: LABEL waits, ...`, as output. A holder that printed only those
notes and used under 1% of one core for `hang_minutes` SHALL end as hung,
and its line SHALL name what it last waited for.

#### Scenario: a holder that only waits on another seat ends {#testing/FR-1477/S1}
- **GIVEN** `hang_minutes` of a few seconds and a holder whose run waits on a machine slot another process holds, printing its wait note each second
- **WHEN** `hang_minutes` pass
- **THEN** the holder exits 124, its last line names the machine slot it waited for, its seat is free and a `heavy_end` of `end: hung` is written

#### Scenario: a holder that prints its own work holds on {#testing/FR-1477/S2}
- **GIVEN** `hang_minutes` of a few seconds and a holder that prints a line of its own each second
- **WHEN** twice `hang_minutes` pass
- **THEN** the holder still holds its seat

### Requirement: `testing/FR-1455` - a remote run waits out a busy seat within a bound

`Gatehouse.HeavyRun.Remote.submit/4` SHALL ask the given seats in order to run the gate on the tree, ending at the first seat that starts it. A seat that answers exit 75 before it starts the run SHALL be asked again every `ci: [retry_s:]` seconds (30) until `ci: [busy_s:]` seconds (600) have passed since the first ask, with one line per wait naming the seat, its reason and the seconds waited. A seat that does not answer or refuses otherwise SHALL be passed over. When no seat started the run, the result SHALL name each seat with its last reason.

#### Scenario: a busy seat is asked again until it starts the run {#testing/FR-1455/S1}
- **GIVEN** one seat whose entry exits 75 twice, then starts the run and exits 0
- **WHEN** a precommit is submitted with a retry of 0 s and a bound of 60 s
- **THEN** the seat is asked three times, two wait lines name it as busy, and the result is a run with status 0 on that seat

#### Scenario: a seat busy past the bound gives no run {#testing/FR-1455/S2}
- **GIVEN** one seat whose entry always exits 75
- **WHEN** a precommit is submitted with a bound of 0 s
- **THEN** the result is unavailable and names the seat with its busy reason

#### Scenario: an unreachable seat is passed over {#testing/FR-1455/S3}
- **GIVEN** a first seat whose `ssh` exits 255 before any seat line, and a second seat that starts the run
- **WHEN** a precommit is submitted
- **THEN** the second seat runs it, with no wait line

### Requirement: `testing/FR-1456` - the commit gate runs on a check host first

With `ci: [first: true]` in `.gatehouse.exs`, `Gatehouse.CommitGate` SHALL, when no verdict stands on the staged tree, the run is not in its shadow worktree and the `ci:` seats are not empty, submit the tree as a commit on HEAD to those seats (`testing/FR-1455`) before running any step. A run the host ends with 0 SHALL record the tree's precommit pass naming the seat, and the commit SHALL go on without a local step. A run the host ends with another status but 255 SHALL record a red precommit verdict naming the seat and refuse the commit. When no seat started the run, or the connection was lost after the start (255), the gate SHALL print one line naming the reasons and run the steps locally as without the setting. Under `GATEHOUSE_LOCAL_ONLY=1` the `ci:` seats SHALL be empty.

#### Scenario: a green host run passes the commit without a local step {#testing/FR-1456/S1}
- **GIVEN** `ci: [first: true]`, a `ci:` seat that starts the run on the staged tree and exits 0, and a precommit step that would fail if it ran locally
- **WHEN** the commit gate judges the staged tree
- **THEN** it passes, the step does not run, and the tree's precommit verdict is green with the seat's name

#### Scenario: a red host run refuses the commit {#testing/FR-1456/S2}
- **GIVEN** `ci: [first: true]` and a `ci:` seat that starts the run and exits 1
- **WHEN** the commit gate judges the staged tree
- **THEN** it raises, and the tree's precommit verdict is red naming the seat

#### Scenario: an unreachable host leaves the gate local {#testing/FR-1456/S3}
- **GIVEN** `ci: [first: true]` and a `ci:` seat whose `ssh` exits 255 before any seat line
- **WHEN** the commit gate judges the staged tree
- **THEN** one line names the seat as not running it, the steps run locally, and their verdict has no seat

### Requirement: `testing/FR-1457` - one command sends a gate to a check host

`lagrange-ci DIR GATE [REF]` SHALL refuse with exit 2, contacting no host, a call with another argument count, a GATE other than `precommit`, `prepush` or `step:NAME`, a REF that starts with `-`, or a DIR that holds no `mix.exs` and `.gatehouse.exs`. Otherwise it SHALL run `mix gatehouse.remote GATE [REF] --wait` in DIR, which SHALL submit the tree to the `ci:` seats (`testing/FR-1455`), stream the host's output, exit with the gate's status, and exit 75 naming each seat's reason when no seat started the run. `mix gatehouse.ci.install` SHALL link `lagrange-ci` into `~/.local/bin` (or the `--bin` directory) to the script of its checkout, and SHALL NOT replace a file there that is not a link.

#### Scenario: a busy then free seat runs the gate and gives its status {#testing/FR-1457/S1}
- **GIVEN** a checkout whose `ci:` seat exits 75 once, then starts the run and exits 3
- **WHEN** `mix gatehouse.remote precommit --wait` runs there
- **THEN** it exits 3 after one wait line and the host's output

#### Scenario: a bad call contacts no host {#testing/FR-1457/S2}
- **GIVEN** the script with a stub `ssh` that records any call
- **WHEN** it runs with the gate `deploy`, then with a REF `--upload-pack=x`, then with a DIR that is not a checkout
- **THEN** each exits 2 and the stub records nothing

#### Scenario: the install links the script and keeps a foreign file {#testing/FR-1457/S3}
- **GIVEN** an empty bin directory, then one holding a plain file `lagrange-ci`
- **WHEN** `mix gatehouse.ci.install --bin DIR` runs in each
- **THEN** the first holds a link to the checkout's script, and the second keeps its file and the task exits non-zero naming it

### Requirement: `testing/FR-1494` - a lock change selects by the dependencies it changed

`mix.lock` SHALL NOT be a global of the affected run. When `mix.lock` changed
between the base and the working tree, the affected run SHALL compare the two
locks and, for each entry that changed, SHALL select the test files whose
closure references a module of that dependency. For a git or path dependency
whose old and new revisions are both readable, it SHALL select only the test
files whose closure references a module defined in a file that differs
between the two revisions. For a Hex entry, or a revision it cannot read, it
SHALL select every test file of each app that depends on that dependency.
With `--explain`, each such file SHALL name the dependency and, when known,
the changed file of that dependency that selected it.

#### Scenario: a pin bump selects what loads the changed modules {#testing/FR-1494/S1}
- **GIVEN** a product whose only change is the `mix.lock` revision of a git dependency, where one file of the dependency changed between the two revisions, and two test files of which one references a module defined in that file
- **WHEN** `mix test.affected --since BASE` runs
- **THEN** the first test file is selected and the second is not, and `--explain` names the dependency and its changed file

#### Scenario: an unreadable revision selects the apps that depend on it {#testing/FR-1494/S2}
- **GIVEN** the same change where the old revision of the dependency cannot be read, or a Hex entry changed
- **WHEN** `mix test.affected --since BASE` runs
- **THEN** every test file of each app that depends on that dependency is selected, and no test file of an app that does not

### Requirement: `testing/FR-1086` - a tenant resource refuses every read without a tenant

The test kit SHALL provide a helper that, for every resource the isolation helper of `testing/FR-296` selects, runs each read the resource offers with no tenant: every read action, with generated arguments when it takes any, and a count, an existence check and a get by primary key through its primary read. Each SHALL end in an error that names the missing tenant. Any other outcome, an empty result included, SHALL fail the helper, naming the resource and the read. A resource whose multitenancy is declared global SHALL be listed by name as readable without a tenant and SHALL NOT fail. A read the helper cannot generate arguments for SHALL be reported as skipped, by name, and a run that checks no read SHALL fail.

#### Scenario: a read that bypasses the tenant {#testing/FR-1086/S1}
- **GIVEN** a resource with attribute multitenancy whose named read `:everything` declares `multitenancy :bypass`
- **WHEN** the helper runs over its domain
- **THEN** it fails naming the resource and `:everything`

#### Scenario: every kind of read is tried {#testing/FR-1086/S2}
- **GIVEN** a resource with attribute multitenancy, a primary read and a named read `:by_number` with a required argument, all keeping the tenant
- **WHEN** the helper runs over its domain
- **THEN** it passes and lists the primary read, `:by_number`, the count, the existence check and the get as checked

#### Scenario: a global resource is listed, not failed {#testing/FR-1086/S3}
- **GIVEN** a resource whose multitenancy declares `global? true`
- **WHEN** the helper runs over its domain
- **THEN** it does not fail on that resource and lists it by name as readable without a tenant

### Requirement: `testing/FR-1087` - the kit seeds a tenant's row under row-level security

The seed helper SHALL take a `tenant:` option and write the row as that tenant: the resource's multitenancy attribute SHALL hold the tenant, and the tenant setting the product declares (`testing/FR-304`) SHALL hold the tenant for that write only, so the policy's check admits the row. After the call the setting SHALL hold what it held before. A seed without `tenant:` SHALL behave as it does without row-level security. A tenant resource seeded without `tenant:` on a table whose policy binds the run's role SHALL fail before writing, naming the resource and the `tenant:` option, instead of the database's policy error.

#### Scenario: a tenant row under forced row-level security {#testing/FR-1087/S1}
- **GIVEN** a tenant table with row-level security enabled and forced, and a run's role that does not own it and is not exempt
- **WHEN** a test seeds a row of its resource with `tenant: a`
- **THEN** the row is written with its tenant attribute holding `a`, a read run for `a` finds it, and the tenant setting holds afterwards what it held before

#### Scenario: no tenant is named {#testing/FR-1087/S2}
- **GIVEN** the same table and role
- **WHEN** a test seeds a row of its resource without `tenant:`
- **THEN** the call fails naming the resource and `tenant:`, and no row is written

### Requirement: `testing/FR-1088` - a product compiles the web kit with only what it uses

A product that depends on `lagrange_test_kit_web` for its tests SHALL compile it alongside the platform packages the product itself depends on, and SHALL NOT fetch or compile a platform package that only the kit's own suite uses. No module from a dependency's `test/support` SHALL be compiled into the product's build. The product SHALL need no configuration for the kit beyond the options the kit's README lists. A kit module that needs a platform package the product does not depend on SHALL be left out of the product's build, and a use of it SHALL fail at compile time naming the package to add.

#### Scenario: a product with the resource layer only {#testing/FR-1088/S1}
- **GIVEN** a fixture product in a Mix project of its own that depends on `lagrange_resource`, `lagrange_test_kit` and `lagrange_test_kit_web`, with test config naming only its endpoint and its sign-in option
- **WHEN** its tests are compiled
- **THEN** the compile passes, `lagrange_kernel`, `lagrange_billing`, `lagrange_storage` and `lagrange_web_kit` are neither fetched nor compiled, and no module from a dependency's `test/support` is in the build

#### Scenario: a kit module that needs a missing package {#testing/FR-1088/S2}
- **GIVEN** the same fixture product
- **WHEN** one of its tests uses a kit module that needs `lagrange_web_kit`
- **THEN** the compile fails naming `lagrange_web_kit` as the package to add

### Requirement: `testing/FR-1182` - the test template holds a product's owner and application roles

When a product names an owner role and an application role for its
test database, the template SHALL be built with the migrations run as
the owner role, every table and sequence SHALL stay owned by the owner
role, the application role SHALL hold only the privileges the
product's role setup grants it, and the suite SHALL connect as the
application role. The template's name SHALL change when either role
changes. With one role named, the template SHALL be built as
`testing/FR-921` describes.

#### Scenario: owner and application roles {#testing/FR-1182/S1}
- **GIVEN** a product whose test config names owner role `shop_owner` and application role `shop_app`
- **WHEN** its suite starts and a test reads the owner of one of its tables and writes a row
- **THEN** the table's owner is `shop_owner`, the suite's connection is `shop_app`, and the write succeeds

#### Scenario: the application role cannot alter a table {#testing/FR-1182/S2}
- **GIVEN** the suite of S1
- **WHEN** a test connected as `shop_app` runs `ALTER TABLE` on one of the product's tables
- **THEN** the database refuses it with `must be owner`, as it does in production

#### Scenario: a changed owner role builds another template {#testing/FR-1182/S3}
- **GIVEN** a template built for `shop_owner` and `shop_app`
- **WHEN** a suite starts with owner role `shop_admin` and the same application role
- **THEN** it builds and uses a template of another name, and the first template is left as it was

### Requirement: `testing/FR-1183` - one helper signs a member in for a LiveView test

The web test kit SHALL provide a helper that, given a conn and a
member, returns a conn whose session holds that member signed in to
that member's tenant as a completed sign-in would leave it, so that a
LiveView mount on that conn runs as the member. A product SHALL be able
to name its own sign-in function once, and the helper SHALL then call
it instead. The routes suite's and journeys' `sign_in_as:` SHALL accept
the helper. A member with no tenant SHALL fail the helper naming the
member, before any request.

#### Scenario: a member mounts a members-only LiveView {#testing/FR-1183/S1}
- **GIVEN** a fixture web app on the platform's accounts with a LiveView behind sign-in that shows the current member's email and tenant, and a member of tenant `acme`
- **WHEN** a test signs the member in with the helper and mounts the LiveView
- **THEN** the mount succeeds and shows the member's email and `acme`, with no redirect to sign-in

#### Scenario: a product's own sign-in function {#testing/FR-1183/S2}
- **GIVEN** a fixture product whose config names its own sign-in function
- **WHEN** a test signs a member in with the helper
- **THEN** the product's function is called once with the conn and the member, and the mount runs as that member

#### Scenario: a member with no tenant {#testing/FR-1183/S3}
- **GIVEN** a user who belongs to no tenant
- **WHEN** a test signs the user in with the helper
- **THEN** the helper fails naming the user and that no tenant was found, and no request was made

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

### Requirement: `testing/FR-1012` — the transitions kit ships with `lagrange_resource`

The transitions kit, `Lagrange.Resource.Test.Transitions`, SHALL ship in
`lagrange_resource`'s `test_kit/` (`testing/FR-928`), reach a product's
test build, and stay out of its release. `use
Lagrange.Resource.Test.Transitions` SHALL derive the same tests it
derives today.

#### Scenario: a product reaches the transitions kit {#testing/FR-1012/S1}
- **GIVEN** a product depending on `lagrange_resource` as `testing/FR-928` prescribes, with a test that uses the transitions kit over a guarded resource
- **WHEN** the product's tests run and its release is built
- **THEN** the derived race runs, and the release holds no kit module

### Requirement: `testing/FR-1641` - a laws module names each resource no kit covers

`use LagrangeTestKit.Laws, domains: [...]` SHALL define, for each resource of the domains that no kit's law covers, one test tagged with the resource's subject key and skipped with a reason that names the resource and each extension it uses that the kits check of `testing/FR-1267` names as uncovered. When no resource of the domains has a law, the module SHALL instead define one test that fails, naming the domains and those extensions. A resource with at least one law SHALL run its laws as `testing/FR-1267` says, and the module SHALL NOT plan zero tests without saying so.

#### Scenario: an uncovered resource is skipped with its reason {#testing/FR-1641/S1}
- **GIVEN** a fixture domain with `Entry`, which a fixture kit covers, and `Memo`, which uses only a fixture extension no kit covers
- **WHEN** a module with `use LagrangeTestKit.Laws` over that domain runs
- **THEN** `Entry`'s laws run under their subject keys, and one test tagged `Memo`'s subject key is skipped with a reason naming `Memo` and the extension

#### Scenario: a module with no law at all fails {#testing/FR-1641/S2}
- **GIVEN** a fixture domain whose only resource is `Memo` of S1
- **WHEN** a module with `use LagrangeTestKit.Laws` over that domain runs
- **THEN** it holds exactly one test, and that test fails naming the domain and the uncovered extension

### Requirement: `testing/FR-1650` - a ci seat on this machine is the local seat

`Gatehouse.HeavyRun.Remote.ci_seats/1` SHALL leave out a configured ci
seat whose host, after any `user@`, is this machine by the test of
`testing/FR-1452` (hostname, its first label, `localhost`, or an
interface address), so the run is admitted by the local seat without an
ssh ask.

#### Scenario: the check host runs its own gate {#testing/FR-1650/S1}
- **GIVEN** `ci: [seats: [check: [host: "loop@127.0.0.1"]]]`
- **WHEN** `ci_seats/1` is read
- **THEN** it returns no seat and a gate run's route names no `check not answering`

### Requirement: `testing/FR-1651` - an unresolvable seat is dropped once

A configured ci or heavy seat whose host resolves through neither the
hosts file nor DNS SHALL be left out of the seats, and the gate run SHALL
print one line naming the seat, the name that did not resolve and the
fix (name it in the hosts file or in `.gatehouse.exs`), instead of
asking it over ssh.

#### Scenario: an alias that resolves nowhere {#testing/FR-1651/S1}
- **GIVEN** a ci seat `check` with host `check` that neither the hosts file nor DNS resolves
- **WHEN** a gate run routes
- **THEN** no ssh to `check` starts and the output has one line `ci seat check: host check does not resolve`

### Requirement: `testing/FR-1050` — every declared invariant gets a derived property test

For each invariant a resource declares, a suite that uses the invariants
kit on that resource SHALL derive a property test over generated sequences
of the invariant's `after` actions. It SHALL assert that the keyed check
of `platform/FR-127` refuses or reports exactly when a full scan of `on`
finds a broken row the sequence's last action touched; that a refused step
left no row written; and that a reporting step never returned an error.
Removing the after-action change SHALL make the derived test fail.

#### Scenario: the keyed check agrees with the full scan {#testing/FR-1050/S1}
- **GIVEN** a resource with one refusing invariant and a suite using the invariants kit on it
- **WHEN** the suite runs
- **THEN** a derived property test runs generated action sequences and passes, and deleting the invariant's after-action change makes it fail naming the invariant

### Requirement: `testing/FR-1532` - `--unpassed` drops recorded passes from a diff selection

`mix gatehouse.affected --unpassed` SHALL, together with `--since REF` or
`--since-base`, select only the files of that selection whose current key
has neither a recorded pass nor a recorded whole-file skip in the pass store.
When `--since-base` finds no fork, it SHALL reduce the every-test selection
the same way. Alone, `--unpassed` SHALL select what the task selects with no
flag. The count line SHALL name how many selected files the flag dropped,
and `--explain` SHALL print each dropped file with `recorded pass` or
`recorded skip`. Without `--unpassed` every selection SHALL stay as it is.

#### Scenario: a rerun on the same tree selects only the failed file {#testing/FR-1532/S1}
- **GIVEN** a git checkout on a branch whose commit changes a file that tests A and B reach, and a run of `mix gatehouse.affected --since-base` in which A passed and B failed
- **WHEN** `mix gatehouse.affected --since-base --unpassed --dry-run` runs on the same tree
- **THEN** it selects B only and the count line says one file had a recorded pass

#### Scenario: no fork still subtracts the passes {#testing/FR-1532/S2}
- **GIVEN** a checkout whose base ref does not exist and a recorded pass for test A of three test files
- **WHEN** `mix gatehouse.affected --since-base --unpassed --dry-run` runs
- **THEN** it prints the `no fork` line and selects the other two files

#### Scenario: explain names the dropped files and the flag alone changes nothing {#testing/FR-1532/S3}
- **GIVEN** the checkout of S1 after its first run
- **WHEN** `--since-base --unpassed --explain --dry-run` runs, and then `--unpassed --dry-run` and the task with no flag run
- **THEN** the first prints `A: recorded pass`, and the last two select the same files

### Requirement: `testing/FR-1533` - a store path outside the git directory is used as given

When `tests: [store:]` in `.gatehouse.exs` starts with `/` or `~`, the pass
store SHALL be that path, expanded, and SHALL NOT be placed under the git
common directory. A store name that is neither SHALL stay under the git
common directory. The skip, failure, duration, steady and step records SHALL
sit beside the store as they do for a relative name. Two clones that resolve
the same store SHALL each skip a test whose key the other recorded as
passed. `mix gatehouse.durations --store` SHALL print the resolved store
directory.

#### Scenario: two clones share one store {#testing/FR-1533/S1}
- **GIVEN** two separate git clones of one repository, each with `.gatehouse.exs` setting `tests: [store: STORE]` for one absolute `STORE` in a temp dir, and test A passed in the first clone
- **WHEN** `mix gatehouse.affected --dry-run` runs in the second clone on the same tree
- **THEN** A is not selected and `STORE` holds A's key, and neither git directory holds a store

#### Scenario: a home-relative store expands per user {#testing/FR-1533/S2}
- **GIVEN** `tests: [store: "~/passes"]` and `HOME` set to a temp dir
- **WHEN** `mix gatehouse.durations --store` runs
- **THEN** it prints `<HOME>/passes`

#### Scenario: a relative name stays under the git directory {#testing/FR-1533/S3}
- **GIVEN** the default setting `gatehouse-test-passes`
- **WHEN** a test passes and its key is recorded
- **THEN** the key file is under `<git common dir>/gatehouse-test-passes`

### Requirement: `testing/FR-1642` - a seat's green prepush keeps its test passes on the checkout that sent it

When a `prepush` a seat ran exits 0 on the tree this checkout holds, whether attached (`Gatehouse.HeavyRun.Remote.run/2`, `Gatehouse.HeavyRun.Remote.start/4`) or detached and settled (`Gatehouse.HeavyRun.Remote.settle/3`), the checkout SHALL record the key of every test file of that tree in its pass store, so its next selection of unpassed tests on a tree with the same keys holds none of them. A run that exits non-zero, a run on a tree this checkout does not hold, a `precommit` and a `step:NAME` run SHALL record no test pass.

#### Scenario: a green routed prepush leaves no unpassed test {#testing/FR-1642/S1}
- **GIVEN** a clean HEAD holding a test file with no recorded pass, and a seat that reports the HEAD's tree and exits 0
- **WHEN** the heavy queue runs `prepush` on the seat
- **THEN** the test file's key has a recorded pass in the checkout's store

#### Scenario: a red, moved or other-gate run records no test pass {#testing/FR-1642/S2}
- **GIVEN** the same checkout
- **WHEN** a seat exits 1 on its tree, a seat exits 0 on another tree, and a `precommit` and a `step:sobelow` run exit 0 on its tree
- **THEN** the test file's key has no recorded pass

### Requirement: `testing/FR-1547` - a package build rebuilds the dependents of a moved dependency

Before it compiles a directory that has its own build, the gate SHALL make Mix rebuild each Hex package of that build whose
dependency, direct or through others, has a built version other than the lock's or was compiled after it. When it marked a
package, it SHALL compile the directory itself whole. A build with no such package SHALL keep every stamp.

#### Scenario: a moved dependency rebuilds its dependents {#testing/FR-1547/S1}
- **GIVEN** a package build with `a` 1.0 and `b`, whose lock row lists `a`, and a lock that names `a` 1.1
- **WHEN** the directory compiles
- **THEN** the scm stamp of `b` was removed before the compile and the compile ran with `--force`

#### Scenario: a half raised build is found {#testing/FR-1547/S2}
- **GIVEN** a package build where `a` already has the lock's version and a stamp newer than that of `b`
- **WHEN** the directory compiles
- **THEN** the scm stamp of `b` was removed before the compile

#### Scenario: an unmoved lock removes nothing {#testing/FR-1547/S3}
- **GIVEN** a package build whose versions are the lock's and whose stamps follow the dependency order
- **WHEN** the directory compiles
- **THEN** every stamp is kept and the compile ran without `--force`

#### Scenario: the gettext extract runs after the marking {#testing/FR-1547/S4}
- **GIVEN** a package directory with its own build where `a` has a built version other than the lock's and `b` lists `a`
- **WHEN** the `gettext` step extracts that directory's catalogue
- **THEN** the scm stamp of `b` was removed before the extract's `mix` ran

### Requirement: `testing/FR-1063` - a canary result is reused only for the range it measured

The `canary` step's recorded outcome SHALL be reused only when the
pushed range's base commit, its head commit and every canary product's
fetched head are the ones the outcome was recorded for. A change in any
of them SHALL run the step again.

#### Scenario: the base moved {#testing/FR-1063/S1}
- **GIVEN** a recorded `canary` pass for base B1, head H and product heads P
- **WHEN** `origin/main` moves so the range's base is B2, with H and P unchanged, and `mix prepush` runs
- **THEN** the `canary` step runs again and its outcome is recorded for B2

#### Scenario: nothing moved {#testing/FR-1063/S2}
- **GIVEN** the recorded pass of S1
- **WHEN** `mix prepush` runs with base B1, head H and product heads P
- **THEN** the step's recorded pass is reused and no product is fetched

### Requirement: `testing/FR-1064` - the canary reads a product's own Mix projects

The removed-package check SHALL read a product's root `mix.exs` and, when
the root project declares `apps_path`, each `<apps_path>/*/mix.exs`, and
no other `mix.exs` file. It SHALL NOT select or skip files by the names
of the directories that hold them.

#### Scenario: an umbrella app whose name starts with test {#testing/FR-1064/S1}
- **GIVEN** a canary product with `apps_path: "apps"` whose `apps/testkit/mix.exs` lists a package the pushed range removes
- **WHEN** the pre-push to main runs
- **THEN** the push is refused naming `apps/testkit/mix.exs` and its line

#### Scenario: a fixture project is not the product {#testing/FR-1064/S2}
- **GIVEN** a canary product whose only mention of a removed package is in `fixtures/old/mix.exs`, outside its root project and its `apps_path`
- **WHEN** the pre-push to main runs
- **THEN** the check passes and names the package as unused by every product

### Requirement: `testing/FR-1065` - one gate run fetches each product once

Within one gate run, the removed-package check and the canary build SHALL
read the same fetched checkout of each canary product, fetched once.

#### Scenario: a push that removes a package {#testing/FR-1065/S1}
- **GIVEN** a pushed range that removes a package no product names, and two canary products
- **WHEN** `mix prepush` runs the `canary` step with the build on
- **THEN** each product's remote is fetched exactly once

### Requirement: `testing/FR-1066` - a package changed when the range touches a file it ships

For the Breaking report of `testing/FR-1044`, a package SHALL count as
changed when the pushed range touches a file it ships: a path its
`mix.exs` lists under `package: [files:]` when it declares one, and
otherwise its `lib/`, `priv/`, `config/` or `mix.exs`. A range touching
only its tests or docs SHALL NOT count.

#### Scenario: a config change {#testing/FR-1066/S1}
- **GIVEN** a pushed range that changes only `packages/p/config/config.exs`, no Breaking line in `packages/p/CHANGELOG.md`, and a failing canary product
- **WHEN** the canary runs
- **THEN** its report names `p` as missing a Breaking entry

#### Scenario: a declared asset {#testing/FR-1066/S2}
- **GIVEN** a package whose `mix.exs` lists `assets` under `package: [files:]`, and a range that changes only `assets/app.css` in it, with a failing canary product
- **WHEN** the canary runs
- **THEN** its report names the package as missing a Breaking entry

#### Scenario: tests only {#testing/FR-1066/S3}
- **GIVEN** a range that changes only `packages/p/test/p_test.exs`, and a failing canary product
- **WHEN** the canary runs
- **THEN** its report names no missing entry for `p`

### Requirement: `testing/FR-1067` - a session's background preparation outlives the hook

The steps the `SessionStart` hook of `testing/FR-1003` leaves running in
the background SHALL run in a new session and process group of their
own, so a hang-up or a termination sent to the hook's process group SHALL
NOT stop them. They SHALL still write the log and, when they pass, the
stamp.

#### Scenario: the hook's group is terminated {#testing/FR-1067/S1}
- **GIVEN** a `mix compile` that outlasts the hook's wait
- **WHEN** the hook returns and `SIGHUP` then `SIGTERM` are sent to the hook's process group
- **THEN** the background steps finish, and the stamp appears

### Requirement: `testing/FR-1068` - a worktree with no deps is prepared by the run that needs it

When a gate run starts in a linked worktree whose `deps/` is missing or
empty, the preparation of `testing/FR-1045` SHALL run before the root
Mix project is loaded, so the run proceeds with no command typed first.
A preparation that fails SHALL end the run naming the worktree and the
failed command.

#### Scenario: a fresh worktree with no deps {#testing/FR-1068/S1}
- **GIVEN** a linked worktree with no `deps/` directory and a main checkout whose `deps/` matches the lock
- **WHEN** `mix precommit` runs in the worktree
- **THEN** `deps/` holds the lock's deps and the run reaches its first gate step, with no `Unchecked dependencies` error

### Requirement: `testing/FR-1069` - the preparation stamp names the steps it covers

The stamp of `testing/FR-1003` SHALL hold, besides the lock's hash and
the env, the names of the preparation steps that passed for that lock. A
reader SHALL skip only the steps the stamp names. The lane preparation of
`testing/FR-1045` SHALL record only `deps.get`.

#### Scenario: a stamp from the lane preparation {#testing/FR-1069/S1}
- **GIVEN** a worktree whose stamp was written by the lane preparation after `mix deps.get` alone
- **WHEN** a session opens there
- **THEN** the hook runs `mix compile` and `mix gatehouse.githooks`, and not `mix deps.get`, and the stamp then names all three steps

#### Scenario: a full stamp {#testing/FR-1069/S2}
- **GIVEN** a stamp naming `deps.get`, `compile` and `gatehouse.githooks` for the current lock and env
- **WHEN** a session opens
- **THEN** `mix gatehouse.githooks` is the only `mix` command the hook runs

### Requirement: `testing/FR-1471` - the failed tests of a partition rerun in at most three boots

The rerun phase SHALL run all failed tests of a partition in one `mix test` boot with `--repeat-until-failure 2`, so that each runs three times. When a round of that boot fails, the phase SHALL boot again with the tests that have not failed yet, for the rounds left, and SHALL boot at most three times a partition. A failed test without a location, such as a failed `setup_all`, SHALL get a boot of its own, and a boot that ends naming no failed test SHALL fall back to one boot per test.

#### Scenario: seventeen failures need at most one boot per partition {#testing/FR-1471/S1}
- **GIVEN** a prepush with 8 partitions and 17 failed tests that pass alone
- **WHEN** the rerun phase runs
- **THEN** it boots `mix test` at most 8 times, once per partition that has failures

#### Scenario: a red round does not cut the other tests' runs short {#testing/FR-1471/S2}
- **GIVEN** a partition with two failed tests, one of which fails on its first rerun
- **WHEN** the rerun phase runs
- **THEN** the other test runs three times in all, over at most three boots

### Requirement: `testing/FR-1472` - the rerun partitions run in parallel when every failure is rerun

With `GATEHOUSE_KEEP_GOING=1` the rerun partitions SHALL run in parallel within the lane budget of the host. Under the stop rule of `testing/FR-1302` they SHALL run one after another in the order their lanes failed.

#### Scenario: reruns overlap {#testing/FR-1472/S1}
- **GIVEN** `GATEHOUSE_KEEP_GOING=1`, failures in 4 partitions and a budget for 4 lanes
- **WHEN** the rerun phase runs
- **THEN** the 4 rerun boots run at the same time

#### Scenario: the stop rule keeps reruns in order {#testing/FR-1472/S2}
- **GIVEN** the stop rule and failures in 2 partitions
- **WHEN** the first partition's rerun confirms a failure
- **THEN** the second partition is not rerun and its tests are named not rerun

### Requirement: `testing/FR-1473` - a test that fails alone stays red

A test that fails in any repeat of its rerun SHALL be reported red, and a test that passes all repeats SHALL be recorded in the flake ledger as before.

#### Scenario: a real failure is not hidden by batching {#testing/FR-1473/S1}
- **GIVEN** two failed tests in one partition, one of which fails every run
- **WHEN** the rerun phase runs
- **THEN** that test is red and the other is recorded as a flake

### Requirement: `testing/FR-1316` - a prepush whose base moved while it waited refreshes inside its seats

When the local base of a `prepush` is behind its upstream after the fetch of `testing/FR-1234`, and `GATEHOUSE_BASE_REFRESH` names a command, the gate SHALL keep holding the seats it took and run that command in the checkout. When the command exits 0 and the local base is no longer behind, the gate SHALL print `base moved to <short sha>: refreshed`. It SHALL then run the gate again as a child process inside the same seats, taking no further seat, and exit with the child's code. A refresh command that exits non-zero SHALL end the run before its first step, as `testing/FR-1234` refuses, with the command's last output line added. One run SHALL refresh at most twice. A base behind for a third time SHALL be refused as `testing/FR-1234` refuses. Without the variable, `testing/FR-1234` SHALL apply unchanged.

#### Scenario: main moved during the wait {#testing/FR-1316/S1}
- **GIVEN** a fixture checkout whose local `main` is A and whose `origin/main` is B, a descendant of A, a `GATEHOUSE_BASE_REFRESH` command that fast-forwards the local `main` to B, and `GATEHOUSE_HOST_HEAVY_RUNS=1`
- **WHEN** `mix prepush` takes the host seat and starts
- **THEN** the log holds `base moved to <B short>: refreshed`, the base line names B, the steps run, and the host seat records show one holder for the whole run

#### Scenario: the refresh fails {#testing/FR-1316/S2}
- **GIVEN** the checkout of S1 and a refresh command that prints `merge conflicts in mix.lock` and exits 1
- **WHEN** `mix prepush` starts
- **THEN** it refuses before any step, names A, B and `merge conflicts in mix.lock`, and exits non-zero

#### Scenario: no refresh command {#testing/FR-1316/S3}
- **GIVEN** the checkout of S1 and no `GATEHOUSE_BASE_REFRESH`
- **WHEN** `mix prepush` starts
- **THEN** it refuses before any step as `testing/FR-1234/S1` does

#### Scenario: main keeps moving {#testing/FR-1316/S4}
- **GIVEN** the checkout of S1 and a refresh command after which `origin/main` has moved again, three times in a row
- **WHEN** `mix prepush` starts
- **THEN** it refreshes twice, refuses before any step on the third behind base, and exits non-zero

### Requirement: `testing/FR-1256` — Ash builder calls and MFA tuples count as calls

`Callers.read/1` SHALL count a call to `Ash.Changeset.for_create/4`,
`for_update/4`, `for_destroy/4`, `for_action/4`, `Ash.Query.for_read/4`
and `Ash.ActionInput.for_action/4` whose action argument is a literal atom
and whose subject resolves to a resource module as a call to that action
of that resource, under `actions:`, and SHALL list a builder it cannot
resolve under `ambiguous:` with its caller node. It SHALL NOT count calls
inside `Ash.can?` or `Ash.can`. It SHALL read a literal `{Module, :name,
args}` of a scanned module, with `args` a list, as a call to every
`Module.name` of arity at least `length(args)`, and with `args` not a
list as a call to every arity; a tuple whose module is not scanned adds no
call.

#### Scenario: a builder names an action {#testing/FR-1256/S1}
- **GIVEN** a module that calls `Ash.Changeset.for_create(Post, :publish, params)` and another that passes a variable as the action
- **WHEN** the callers are read
- **THEN** the first is a caller of the `publish` action of `Post`, and the second is listed under `ambiguous:` and counts for no action

#### Scenario: a permission check runs nothing {#testing/FR-1256/S2}
- **WHEN** a module calls `Ash.can?({Post, :publish}, actor)` and nothing else
- **THEN** `publish` has no caller

#### Scenario: a tuple reference counts {#testing/FR-1256/S3}
- **GIVEN** a module holding `{Worker, :run, [1]}`, with `Worker.run/2` defined, and a module holding `{:ok, :done, []}`
- **WHEN** the callers are read
- **THEN** the first module calls `Worker.run/2` and the second adds no call

### Requirement: `testing/FR-1257` — the call graph has nodes with arity and lines

`Callers.read/1` SHALL return, beside `modules` and `calls` unchanged, a
`graph` whose nodes are `{module, name, arity}` and whose edges run from
the calling node to the called `{module, name, arity}`, each edge with the
source lines of its calls. A call in a macro-expanded clause SHALL belong
to the node of the function that expanded it.

#### Scenario: an edge names the calling function and line {#testing/FR-1257/S1}
- **WHEN** `A.f/1` calls `B.g/2` on line 12
- **THEN** the graph holds the edge `{A, :f, 1}` to `{B, :g, 2}` with line 12, and `calls` still lists `A` as a caller of `{B, :g, 2}`

#### Scenario: a local call is an edge {#testing/FR-1257/S2}
- **WHEN** `A.f/1` calls its own private `h/0`
- **THEN** the graph holds the edge `{A, :f, 1}` to `{A, :h, 0}`

### Requirement: `testing/FR-1258` — a facade rule is config

`package_surface:` SHALL take `facades:`, the modules (with their
submodules) that may call a namespace, `from:` the namespace, `exempt:`
further modules, and `routes:` a list of `{prefix, facade}`. The surface
step SHALL fail on a `lib/` module outside `facades:` and `exempt:` that
calls or captures a function of `from:` or a submodule, naming the file,
the line, the call and the facade of the longest matching route, or the
`default_route:` when none matches. Test modules SHALL NOT be read. With
no `facades:` key the step SHALL behave as before.

#### Scenario: a call outside a facade fails {#testing/FR-1258/S1}
- **GIVEN** `facades:` with one facade module of a product, `from: "Lagrange"`, a route from `"Lagrange.Resource"` to that facade and a page module under `lib/` that calls `Lagrange.Resource.get/1`
- **WHEN** the surface step runs
- **THEN** it fails naming the page module, its file and line, the call and the facade

#### Scenario: a facade, an exempt module and a test pass {#testing/FR-1258/S2}
- **WHEN** a submodule of the facade, an `exempt:` module and a test module each call `Lagrange.Resource.get/1`
- **THEN** the step reports nothing for them

#### Scenario: a capture counts {#testing/FR-1258/S3}
- **WHEN** a module outside the facades holds `&Lagrange.Resource.get/1`
- **THEN** the step fails on it

### Requirement: `testing/FR-9333` - a session's build root keeps its links

The plugin's SessionStart hook SHALL point each link of the session's build
root (`MIX_BUILD_ROOT`, when it lies under the checkout's `_build`) that
resolves to nothing at what the checkout's own link of the same relative
path names.

#### Scenario: a build root copied from `_build/test` {#testing/FR-9333/S1}
- **GIVEN** `_build/as-USER/test` copied from `_build/test`, whose `lib/app/priv` link `../../../../deps/app/priv` then resolves to nothing
- **WHEN** a session starts with `MIX_BUILD_ROOT` at `_build/as-USER`
- **THEN** `_build/as-USER/test/lib/app/priv` reaches the checkout's `deps/app/priv`

### Requirement: `testing/FR-2075` - CI seats come from the fleet's check hosts

`Remote.ci_seats/1` SHALL, when a fleet file declares the repository, return the seats of the fleet's check hosts in the fleet's order, and `ci: [seats:]` SHALL only override a seat's options. It SHALL refuse a seat whose host the fleet does not list, naming the host, and SHALL report a seat unfit when its host cannot fetch the repository's dependencies, before any run is sent there.

#### Scenario: the CI host is a seat, dev1 is not {#testing/FR-2075/S1}
- **GIVEN** a fleet listing check host `ci` and a `.gatehouse.exs` whose `ci: [seats:]` names `dev1`
- **WHEN** `ci_seats/1` runs
- **THEN** it returns `ci` and refuses `dev1`, naming it

#### Scenario: a seat that cannot fetch deps is unfit {#testing/FR-2075/S2}
- **GIVEN** a seat whose dependency fetch fails
- **WHEN** the seat check runs
- **THEN** the seat is reported unfit with the fetch error and no run is sent to it

### Requirement: `testing/FR-9182` - a trunk push never runs a whole precommit

`mix gatehouse.passed precommit COMMIT` SHALL pass, short of a pass recorded
on COMMIT's tree or a `prepush` pass, on the newest of COMMIT's last 50
ancestors with a recorded precommit pass when every path changed between it and
COMMIT is under `openspec/` or `docs/` or ends in `.md`, outside any
`priv/gettext/`. Otherwise, when the checkout is clean at COMMIT, it SHALL run
`mix gatehouse.run precommit --since ANCESTOR` and pass when that is green;
with the checkout elsewhere it SHALL refuse naming that command. With no passed
ancestor it SHALL refuse as before. It SHALL never run the whole gate.
`mix gatehouse.run precommit --since REF` SHALL scope the precommit's steps by
the paths changed since REF, as it scopes every other gate
(`verification/FR-1180`).

#### Scenario: a passed tree under another commit {#testing/FR-9182/S1}
- **GIVEN** a recorded precommit pass on a tree
- **WHEN** a commit with that same tree is pushed
- **THEN** the push passes and no step runs

#### Scenario: only paths no compile or test reads changed {#testing/FR-9182/S2}
- **GIVEN** a passed ancestor, and since it only an OpenSpec `contract.yaml`, a file under `docs/` and a `README.md` changed
- **WHEN** the head is pushed
- **THEN** the push passes naming the ancestor whose pass stands, and no step runs

#### Scenario: code changed since a passed ancestor {#testing/FR-9182/S3}
- **GIVEN** a passed ancestor, and since it a code file or a file under `priv/gettext/` changed
- **WHEN** the head is pushed from a checkout clean at it
- **THEN** only `mix gatehouse.run precommit --since ANCESTOR` runs and its exit decides
- **AND** from a checkout elsewhere the push is refused naming that command, and with no passed ancestor it is refused, both running no step

#### Scenario: precommit since a ref {#testing/FR-9182/S4}
- **GIVEN** a step scoped to `lib/**` and a step with no scope
- **WHEN** `precommit` runs since a ref after which only `notes.md` changed, then since one before a change to `lib/a.ex`
- **THEN** only the unscoped step runs first, and both run second

### Requirement: `testing/FR-2190` - the tenant table is the product's to name

`LagrangeTestKit.Database.delete_tenant!/2` and the world sweep SHALL delete a tenant's own row from the table `tenant_table:` of `config :lagrange_test_kit, LagrangeTestKit.Database` names, and from `tenants` when the key is unset.

#### Scenario: a declared tenant table is cleaned {#testing/FR-2190/S1}
- **GIVEN** `tenant_table: "kit_companies"` and a committed row of that table
- **WHEN** `delete_tenant!/2` runs for the row's id
- **THEN** the row is gone

#### Scenario: the default is unchanged {#testing/FR-2190/S2}
- **GIVEN** no `tenant_table:` key
- **WHEN** `Database.tenant_table/0` is read
- **THEN** it returns `"tenants"`

### Requirement: `testing/FR-2078` - a prepush verdict is published by tree

`mix gatehouse.run prepush --publish REMOTE` SHALL push the run's verdict,
red or green, to REMOTE as `refs/verdicts/prepush/<tree>`, naming the tree,
the commit, the seat (`GATEHOUSE_SEAT`, else the host name), the gatehouse
version and each step's name, status and whether it passed. A step passes
when it is green and not `skipped`. `Gatehouse.Verdict.lookup/2` SHALL
fetch that ref for a tree and return its verdict, and nil when REMOTE holds
none for that tree.

#### Scenario: a verdict is found after an amend that keeps the tree {#testing/FR-2078/S1}
- **GIVEN** a green verdict published for the tree of HEAD
- **WHEN** HEAD is amended with the same tree and another clone looks up that tree
- **THEN** it reads the verdict with its tree, seat and each step passed

#### Scenario: another tree reads no verdict {#testing/FR-2078/S2}
- **GIVEN** a verdict published for tree T
- **WHEN** a clone looks up tree T2
- **THEN** it reads nil

#### Scenario: a red step is published and named {#testing/FR-2078/S3}
- **GIVEN** a run whose `test` step failed and whose `audit` step was skipped
- **WHEN** its verdict is published and looked up
- **THEN** its status is `failed` and its failed steps are `test` and `audit`

### Requirement: `testing/FR-2079` - a read-only shared pass store joins the selection

Before `Gatehouse.Tests.Affected.select/3` selects, it SHALL copy into the
local store each pass the shared store `GATEHOUSE_SHARED_PASSES` (a
directory or `HOST:PATH`) holds and the local store lacks, by closure key,
and SHALL NOT write the shared store. When the shared store cannot be
listed, the selection SHALL use the local store and print one line saying
so.

#### Scenario: a file passed in the shared store under its key is not selected {#testing/FR-2079/S1}
- **GIVEN** a shared store holding a pass under test A's current key
- **WHEN** a selection runs
- **THEN** A is not selected and the shared store is unchanged

#### Scenario: a shared pass under another key selects the file {#testing/FR-2079/S2}
- **GIVEN** a shared store holding a pass under test A's key, and a change in A's closure since
- **WHEN** a selection runs
- **THEN** A is selected

#### Scenario: an unreachable shared store degrades to the local one {#testing/FR-2079/S3}
- **GIVEN** a shared store path that does not exist
- **WHEN** a selection runs
- **THEN** it prints one `shared passes unreachable` line and selects on the local store

### Requirement: `testing/FR-2080` - a test red twice on unrelated trees is quarantined

A suite run SHALL record each red test file with the tree and whether the
diff from the base reached its closure. When a red file's closure is not
reached and the record holds an unreached red of the same file on another
tree, the run SHALL quarantine the file with the two trees, their messages
and the tracked item `unrelated-red/<file>`, and SHALL take its lane's
verdict from its other files. A reached red SHALL fail whatever the file's
history. An empty diff SHALL count as reaching every file, so a run on the
base's own tree SHALL quarantine none and SHALL fail for each red file.
`mix gatehouse.quarantine` SHALL list each quarantined file.

#### Scenario: the second unrelated red quarantines the file {#testing/FR-2080/S1}
- **GIVEN** a file red on tree A, whose diff does not reach it
- **WHEN** it is red on tree B, whose diff does not reach it either
- **THEN** it is quarantined with its item and the trees A and B, and is not counted red

#### Scenario: a reached red still fails {#testing/FR-2080/S2}
- **GIVEN** a file with an earlier unrelated red
- **WHEN** it is red on a tree whose diff reaches its closure
- **THEN** it is counted red and not quarantined

#### Scenario: a first unrelated red is not quarantined {#testing/FR-2080/S3}
- **GIVEN** a file with no recorded red
- **WHEN** it is red on a tree whose diff does not reach it
- **THEN** it is counted red and its red is recorded for the next run

#### Scenario: a red on the base's own tree counts every time {#testing/FR-2080/S4}
- **GIVEN** a file quarantined by reds on two lanes
- **WHEN** it is red in two proofs of `main`, each at another commit of `main`
- **THEN** both proofs count it red

### Requirement: `testing/FR-9177` - a lane is seeded from a current build of its sibling

Before `gatehouse.lane.new` copies a lock-equal sibling's build into a new lane (`testing/FR-1326`), it SHALL bring that sibling's test build current once when an app of it has no `compile.elixir_scm` manifest, by `mix deps.loadpaths` in the sibling with `MIX_ENV=test` under Mix's build lock, so lanes made at once compile the stale dependencies once instead of each lane compiling all of them. That run SHALL be bounded by the bounded runner's hang bound; when it fails or ends at the bound, the lane SHALL be seeded from the build as it is, and a note on stderr SHALL name the process Mix reported holding the lock.

#### Scenario: a stale sibling build is brought current there once {#testing/FR-9177/S1}
- **GIVEN** a sibling whose test build of `app` holds no `compile.elixir_scm`
- **WHEN** a lane is warmed from it, and warmed again
- **THEN** `mix deps.loadpaths` ran once in the sibling with `MIX_ENV=test`, the lane holds the manifest it wrote, and the second warm ran no mix

#### Scenario: a wait on the sibling's build lock ends at the bound and names the holder {#testing/FR-9177/S2}
- **GIVEN** a stale sibling whose `mix` prints "Waiting for lock on the build directory (held by process 4242)" and then waits without output
- **WHEN** a lane is warmed from it with a hang bound of one second
- **THEN** the warm returns within seconds with the build copied, and stderr names process 4242

### Requirement: `testing/FR-9178` - no account's own build root is cloned into a lane

Cloning a checkout's `_build` into a lane SHALL leave out each `_build/as-USER` directory, the build root of one account's turns (`deployment/FR-494`), at the top level and in each package.

#### Scenario: a clone leaves out each account's own build root {#testing/FR-9178/S1}
- **GIVEN** a checkout with `_build/test`, `_build/as-dev2bel` and `_build/gatehouse_prepared`
- **WHEN** its build is cloned into a lane
- **THEN** the lane's `_build` holds `test` and `gatehouse_prepared` only

### Requirement: `testing/FR-9180` - waiting test lanes share eligible machine ports

Gatehouse SHALL honor earlier live machine-slot requests across worktrees
sharing a seat directory and port base. It SHALL preserve the planned pool
size, explicit pins, turn ports and the reserve of `testing/FR-1602`.
It SHALL distinguish a machine wait from test execution and report the port
and elapsed wait when a blocked lane starts.

#### Scenario: the next lane yields one free port to an older waiter {#testing/FR-9180/S1}
- **GIVEN** a waiting lane and two ports becoming free before it retries
- **WHEN** a later lane requests either port and another requests only the first
- **THEN** the later wide request can use the second and the first goes to the older waiter before the narrow request
- **AND** the completed requests leave no wait records

#### Scenario: a waiting lane can use recovered room {#testing/FR-9180/S2}
- **GIVEN** a single planned port held by another runner and fresh memory for two lanes
- **WHEN** load is high, then both measured averages fall below the configured ceiling
- **THEN** the unpinned head waits through high load and may take the second port without changing its plan
- **AND** missing measurements or a pinned count prevent expansion

#### Scenario: a local reservation can still be waiting {#testing/FR-9180/S3}
- **GIVEN** a lane holds a local pool reservation and waits for a machine slot
- **WHEN** the runner reports progress and publishes its board
- **THEN** both count it as waiting and progress names the machine wait
- **AND** after admission both can count it as running

#### Scenario: a higher port counts against the reserve {#testing/FR-9180/S4}
- **GIVEN** memory below reserve, an unpinned plan of one and a busy second lane port
- **WHEN** the first port is free
- **THEN** the lane waits until the other port is released or memory recovers

#### Scenario: higher measured cost limits borrowing {#testing/FR-9180/S5}
- **GIVEN** memory sufficient for a second default lane but insufficient for the measured lane
- **WHEN** a blocked head considers a higher port
- **THEN** it waits until memory covers its measured cost as well as the planned lanes and reserve
- **AND** admission writes one machine-slot wait event with elapsed milliseconds and port

### Requirement: `testing/FR-9181` - a local agent can collect a detached precommit

Gatehouse SHALL allow local submission of the normal precommit alias and
collection by id without holding a whole-run seat for the wait. Submission
SHALL identify a pending job. Only collection of the matching completed
job and a valid verdict for the current tree SHALL report a pass.

#### Scenario: two requests share one running check {#testing/FR-9181/S1}
- **GIVEN** an agent submitted a precommit and the worktree is unchanged
- **WHEN** another request arrives and a wait times out
- **THEN** both requests identify the same live job and the wait returns 75 without stopping the worker
- **AND** a changed tree cannot join that job, and collection returns a nonzero child exit even if the log claims success

#### Scenario: collecting the submitted tree {#testing/FR-9181/S2}
- **GIVEN** a previous precommit passed on this tree
- **WHEN** a new worker exits zero
- **THEN** collection requires this job's own valid green verdict on the tree that is still present
- **AND** an alias attempting to record another tree receives 75 and records no pass

#### Scenario: a worker result is unusable {#testing/FR-9181/S3}
- **GIVEN** a detached job has ended
- **WHEN** its completion record is missing or malformed
- **THEN** collection returns 75 and an unknown job cannot be collected

#### Scenario: two worktrees share an immutable submission {#testing/FR-9181/S4}
- **GIVEN** two linked worktrees at the same HEAD with identical submitted tree, base, actor, mode and verdict inputs
- **WHEN** both request a detached snapshot and one edits its input
- **THEN** one check reads the submitted content, both receive its id and the unrelated edit survives cleanup
- **AND** the edited worktree cannot claim a green result for its new contents

#### Scenario: the gate acknowledges a cache hit {#testing/FR-9181/S5}
- **GIVEN** a reusable verdict for the submitted tree
- **WHEN** the gate validates that verdict and skips its steps
- **THEN** it acknowledges the current job and the unchanged submitter can collect the result

#### Scenario: a pending loop task is idempotent {#testing/FR-9181/S6}
- **GIVEN** the runner submitted a task commit to its background worker
- **WHEN** it submits the same id again while that worker is live
- **THEN** one verdict is delivered and a retry after collection can run

### Requirement: `testing/FR-1124` - a package's lanes wait only for the builds they read

In a push gate, a lane of the suites step SHALL start once `compile` and every build-writing step's work on that lane's package and the packages it depends on have passed, and SHALL NOT wait for a build writer's work on any other package. `boundary.packages` SHALL report each package as it finishes it, so its lanes can start before the step ends.

#### Scenario: an unrelated package still compiling {#testing/FR-1124/S1}
- **GIVEN** a push gate whose `boundary.packages` has finished package A and is still compiling package B, which A does not depend on
- **WHEN** A's lane is ready
- **THEN** it starts before `boundary.packages` ends

#### Scenario: a dependency still compiling {#testing/FR-1124/S2}
- **GIVEN** the state of S1, where package C depends on B
- **WHEN** C's lane is ready
- **THEN** it starts only after `boundary.packages` has finished B

### Requirement: `testing/FR-1125` - a static step skips a project whose inputs already passed

`boundary.packages` and `sobelow` SHALL record a project as passed in the pass store under a hash of its inputs, and SHALL skip, printing it as passed on that hash, a project whose hash has a recorded pass. For `sobelow` the inputs SHALL be the project's files outside `test/`, `deps/` and `_build/`, the step's configuration and the tool's version. For `boundary.packages` they SHALL be those, the lock, and the files of each path dependency the project compiles against at runtime; a path dependency declared `only:` a subset of `[:dev, :test]` SHALL enter only through the files the project's `mix.exs` evaluates from it and the files of its modules the project's `lib` names, whatever its `runtime:`. A project with an input that cannot be hashed, or whose dependency declarations cannot be read, SHALL be run. A failure, a finding or an interrupted run SHALL record no pass, and `mix prepush --all` SHALL run every project.

#### Scenario: an unchanged package {#testing/FR-1125/S1}
- **GIVEN** two fixture packages, both recorded passing `boundary.packages` and `sobelow`
- **WHEN** one source file of the first changes and the gate runs both steps
- **THEN** each step runs the first package and prints the second as passed on its hash

#### Scenario: a path dependency changed {#testing/FR-1125/S2}
- **GIVEN** the state of S1, where the second package depends on the first by path
- **WHEN** a module of the first that the second calls changes
- **THEN** `boundary.packages` runs both packages

#### Scenario: a finding records nothing {#testing/FR-1125/S3}
- **GIVEN** a fixture package with a Sobelow finding not in its skips file
- **WHEN** the step runs twice on the same tree
- **THEN** both runs scan the package and fail

#### Scenario: a dev-only dependency changed {#testing/FR-1125/S4}
- **GIVEN** two fixture packages recorded passing both steps, where the second declares the first `only: :test` with no `runtime:` option, and again `only: [:dev, :test], runtime: false`, and its `mix.exs` evaluates one file of it
- **WHEN** a `lib` module of the first changes
- **THEN** both steps run the first package and print the second as passed; when instead the evaluated file changes, `boundary.packages` runs both and `sobelow` runs only the first

#### Scenario: sobelow ignores dependencies {#testing/FR-1125/S5}
- **GIVEN** the runtime path dependency of S2
- **WHEN** a module of the first package changes
- **THEN** `sobelow` runs the first package only, and `boundary.packages` runs both, as in S2

### Requirement: `testing/FR-1289` - packages compile alone skips a package whose inputs passed

`packages compile alone` SHALL record each package it compiled alone as passed in the pass store under the project hash of `testing/FR-1125`, and SHALL skip, printing it as passed on that hash, a package whose hash has a recorded pass. The starter product's install, boot and run SHALL be keyed on the hashes of every kernel package and the starter's template together, and SHALL run when any of them has no pass. A failure or an interrupted run SHALL record no pass, and `mix prepush --all` SHALL compile every package and run the starter.

#### Scenario: one changed package compiles alone {#testing/FR-1289/S1}
- **GIVEN** a pass store holding a pass for every package and the starter, and a lane that edits one file in `packages/lagrange_resource/lib`
- **WHEN** `packages compile alone` runs
- **THEN** `lagrange_resource` and each package of the step that compiles against it run, every other package is printed passed on its hash, and the starter runs

#### Scenario: a test-only change skips every package {#testing/FR-1289/S2}
- **GIVEN** the pass store of S1 and a lane that edits only files under `packages/lagrange_loop/test`
- **WHEN** `packages compile alone` runs
- **THEN** no package compiles and the starter does not run

#### Scenario: a failure records no pass {#testing/FR-1289/S3}
- **GIVEN** a package whose compile alone fails
- **WHEN** the step runs twice on the same tree
- **THEN** the package compiles both times

#### Scenario: `--all` runs everything {#testing/FR-1289/S4}
- **GIVEN** the pass store of S1
- **WHEN** `mix prepush --all` runs the step
- **THEN** every package compiles and the starter runs

### Requirement: `testing/FR-1290` - gettext and openspec.check in a prepush run on what changed

`gettext` SHALL extract and compare the catalogue of each package that has a `priv/gettext` and whose `testing/FR-1125` project hash has no recorded pass, SHALL record a pass for each package that matched, and SHALL print every other package as passed on its hash. A prepush SHALL run `openspec.check` without `--all`, so each of its checks that declares `paths:` is reported passed earlier on its `testing/FR-1186` content key and every check without `paths:` runs. `mix prepush --all` SHALL run every package's extract and every check.

#### Scenario: gettext extracts one package {#testing/FR-1290/S1}
- **GIVEN** a pass store holding a gettext pass for every package, and a lane that edits a `gettext` call in one package
- **WHEN** `gettext` runs in a prepush
- **THEN** that package's catalogue is extracted and compared, and every other package is printed passed on its hash

#### Scenario: an untouched spec tree reuses its checks {#testing/FR-1290/S2}
- **GIVEN** a recorded pass for each `openspec.check` check that declares `paths:`, and a lane that edits no file those globs match
- **WHEN** a prepush runs `openspec.check`
- **THEN** each of those checks is reported passed earlier, each check without `paths:` runs, and the step's command line holds no `--all`

#### Scenario: `--all` runs every extract and check {#testing/FR-1290/S3}
- **GIVEN** the pass stores of S1 and S2
- **WHEN** `mix prepush --all` runs
- **THEN** every package's catalogue is extracted and every `openspec.check` check runs

### Requirement: `testing/FR-1291` - the prepush log names what bounded its tests

In a prepush, the test step SHALL print, as each lane ends, one line `lane NAME: T tests, A async modules, S sync modules, W s`, with `W` the lane's wall seconds, and at its end the ten rows of `testing/FR-1245` that bounded it most instead of five. The lines SHALL change no test and fail no gate.

#### Scenario: a lane's totals {#testing/FR-1291/S1}
- **GIVEN** a lane of three modules, two async with 4 tests each and one sync with 2 tests, that ran for 12 seconds
- **WHEN** the lane ends in a prepush
- **THEN** the log holds `lane NAME: 10 tests, 2 async modules, 1 sync modules, 12 s`

#### Scenario: ten bounding rows {#testing/FR-1291/S2}
- **GIVEN** recorded durations for twelve modules
- **WHEN** the test step of a prepush ends
- **THEN** the log holds ten serial rows, ranked as `mix gatehouse.durations --serial` ranks them

#### Scenario: precommit keeps five {#testing/FR-1291/S3}
- **GIVEN** the durations of S2
- **WHEN** the test step of `mix precommit` ends
- **THEN** its log holds five serial rows

### Requirement: `testing/FR-1306` - `sobelow` and `packages compile alone` pass earlier on their inputs

When every project of `sobelow` is skipped on its `testing/FR-1125` hash, or every package of `packages compile alone` is skipped on its `testing/FR-1289` hash, the step SHALL start no scan or compile process, SHALL end within 5 seconds, and SHALL be printed and counted with the steps passed earlier in the run's summary. A step with at least one project to run SHALL run as those requirements say and SHALL NOT be counted as passed earlier.

#### Scenario: an unchanged package tree passes earlier {#testing/FR-1306/S1}
- **GIVEN** a fixture repository whose every project has a recorded pass of both steps on its hash
- **WHEN** a commit changes only a Markdown file and the gate runs
- **THEN** each step ends within 5 s, no `sobelow` or `mix compile` process starts, and the summary counts both among the steps passed earlier

#### Scenario: a changed package runs {#testing/FR-1306/S2}
- **GIVEN** the state of S1
- **WHEN** one source file of one package changes and the gate runs
- **THEN** each step runs the projects whose hash has no pass, and neither step is counted as passed earlier

### Requirement: `testing/FR-929` — allowed debt has an owner and an end

A row allowing a violation SHALL name an owner and an end date. The gate SHALL fail when a row is past its end date or lacks either field.

#### Scenario: a row past its date {#testing/FR-929/S1}
- **WHEN** the date is after a debt row's end date
- **THEN** the gate fails and names the row and its owner

#### Scenario: a row without an owner {#testing/FR-929/S2}
- **WHEN** a debt row has no owner
- **THEN** the gate fails and names the row

#### Scenario: a limit {#testing/FR-929/S3}
- **WHEN** a size limit row has no date
- **THEN** the gate passes

### Requirement: `testing/FR-930` — every ratchet falls the same way

A count below its row SHALL pass and print the lower row. A row whose subject no longer exists SHALL fail. Rewriting a row SHALL keep its owner and date. Each ratchet file's kind SHALL name an owner and, for a limit kind, a headroom count or `ratchet: :down`; a limit kind with neither SHALL fail. A write that lowers a limit row SHALL set it to the measure plus its kind's headroom, and never above the old row.

#### Scenario: a stale row {#testing/FR-930/S1}
- **WHEN** a row names a key that no longer exists, in any ratchet file
- **THEN** the gate fails and names the row

#### Scenario: rewriting a row {#testing/FR-930/S2}
- **WHEN** a write lowers a row's count
- **THEN** the row's owner and end date are unchanged

#### Scenario: a lowered limit keeps its headroom {#testing/FR-930/S3}
- **GIVEN** a limit kind with `headroom: 80`, a row of 1000 and a measure of 800
- **WHEN** a write lowers the row
- **THEN** the row reads 880, and with a measure of 950 the same write leaves it at 1000

### Requirement: `testing/FR-9160` - a package test inherits no git location from its caller

Every package test VM SHALL delete `GIT_DIR`, `GIT_WORK_TREE`,
`GIT_INDEX_FILE`, `GIT_COMMON_DIR`, `GIT_OBJECT_DIRECTORY`,
`GIT_ALTERNATE_OBJECT_DIRECTORIES` and `GIT_PREFIX` from its environment
before its first test, through the one helper the test recorder calls, so a
`git` a test runs acts only on the repository its arguments or its directory
name.

#### Scenario: a bare init under a caller's GIT_DIR stays in its own directory {#testing/FR-9160/S1}
- **GIVEN** a caller repository and the seven variables set to point at it, as
  a git hook or a `git -C` wrapper passes them to a child
- **WHEN** a test VM started with that environment runs the helper, then a
  path-less `git init --bare` in an empty directory
- **THEN** none of the seven variables is set, the empty directory holds the
  new repository, and the caller's `core.bare` is still `false`, where without
  the helper the same init under `GIT_DIR` alone sets it to `true`

### Requirement: `testing/FR-9161` - a test names the path of every bare repository it creates

The test-hygiene rows SHALL report, in a test file, a `git init --bare` given
as an argument list, a `~w` word list or shell text that holds only flags and
no path, naming the file, the line and `git init --bare -b main PATH` as the
form to use. A bare init that names a path SHALL pass.

#### Scenario: a path-less bare init is reported {#testing/FR-9161/S1}
- **GIVEN** a test file with `["init", "-q", "--bare", "-b", "main"]`,
  `~w(init --bare -b main)`, `git init --bare -b main` in a shell heredoc and
  `System.cmd("git", ["init", "--bare", "-b", "main"], cd: dir)`
- **WHEN** the hygiene rows read it
- **THEN** they report each of those lines with `git init --bare -b main PATH`

#### Scenario: a bare init with a path passes {#testing/FR-9161/S2}
- **GIVEN** a test file with `["init", "-q", "--bare", "-b", "main", origin]`,
  `git init --bare -b main "$remote"`, `~w(init --bare -b main origin.git)` and
  a non-bare `["init", "-q", "-b", "main"]`
- **WHEN** the hygiene rows read it
- **THEN** they report nothing

### Requirement: `testing/FR-1418` - a full run splits a partitioned lane by a declared count, not by its start reading

When `Gatehouse.Tests.Lanes.side_by_side_lanes/2` builds the lanes of a
full run, the partition count of each `:partitioned` lane SHALL be the
first of: the lane table's `partitions/0`, the `GATEHOUSE_TEST_PARTITIONS`
variable, and the `tests: [partitions:]` setting of `.gatehouse.exs`; with
none of them set, the count SHALL be that of `:auto`. `:auto` SHALL be
the seat's CPUs (`Gatehouse.HeavyRun.Seat.cpus/0`) divided by the host's
heavy seats, rounded down and held between 2 and 8, where the host's
heavy seats are those of `GATEHOUSE_HOST_HEAVY_RUNS`, else the product's
heavy seats (`Gatehouse.HeavyRun.count/0`). The count SHALL NOT depend on
the idle cores read when the run starts. `Gatehouse.Tests.Settings` SHALL
refuse a `partitions:` value that is neither a positive integer nor
`:auto`, naming the key and the value.

#### Scenario: a busy start still splits the lane {#testing/FR-1418/S1}
- **GIVEN** a lane table with one `:partitioned` lane `test` and no count set anywhere, a seat of 16 CPUs, 2 host heavy seats, and a CPU reading that plans one lane at once
- **WHEN** the full run's lanes are built
- **THEN** the lane becomes `test-1of8` to `test-8of8`, each with `--partitions 8` in its arguments and its own `MIX_TEST_PARTITION` from 1 to 8

#### Scenario: the first declared count wins {#testing/FR-1418/S2}
- **GIVEN** `tests: [partitions: 3]` in `.gatehouse.exs` and `GATEHOUSE_TEST_PARTITIONS=5`
- **WHEN** the full run's lanes are built, once with a table without `partitions/0` and once with a table whose `partitions/0` returns 2
- **THEN** the lane has 5 partitions the first time and 2 the second

#### Scenario: auto is held between 2 and 8 {#testing/FR-1418/S3}
- **GIVEN** `tests: [partitions: :auto]`
- **WHEN** the count is taken for a seat of 4 CPUs with 4 host heavy seats, and for a seat of 64 CPUs with 1
- **THEN** the count is 2 the first time and 8 the second

#### Scenario: a count of one runs the lane unsplit {#testing/FR-1418/S4}
- **GIVEN** `tests: [partitions: 1]`
- **WHEN** the full run's lanes are built
- **THEN** the lane runs once as `test`, without `--partitions` and without `MIX_TEST_PARTITION`

#### Scenario: a bad value is refused {#testing/FR-1418/S5}
- **GIVEN** `tests: [partitions: 0]` in `.gatehouse.exs`
- **WHEN** the settings are read
- **THEN** the read fails with a message naming `partitions` and `0`

### Requirement: `testing/FR-1419` - a lane's environment carries the cases it starts with

Each lane that `Gatehouse.Tests.Lanes` starts SHALL carry
`GATEHOUSE_LANE_CASES` in its environment, equal to the `--max-cases`
value of the arguments it starts with, after any resize at its admission.
When the lane table pins a case total, each partition of a partitioned
lane SHALL be planned with that total divided by the lane's partition
count, rounded down and at least 1, and not with the total divided by the
lanes at once of the start reading.

#### Scenario: the variable matches the admitted cases {#testing/FR-1419/S1}
- **GIVEN** a lane table that pins no case total and a fixture lane whose one test writes `GATEHOUSE_LANE_CASES` to a file
- **WHEN** the pool admits the lane with 6 cases and the lane runs
- **THEN** the lane's arguments carry `--max-cases 6` and the file holds `6`

#### Scenario: a pinned total is spread over the partitions {#testing/FR-1419/S2}
- **GIVEN** a lane table whose `cases/0` returns 32, a `:partitioned` lane with 8 partitions, and a start reading that plans 2 lanes at once
- **WHEN** the full run's lanes are built
- **THEN** each partition's arguments carry `--max-cases 4` and its environment `GATEHOUSE_LANE_CASES=4`

### Requirement: `testing/FR-1420` - the lane pool holds lanes at the seat's load ceiling

While at least one of its lanes runs, the lane pool of
`Gatehouse.Tests.Lanes` SHALL admit no further lane when
`Gatehouse.HeavyRun.Seat.over/2` reports the seat's load at or above
`Gatehouse.HeavyRun.Seat.ceiling/1`, whatever its idle cores, memory or
pinned lanes at once say. When none of its lanes runs, it SHALL admit one
lane whatever the load. While it holds a lane for the ceiling, its
progress line SHALL carry the reason `Gatehouse.HeavyRun.Seat.over/2`
gives. The pool SHALL NOT change the ceiling, the load per CPU or any
seat count.

#### Scenario: a second lane waits for the load to fall {#testing/FR-1420/S1}
- **GIVEN** a pool of 4 free slots, one lane running, and the load override set to 25 under a ceiling of 24
- **WHEN** a second lane asks for a slot, and the override is then set to 10
- **THEN** the second lane is not admitted while the load is 25, the progress line names `load 25 over ceiling 24`, and the lane is admitted after the load reads 10, with the ceiling still 24

#### Scenario: the first lane starts over the ceiling {#testing/FR-1420/S2}
- **GIVEN** no lane running and the load override set to 40 under a ceiling of 24
- **WHEN** the first lane asks for a slot
- **THEN** the lane is admitted

### Requirement: `testing/FR-1421` - a full run reports each partition and the merged lane

In a full run, `Gatehouse.Tests.Lanes` SHALL print each lane's totals line
as the lane ends, whatever the gate that runs it. A partition's line SHALL
count the test files of that partition alone and SHALL add the async and
sync seconds of its ExUnit result line. When every partition of a
partitioned lane has ended or been stopped, it SHALL print one line for
the lane with: the partition count, the tests and failures summed over its
partitions, the partitions stopped before their end, the sum of their wall
seconds, and the slowest and fastest partition with their wall seconds. A
partition that ends red SHALL fail the step, and the step's report SHALL
name that partition and a command that reruns it alone, with its
`MIX_TEST_PARTITION` value and `--partitions` count.

#### Scenario: a green partitioned lane is reported {#testing/FR-1421/S1}
- **GIVEN** a fixture product whose lane `test` has 3 partitions over six test files, run by `mix gatehouse.lanes` with no gate
- **WHEN** the run ends
- **THEN** the log holds one line for each of `test-1of3` to `test-3of3` with its own file counts and async and sync seconds, and one line for `test` with 3 partitions, the summed tests, 0 failures, 0 stopped, the slowest and the fastest partition

#### Scenario: a red partition names its rerun {#testing/FR-1421/S2}
- **GIVEN** the same fixture with one failing test in a file of partition 2
- **WHEN** the run ends
- **THEN** the step exits non-zero, its report names `test-2of3` and `MIX_TEST_PARTITION=2 mix test --partitions 3`, and the line for `test` counts at least 1 failure and every stopped partition

### Requirement: `testing/FR-1239` - heavy runs queue first come, first served

`mix gatehouse.heavy enqueue [--after ID] -- CMD...` SHALL record the run,
print its id and return at once. The host SHALL admit queued runs to free
seats in the order they were enqueued, skipping only a run whose `--after`
run has not ended, and a run SHALL hold its seat until its command exits.
An `--after` naming an unknown id SHALL be refused at enqueue.

#### Scenario: order of admission {#testing/FR-1239/S1}
- **GIVEN** one seat, held, and runs A, B and C enqueued in that order
- **WHEN** the seat frees three times
- **THEN** A, B and C start in that order

#### Scenario: run after another {#testing/FR-1239/S2}
- **GIVEN** two seats, run P running, and run R enqueued with `--after P`, then run S
- **WHEN** the second seat is free
- **THEN** S starts, and R starts only after P ended

#### Scenario: an unknown predecessor {#testing/FR-1239/S3}
- **GIVEN** no run with id `zz`
- **WHEN** `enqueue --after zz -- mix prepush` runs
- **THEN** it exits non-zero naming `zz` and queues nothing

### Requirement: `testing/FR-1240` - a caller waits on a run by id

`mix gatehouse.heavy wait ID [--deadline MIN]` SHALL return when run ID ends,
with the run's exit code and the last 40 lines of its log, or exit 124 at
the deadline leaving the run queued or running. A run's `--timeout` SHALL
count from its admission, not from its enqueue. `mix gatehouse.heavy status`
SHALL list each holder with its command and run time, and each queued run in
admission order with its wait time and `--after` run.

#### Scenario: wait returns the exit code {#testing/FR-1240/S1}
- **GIVEN** run A that exits 3
- **WHEN** `wait A` runs before A starts
- **THEN** it returns when A ends, exits 3 and prints A's log tail

#### Scenario: the timeout starts at admission {#testing/FR-1240/S2}
- **GIVEN** run B with `--timeout 30` that waits 50 minutes in the queue and then runs 20
- **WHEN** it ends
- **THEN** it ended by its own exit, not by the timeout

#### Scenario: status shows the queue {#testing/FR-1240/S3}
- **GIVEN** one holder and two queued runs, the second with `--after` the first
- **WHEN** `status` runs
- **THEN** it lists the holder with its run time and both queued runs in order with their wait times and the `--after` id

### Requirement: `testing/FR-1241` - the queue outlives a reboot and a dead holder

Queued runs SHALL stay queued across a host reboot and be admitted in their
order after it. A run that was running at the reboot SHALL end with status
`lost`, and a waiter on it SHALL return exit 75. A seat whose holder process
died SHALL be free for the next run within five seconds.

#### Scenario: a reboot with a queue {#testing/FR-1241/S1}
- **GIVEN** run A running and runs B and C queued when the host reboots
- **WHEN** the host is up again
- **THEN** A is `lost`, B starts, then C, and `wait A` returns 75

#### Scenario: a killed holder {#testing/FR-1241/S2}
- **GIVEN** run A holding the only seat and run B queued
- **WHEN** A's process is killed with SIGKILL
- **THEN** B starts within five seconds and A's status is `lost`

### Requirement: `testing/FR-1320` - a prepush refuses a base that is ahead of or diverged from its mirror

After the fetch of `testing/FR-1234` and before its first step, a gate
whose verdict is recorded or imported (`prepush`, `green`, a landing) SHALL
compare the local base commit B with the upstream commit U by ancestry,
using local refs only, and SHALL finish the comparison within 10 s. When
B is a strict descendant of U (ahead), or neither is an ancestor of the
other (diverged), the gate SHALL refuse before any step, exit non-zero and
print: the base ref and the upstream ref, both short shas, the number of
commits in `U..B` and in `B..U`, and the command that fixes it
(`git branch --set-upstream-to=<remote>/<branch> <branch>` when the
upstream is not the remote the landing pushes to, a fetch and fast-forward
when B is behind). When the checked-out branch is the base branch, the
ahead case SHALL NOT be refused, since the commits ahead are the landing.
The behind case stays under `testing/FR-1234` and `testing/FR-1316`.
`GATEHOUSE_MIRROR_AHEAD_OK=1` SHALL let an ahead base run, with a warning
line naming both counts. A base branch with no upstream SHALL be used as
`testing/FR-1234` says.

#### Scenario: a base ahead of its mirror is refused {#testing/FR-1320/S1}
- **GIVEN** a fixture checkout on branch `land`, whose local `main` is 235 commits ahead of `origin/main` after the fetch
- **WHEN** `mix prepush` starts
- **THEN** it refuses within 10 s before any step, exits non-zero, and the output names `main` and `origin/main`, both short shas, `235` and `0`, and `git branch --set-upstream-to=`

#### Scenario: a diverged base is refused {#testing/FR-1320/S2}
- **GIVEN** a fixture checkout whose local `main` has 3 commits that `origin/main` lacks and `origin/main` has 2 that `main` lacks
- **WHEN** `mix prepush` starts
- **THEN** it refuses before any step and the output names `3` and `2` and both refs

#### Scenario: the base checked out is the landing {#testing/FR-1320/S3}
- **GIVEN** a fixture checkout on `main`, 4 commits ahead of `origin/main`
- **WHEN** `mix prepush` starts
- **THEN** the steps run and the base line names `origin/main`

#### Scenario: the owner holds main ahead on purpose {#testing/FR-1320/S4}
- **GIVEN** the checkout of S1 and `GATEHOUSE_MIRROR_AHEAD_OK=1`
- **WHEN** `mix prepush` starts
- **THEN** the steps run and a warning line names `235` and `main`

#### Scenario: equal refs cost nothing {#testing/FR-1320/S5}
- **GIVEN** a fixture checkout whose local `main` equals `origin/main` after a fetch
- **WHEN** `mix prepush` starts
- **THEN** the steps run, the gate ran no git command beyond those of `testing/FR-1234`, and no refusal line prints

#### Scenario: the behind case is unchanged {#testing/FR-1320/S6}
- **GIVEN** the checkout of `testing/FR-1234/S1`, whose local `main` is behind `origin/main`
- **WHEN** `mix prepush` starts
- **THEN** the refusal is that of `testing/FR-1234/S1`, with no ahead count of the new rule

### Requirement: `testing/FR-1331` - small items of one directory run in one BEAM

After the queue of `testing/FR-1243` is built, items of one directory with the same kind (pooled, fixed partition or machine-global) and the same build environment whose predicted time is below the directory's floor (`testing/FR-1332`) SHALL be merged, across ranks, into items of at most the floor's predicted time. A merged item SHALL hold the files of its parts, in the order of their ranks (`testing/FR-1073`), and SHALL start at the lowest rank among its files. An item of the predicted floor or more, and an item of a different kind or environment, SHALL be left as it is. A failure in a merged item SHALL name the file and the rank of that file, not the rank of the item, in the step result and the failure report.

#### Scenario: three ranks of one directory become one item {#testing/FR-1331/S1}
- **GIVEN** directory D with files ranked r1, r2 and r3 whose predicted times sum to 12 s, and a floor of 30 s
- **WHEN** the queue is built
- **THEN** D yields one item holding the three files in rank order, started at rank 1

#### Scenario: a failure names its own rank {#testing/FR-1331/S2}
- **GIVEN** the merged item of S1 in which the r3 file fails
- **WHEN** the step ends
- **THEN** the result names the r3 file and rank 3, and the other two files are recorded as passed

#### Scenario: what must not merge stays apart {#testing/FR-1331/S3}
- **GIVEN** directory D with a machine-global file of 2 s, a pooled file of 2 s, a pooled file of 40 s and a floor of 30 s, and directory E with a pooled file of 2 s
- **WHEN** the queue is built
- **THEN** the four items stay four, none holds files of both D and E, and no item merges a machine-global file with a pooled one

#### Scenario: a merge never lifts an item over the floor {#testing/FR-1331/S4}
- **GIVEN** directory D with five items of 12 s at ranks 1 to 5 and a floor of 30 s
- **WHEN** the queue is built
- **THEN** D yields three items, none predicted above 30 s unless one part alone was, and every file is in exactly one item

#### Scenario: an earlier red still comes first {#testing/FR-1331/S5}
- **GIVEN** a merged item holding a rank 0 file and a rank 4 file, and a separate item of rank 2
- **WHEN** the queue is ordered
- **THEN** the merged item starts before the rank 2 item

### Requirement: `testing/FR-1332` - the merge floor is a measured start overhead

The step SHALL record each item's start overhead, the lane's wall time less the ExUnit time it printed, under its directory, and its report SHALL print that overhead for every item and the number of items under 10 s of ExUnit time. The floor of `testing/FR-1331` for a directory SHALL be ten times the median of its last five recorded overheads, at least 10 s and at most 60 s, or, with no record, the `item_floor` seconds of `testing/FR-1304`. A `merge_floor:` setting of seconds SHALL replace it.

#### Scenario: the floor follows the measured start {#testing/FR-1332/S1}
- **GIVEN** a directory whose last five overheads are 1, 2, 2, 3 and 9 s, one at 20 s, and one with none recorded and an `item_floor` of 20 s
- **WHEN** the queue is built
- **THEN** the first floor is 20 s, ten times the median of 2 s, and the second is 20 s

#### Scenario: the floor is held between bounds {#testing/FR-1332/S2}
- **GIVEN** directories with a median overhead of 0.4 s and of 25 s
- **WHEN** the floors are read
- **THEN** they are 10 s and 60 s

#### Scenario: the report prints the overhead {#testing/FR-1332/S3}
- **GIVEN** a step of three items that ran 3 s, 40 s and 5 s of ExUnit time in lane walls of 5 s, 42 s and 7 s
- **WHEN** the step ends
- **THEN** its report prints an overhead of 2 s for each item and `2 items under 10 s`, and the store holds three overhead rows

#### Scenario: a setting replaces the measure {#testing/FR-1332/S4}
- **GIVEN** `merge_floor: 45` in the project's settings and a recorded median overhead of 2 s
- **WHEN** the floors are read
- **THEN** every directory's floor is 45 s

### Requirement: `testing/FR-1318` - a prepush runs its cheap stage before it waits for a seat

A prepush that would wait for a product seat or a host seat SHALL, before it waits, run the steps of its cheap stage (`testing/FR-1309`) whose prerequisites all lie in the stage, holding no seat. A prepush whose seats are free SHALL take them and run its cheap stage inside the seat as `testing/FR-1308` says. When one of them fails, the gate SHALL let the other early cheap steps that started finish and print their findings, SHALL start no further step and take no seat, SHALL list the steps it did not run as `not run: cheap red in <step>`, and SHALL exit 1. `mix prepush --all` and `GATEHOUSE_CHEAP_STOP=0` SHALL run no early stage.

#### Scenario: a cheap red takes no seat {#testing/FR-1318/S1}
- **GIVEN** both host seats held by other runs, a prepush whose cheap stage holds `loop.rehearsal` and `text`, and `text` failing
- **WHEN** the prepush starts
- **THEN** it exits 1 within 60 s, its log holds no `wait` event for a seat, and its summary names `text` as the cheap red

#### Scenario: the findings of the whole early stage print {#testing/FR-1318/S2}
- **GIVEN** the run of S1 with `loop.rehearsal` also failing
- **WHEN** it ends
- **THEN** the findings of both steps print

#### Scenario: a cheap step that needs the build stays for the seat {#testing/FR-1318/S3}
- **GIVEN** a cheap step that needs `compile`
- **WHEN** the early stage runs
- **THEN** that step does not start before the seat is held

#### Scenario: the explicit whole run {#testing/FR-1318/S4}
- **GIVEN** the run of S1 started as `mix prepush --all`, and again with `GATEHOUSE_CHEAP_STOP=0`
- **WHEN** each starts
- **THEN** each waits for its seat first, as without this rule

### Requirement: `testing/FR-1319` - a green early stage waits for the seat and is not run twice

When the early cheap stage of `testing/FR-1318` passes, the prepush SHALL wait for its seats as it does without this rule, and once it holds them SHALL start none of the steps the early stage passed on that tree.

#### Scenario: the seat run skips the passed steps {#testing/FR-1319/S1}
- **GIVEN** an early stage in which `loop.rehearsal` and `text` pass, and a seat that frees after 20 s
- **WHEN** the run holds the seat
- **THEN** it starts neither `loop.rehearsal` nor `text`, and its summary lists them as passed on this tree

#### Scenario: a changed tree reruns them {#testing/FR-1319/S2}
- **GIVEN** the run of S1 where a tracked file the two steps read changes while it waits
- **WHEN** it holds the seat
- **THEN** it reruns the steps whose key changed

### Requirement: `testing/FR-1321` - a step that fails fast and needs only compile ends the prepush

A `prepush` step that fails within `GATEHOUSE_CHEAP_STEP_SECONDS` (60 when
unset) of its own start, and whose `needs` hold nothing beyond `compile`,
SHALL count as a cheap red for `testing/FR-1308` in that run, whether or
not `testing/FR-1309` names the step in its stage. The gate SHALL then
behave as `testing/FR-1308` says: let the cheap steps that started finish,
stop each running step outside the stage, start none, and list each as
`not run: cheap red in <step>`. `mix prepush --all` and
`GATEHOUSE_CHEAP_STOP=0` SHALL turn this off as they do for
`testing/FR-1308`. A step that fails after the threshold, or that needs a
step beyond `compile`, SHALL stop nothing under this rule.

#### Scenario: a red rehearsal ends the run {#testing/FR-1321/S1}
- **GIVEN** a prepush whose stage line is empty (fewer than 5 recorded passes for each step) and whose `affected` step waits for `compile`
- **WHEN** `loop.rehearsal`, needing only `compile`, fails 16 s into the run
- **THEN** `affected` never starts, the summary lists it as `not run: cheap red in loop.rehearsal`, and the gate exits 1 within 60 s of that failure

#### Scenario: a slow red is not cheap {#testing/FR-1321/S2}
- **GIVEN** a step needing only `compile` that runs 90 s and then fails
- **WHEN** the gate goes on
- **THEN** `affected` runs and the gate reports every failure as under `testing/FR-1238`

#### Scenario: a red that needs more is not cheap {#testing/FR-1321/S3}
- **GIVEN** a step that needs `compile` and `deps.sync` and fails at 20 s
- **WHEN** the gate goes on
- **THEN** it stops nothing under this rule

#### Scenario: the whole run on request {#testing/FR-1321/S4}
- **GIVEN** the run of S1 started as `mix prepush --all`
- **WHEN** `loop.rehearsal` fails at 16 s
- **THEN** `affected` starts and every step reports

### Requirement: `testing/FR-1322` - the summary prints the error a failed step returned

For each failed step the summary row SHALL print the error text the step
returned, as well as its fix hint, and the gate SHALL print a closing block
after the summary that repeats each failed step's name and error text. Error
text over 20 lines SHALL print its first 20 lines and the count of lines
left out, and name the file of `testing/FR-1323`. A step that returned no
text SHALL print its fix hint alone, as today.

#### Scenario: the changes that need a rehearsal are named {#testing/FR-1322/S1}
- **GIVEN** a `loop.rehearsal` step returning `{:error, "no rehearsal for: a, b, c"}` with the fix hint `mix lagrange.loop rehearse CHANGE`
- **WHEN** the gate ends
- **THEN** the summary row holds `no rehearsal for: a, b, c` and the hint, and the closing block repeats both

#### Scenario: long text is bounded {#testing/FR-1322/S2}
- **GIVEN** a failed step whose error text has 150 lines
- **WHEN** the gate ends
- **THEN** the summary holds its first 20 lines, `130 more lines in` and the path of `testing/FR-1323`

#### Scenario: no text, the hint alone {#testing/FR-1322/S3}
- **GIVEN** a failed step that returned no text and has a fix hint
- **WHEN** the gate ends
- **THEN** the summary row holds the hint and no empty error line

### Requirement: `testing/FR-1323` - each failed step's full output is kept in a file

A `prepush` run SHALL write the full output and returned error text of each
failed step to `_build/gatehouse/prepush-steps/<run id>/<step>.log`, and the
summary row of the step SHALL name that path. A step that passed SHALL
write no file. The files of a run SHALL be removed when more than 20 runs
hold them, oldest first, and SHALL NOT enter the commit or the tree hash.

#### Scenario: the log of a failed step {#testing/FR-1323/S1}
- **GIVEN** a prepush in which `text` fails with 300 lines of output
- **WHEN** the gate ends
- **THEN** `_build/gatehouse/prepush-steps/<run id>/text.log` holds all 300 lines and the `text` summary row names its path

#### Scenario: a passed step leaves nothing {#testing/FR-1323/S2}
- **GIVEN** a green prepush
- **WHEN** it ends
- **THEN** no step log file exists for its run

#### Scenario: old runs are pruned {#testing/FR-1323/S3}
- **GIVEN** 20 earlier runs holding step logs
- **WHEN** a 21st run with a failed step ends
- **THEN** the directory of the oldest run is gone and 20 directories remain

### Requirement: `testing/FR-1308` - a red in the cheap stage ends a prepush before its expensive steps

When a step of the prepush cheap stage (`testing/FR-1309`) fails in a run that stops at its first red (`testing/FR-1832`), the gate SHALL let every other cheap step that has started finish and print its findings, SHALL stop each running step outside the cheap stage within 5 s, and SHALL start no further step. The summary SHALL name the failed cheap step and list each stopped or never-started step as `not run: cheap red in <step>`, and the gate SHALL exit 1 and record no pass for a stopped step. A step outside the cheap stage SHALL start when it is ready, as it does without this rule, and a red outside the cheap stage SHALL stop nothing. `mix prepush --all` and `GATEHOUSE_CHEAP_STOP=0` SHALL run every step as if this rule did not exist.

#### Scenario: a cheap red keeps affected from starting {#testing/FR-1308/S1}
- **GIVEN** a prepush under `GATEHOUSE_KEEP_GOING=0` whose cheap stage holds `loop.rehearsal`, `text` and `openspec.check`, and whose `affected` step waits for `compile`
- **WHEN** `loop.rehearsal` fails 12 s into the run and `text` and `openspec.check` pass at 30 s and 57 s
- **THEN** `affected` never starts, the findings of all three cheap steps print, the summary lists `affected` as `not run: cheap red in loop.rehearsal`, and the gate exits 1

#### Scenario: a running expensive step is stopped {#testing/FR-1308/S2}
- **GIVEN** the prepush of S1 with `boundary.packages`, outside the cheap stage, running for 40 s
- **WHEN** the cheap step `text` fails at 45 s
- **THEN** `boundary.packages` ends by 50 s, records no pass, and the summary lists it as `not run: cheap red in text`

#### Scenario: keep-going does not keep it going {#testing/FR-1308/S3}
- **GIVEN** `GATEHOUSE_KEEP_GOING=1` in the environment of the run of S1
- **WHEN** it runs as `mix prepush --stop-at-first-red`
- **THEN** the outcome is that of S1

#### Scenario: the explicit whole run {#testing/FR-1308/S4}
- **GIVEN** the run of S1 started as `mix prepush --all`, and again with `GATEHOUSE_CHEAP_STOP=0`
- **WHEN** each runs
- **THEN** `affected` starts after `compile` in both, and each step's status and the exit code equal those of the gate without this rule

#### Scenario: a green run waits for nothing {#testing/FR-1308/S5}
- **GIVEN** a prepush whose cheap steps all pass
- **WHEN** it runs, and the same tree runs with `GATEHOUSE_CHEAP_STOP=0`
- **THEN** every step outside the cheap stage starts within 1 s of its start in the second run

#### Scenario: an expensive red stops nothing {#testing/FR-1308/S6}
- **GIVEN** a prepush whose `boundary.packages`, outside the cheap stage, fails at 1,200 s while `affected` runs
- **WHEN** the gate goes on
- **THEN** `affected` runs to its end and the gate reports every failure as under `testing/FR-1238`

### Requirement: `testing/FR-1309` - the cheap stage is the prepush steps measured as cheap

The cheap stage of a prepush SHALL be the steps with at least 5 passing `gate_step` events of the `prepush` gate among its last 50, whose median passing seconds is under `GATEHOUSE_CHEAP_STEP_SECONDS` (60 when unset). A step with fewer than 5 recorded passes SHALL be outside the cheap stage. The gate SHALL print the names of the cheap stage's steps in one line before its first step starts.

#### Scenario: a short step is cheap {#testing/FR-1309/S1}
- **GIVEN** 20 passing `gate_step` events of `loop.rehearsal` with a median of 12 s, and 20 of `boundary.packages` with a median of 1,274 s
- **WHEN** a prepush starts
- **THEN** its stage line names `loop.rehearsal` and not `boundary.packages`

#### Scenario: an unmeasured step is not cheap {#testing/FR-1309/S2}
- **GIVEN** a new step with 4 passing events of 3 s each
- **WHEN** a prepush starts and that step fails
- **THEN** the stage line leaves it out, and its red stops no other step

#### Scenario: the threshold is a setting {#testing/FR-1309/S3}
- **GIVEN** `openspec.check` with a median of 57 s and `GATEHOUSE_CHEAP_STEP_SECONDS=30`
- **WHEN** a prepush starts
- **THEN** the stage line leaves out `openspec.check`

### Requirement: `testing/FR-1231` - heavy runs take turns across a host's products when the host declares a bound

When `GATEHOUSE_HOST_HEAVY_RUNS` is set to a positive integer, a heavy run
(`testing/FR-935`) SHALL take one of that many host-wide seats after its
own turn and before its first step, whatever its product's lock port,
and the operating system SHALL free the seat when the process ends.
A waiting run SHALL print the label of each run that holds a host seat.
When the variable is unset, no host seat SHALL be taken.

#### Scenario: two products, one seat {#testing/FR-1231/S1}
- **GIVEN** `GATEHOUSE_HOST_HEAVY_RUNS=1` and two heavy runs with different `GATEHOUSE_HEAVY_PORT` values
- **WHEN** both start at the same moment
- **THEN** the second starts its first step only after the first has ended, and it printed the first run's label while it waited

#### Scenario: no bound declared {#testing/FR-1231/S2}
- **GIVEN** no `GATEHOUSE_HOST_HEAVY_RUNS` and the two runs of S1
- **WHEN** both start at the same moment
- **THEN** both run at once

#### Scenario: a holder that dies {#testing/FR-1231/S3}
- **GIVEN** the bound of S1 and a run killed while it holds the host seat
- **WHEN** another product's heavy run starts
- **THEN** it takes the seat at once

### Requirement: `testing/FR-1838` - a product's retired test helpers only fall

`Gatehouse.Tests.SuiteChecks` SHALL run a check `:retired` over the test
files outside `test/support`, for each entry of `tests: [retired_helpers:]`
whose row in `retired_helpers.ceiling` is not commented out. It SHALL be a
finding when a helper's calls exceed its row; when a test file the diff
adds or changes holds more calls of the helper than the same file on the
base, naming the helper, the file, the line and the replacement, whatever
the tree's count; and when a row rose above the base's row without a
`# change:` suffix. A row above the count SHALL be reported with the value
to write, without failing.

#### Scenario: a new file calls a retired helper {#testing/FR-1838/S1}
- **GIVEN** an active row `with_app_env:navigation_areas` with matcher `{:call, :with_app_env, first: :navigation_areas}`
- **WHEN** a new test file calls `with_app_env(context, :navigation_areas, [])`
- **THEN** the check finds that file and line, the key and the replacement

#### Scenario: moving a call between files is still caught {#testing/FR-1838/S2}
- **GIVEN** an active row `tenant_isolation_test` held at the tree's count
- **WHEN** the diff removes one call from file A and adds one to file B
- **THEN** the check finds file B and no finding names file A

#### Scenario: a row that waits is not checked {#testing/FR-1838/S3}
- **GIVEN** the row `# waits: 207 task 4.2 ConnCase.sign_in 244`
- **WHEN** a new test file calls `sign_in(conn, user)`
- **THEN** the check finds nothing

#### Scenario: a raised row needs a change {#testing/FR-1838/S4}
- **GIVEN** the base's row `tenant_isolation_test 24`
- **WHEN** the row reads `tenant_isolation_test 25` with no `# change:` suffix
- **THEN** the check finds the row raised from 24 to 25

### Requirement: testing/FR-1835 A remote gate run carries the caller's switches

A gate run sent to the gate host SHALL carry `--keep-going` when the caller's
environment sets `GATEHOUSE_KEEP_GOING=1`, and a step run's `--files` list, so
that the run on the host behaves as the same run would locally.

#### Scenario: keep-going reaches the host {#testing/FR-1835/S1}

- **GIVEN** `GATEHOUSE_KEEP_GOING=1` in the caller's environment
- **WHEN** `mix gatehouse.remote prepush` sends the run
- **THEN** the `lagrange-lane-gate` call holds `--keep-going`

#### Scenario: a step's files reach the host {#testing/FR-1835/S2}

- **GIVEN** `mix gatehouse.remote step:format --files lib/a.ex`
- **WHEN** the run is sent
- **THEN** the `lagrange-lane-gate` call is `step:format --files lib/a.ex`
  and the host runs the step on that file, not `--all`

### Requirement: `testing/FR-1249` - a baseline step fails a lane only on findings the diff introduces

A gate step that reads a baseline or a ceiling SHALL compare its findings
on the tree with its findings at the base, and SHALL fail only on a finding
absent at the base. A finding that also holds at the base, a stale row of
`testing/FR-303` or a violation the base already had unlisted, SHALL be a
base note naming the row and the command that rewrites it, and SHALL NOT
fail the step. With no base to compare, every finding SHALL fail as before.

#### Scenario: a stale row from the base is a note {#testing/FR-1249/S1}
- **GIVEN** a base whose `surface.baseline` lists `Pkg.gone/0`, which no module defines, and a branch that does not touch that package
- **WHEN** `package_surface` runs on the branch
- **THEN** the step passes and prints a base note naming the row and the step's `--write`

#### Scenario: a row the diff makes stale fails {#testing/FR-1249/S2}
- **GIVEN** a base where `Pkg.used/0` is listed `unused` and holds, and a branch that adds a call to it from another package
- **WHEN** `package_surface` runs on the branch
- **THEN** the step fails naming the row and the calling module, as `testing/FR-303/S2` reads

#### Scenario: a violation the diff adds fails, one the base had is a note {#testing/FR-1249/S3}
- **GIVEN** a base with one unlisted unused export `Pkg.old/0`, and a branch that adds a second unlisted one `Pkg.new/0`
- **WHEN** `package_surface` runs on the branch
- **THEN** the step fails naming `Pkg.new/0` only, and prints a base note for `Pkg.old/0`

### Requirement: `testing/FR-1448` - a run gives up its seat while a step of it runs on another seat

While a part of a gate run runs on another seat (an overload rerun on a check host), the run SHALL hold none of this machine's heavy seats. After that part the run SHALL take its seats again in arrival order, so a run admitted meanwhile keeps its seat and goes first. Outside a seat the run holds, the part SHALL run unchanged.

#### Scenario: the seat is free during the remote part {#testing/FR-1448/S1}
- **GIVEN** a gate run holding this machine's heavy seat
- **WHEN** one of its steps runs on another seat
- **THEN** the seat is free while the step runs, and the run holds it again after

#### Scenario: a run admitted meanwhile goes first {#testing/FR-1448/S2}
- **GIVEN** the run of S1 away on another seat
- **WHEN** another run takes the free seat and the step ends
- **THEN** the other run keeps the seat, and the first run takes it back once it is freed

### Requirement: `testing/FR-1449` - gate runs and queued runs take a freed seat in the order they began to wait

A gate run waiting for its heavy seat and a run of the heavy-run queue SHALL take a freed seat in the order they began to wait, whichever retries first. A run kept back by that order SHALL name, in its waiting line, the run that began to wait before it.

#### Scenario: the queue head that waited first goes first {#testing/FR-1449/S1}
- **GIVEN** a queued run A waiting for a busy seat, then a gate run P waiting for it
- **WHEN** the seat is freed
- **THEN** A takes it before P

#### Scenario: a gate run that waited first goes first {#testing/FR-1449/S2}
- **GIVEN** a gate run P waiting for a busy seat, then a queued run A, the queue retrying more often than P
- **WHEN** the seat is freed
- **THEN** P takes it before A

### Requirement: `testing/FR-1450` - a check host always gets the commit, and its refusal is no failed rerun

The bundle a gate sends to a check host SHALL carry the commit whether or not the host's mirror already holds it: when the commit is an ancestor of the mirror's base, the bundle SHALL hold the commit's ref over its parents. A seat that refuses an overload rerun before running the step SHALL NOT count as the rerun: the gate SHALL print the refusal and rerun the step on another seat under its ceiling, this machine included, and with none left the first red SHALL stand with each refusal named.

#### Scenario: a commit the mirror holds is sent {#testing/FR-1450/S1}
- **GIVEN** a lane whose `HEAD` the check host's mirror already holds, and one a commit ahead of it
- **WHEN** the gate makes the bundle for `HEAD`
- **THEN** in both cases a clone of the mirror fetches `HEAD` from the bundle

#### Scenario: a refused rerun runs on another seat {#testing/FR-1450/S2}
- **GIVEN** a step that failed over its ceiling, and a check host that refuses the rerun with "all seats are busy"
- **WHEN** this machine's load falls under its ceiling
- **THEN** the gate prints the refusal and reruns the step on this machine; with no seat under its ceiling the first red stands and the refusal is named

### Requirement: `testing/FR-942` — changelog entries from two branches merge without a hand edit

A package changelog SHALL merge two branches that each add entries under its unreleased heading without a conflict, keeping both branches' entries. The changelog's readers, the surface check's `### Breaking` lookup and the upgrade's change summary, SHALL read the merged file as they read an unmerged one.

#### Scenario: two new entries {#testing/FR-942/S1}
- **GIVEN** two branches from one commit, each adding a bullet under `## Unreleased` of the same package changelog
- **WHEN** the second is merged after the first
- **THEN** git reports no conflict and the changelog holds both bullets

#### Scenario: a breaking entry survives a merge {#testing/FR-942/S2}
- **GIVEN** one branch naming a removed function under `### Breaking` and another adding an ordinary entry
- **WHEN** they are merged
- **THEN** the surface check finds the removed function named under `### Breaking`

### Requirement: `testing/FR-943` — a promotion ledger row that points outside its repository names a scenario id

A promotion ledger row whose live test lives in another repository SHALL name the scenario id the live test keys, not a file path. The platform's OpenSpec check SHALL fail when a scenario its specs hold is keyed by no test, so a test can move without breaking a row that names its id.

#### Scenario: a moved platform test {#testing/FR-943/S1}
- **GIVEN** a product ledger row naming a platform scenario id
- **WHEN** the platform moves the test file that keys it and keeps the key
- **THEN** the product's ledger check passes

#### Scenario: a path into the platform {#testing/FR-943/S2}
- **WHEN** the ledger check reads a row whose live column is a path into the platform's packages
- **THEN** it fails naming the row and the scenario id that path's test keys

#### Scenario: a deleted grader {#testing/FR-943/S3}
- **WHEN** a platform change deletes the last test keying a scenario a living spec holds
- **THEN** the platform's OpenSpec check fails naming the scenario

### Requirement: `testing/FR-944` — a namespace Lagrange code cites has its requirements in a Lagrange spec

The cited-ids ceiling SHALL hold no row for a namespace whose requirements a Lagrange capability holds, and a new citation of such a namespace that no spec or open change holds SHALL fail at a ceiling of zero.

#### Scenario: after adoption {#testing/FR-944/S1}
- **GIVEN** the cited namespace's requirements adopted into the `hosting` spec
- **WHEN** `mix openspec.check` runs
- **THEN** that namespace has no row in `ops/baselines/cited_ids.tsv` and the check passes

#### Scenario: a citation with no holder {#testing/FR-944/S2}
- **GIVEN** the row removed
- **WHEN** package code cites an id of that namespace that no spec or open change holds
- **THEN** the check fails naming the file, line and id

### Requirement: `testing/FR-9183` - a push to GitHub runs no check

The shipped `pre-push` hook SHALL run no check on a push whose remote URL is on `github.com`, a push to `main` included (owner grant 31, 2026-12-15), and SHALL print one line saying so. Any other remote SHALL be checked as before.

#### Scenario: main pushed to GitHub {#testing/FR-9183/S1}
- **GIVEN** a head with no recorded `precommit` pass
- **WHEN** it is pushed to `main` at `git@github.com:org/repo.git`, then at a local mirror path
- **THEN** the first push exits 0 with no `mix` call, and the second runs `mix gatehouse.passed precommit`

### Requirement: `testing/FR-1487` - a green gate routed to a seat records its tree's verdict

When the heavy queue's routed run (`Gatehouse.HeavyRun.Remote.run/2`) or an attached `mix gatehouse.remote` run of a whole gate, `precommit` or `prepush`, exits 0 on a seat that reports the tree this end sent, it SHALL record a `Gatehouse.Verdicts` row on that tree with status `ok` and the seat's name, and a green prepush of a clean HEAD SHALL also record the HEAD's pass. A run that exits non-zero, a run whose host reports another tree, and a `step:NAME` run SHALL record no verdict.

#### Scenario: a green routed gate records its tree's verdict {#testing/FR-1487/S1}
- **GIVEN** a clean HEAD and a seat that reports the HEAD's tree and exits 0
- **WHEN** the heavy queue runs `prepush` on it, or `precommit` is started attached
- **THEN** the tree has an `ok` verdict for that gate naming the seat, and the prepush also records the HEAD's pass

#### Scenario: a red, moved or step run records none {#testing/FR-1487/S2}
- **GIVEN** a seat that exits 1, a seat that reports another tree, and a `step:sobelow` run that exits 0
- **WHEN** each runs from the heavy queue
- **THEN** the tree has no verdict and the HEAD no prepush pass

### Requirement: `testing/FR-12192` - the rehearsal runs a seeded scratch product through a scripted agent CLI

The stand SHALL generate a scratch product from a seed: a number of
approved changes (default 8) of a number of tasks (default 3), each task
a module and its test, and per change a script of actions keyed by task
and turn. The same seed SHALL give the same bytes. The stand SHALL
provide `rh-claude`, an agent CLI that the real `Lagrange.Loop.Agent.Cli`
runs as its executable. It SHALL key each turn by the change, the task
list and the role the prompt names, never by a global counter, so
parallel slots share one install. Per task and turn it SHALL play the
scripted action, `edit` by default: `edit` writes the task's files,
`fail` writes them broken, `commit` writes and commits them, `hang S`
writes nothing for S seconds, `ask TEXT` ends the turn blocked on TEXT,
`exit N TEXT` prints TEXT and exits N. It SHALL answer a reviewer `pass`.
Before anything else, each turn SHALL write its working directory and its
whole environment to a probe file named by run, key and turn, outside
the worktree. The stand's world SHALL run its coder and reviewer through
`Agent.Cli` with such an executable when asked.

#### Scenario: one seed, one product {#testing/FR-12192/S1}
- **GIVEN** seeds 7 and 8
- **WHEN** the product is generated twice from seed 7 and once from seed 8
- **THEN** both products of seed 7 are equal, seed 8's differs, and seed 7's has 8 changes of 3 tasks with two `fail` and one `commit` action

#### Scenario: parallel slots play each task's script and probe each turn {#testing/FR-12192/S2}
- **GIVEN** one `rh-claude` install, two slots of a two-change product, one change scripted `fail`, `edit`, `ask`, `exit 1`, `hang 30`, the other `commit`
- **WHEN** `Agent.Cli` runs the first turn of each change at once, then the first change's later turns and a reviewer turn
- **THEN** the first change's module is broken, then whole; the second's is committed; the turns end blocked, exited 1 and silent; the reviewer passes; and each of the 7 turns left a probe with its working directory and the request's environment

#### Scenario: a world lands 8 changes to one tree per seed {#testing/FR-12192/S3}
- **GIVEN** the 8-change product of seed 11 in two worlds whose coder is `rh-claude` through `Agent.Cli`
- **WHEN** each world steps until every task's files are on its mirror's main
- **THEN** every loop converged, both mains hold the same tree, every change left a coder probe, and no probe holds `MIX_BUILD_ROOT`

### Requirement: `testing/FR-12196` - a full test server no run uses is replaced by the next run

A run that finds the shared test server refusing connections for lack of
space SHALL, when no client backend runs on it, remove that server and start
a new one. It SHALL NOT remove a server a client backend runs on. Before a
run clones a template it SHALL drop the least recently used templates, never
the one it clones, until the free space holds twice the largest template
(or no other template is left to drop). A test server's idle watch SHALL
count its client backends without connecting to it.

#### Scenario: a full server no run is connected to is replaced {#testing/FR-12196/S1}
- **GIVEN** a test server with a full tmpfs that answers `No space left on device` to a new connection, and no connected run
- **WHEN** a run asks for its database
- **THEN** it gets one on a new server, with no person acting

#### Scenario: a full server a run is connected to stays {#testing/FR-12196/S2}
- **GIVEN** the same full server with one run connected
- **WHEN** a second run asks for the server
- **THEN** the server and the first run's database stay, and the second run gets a new server once the first has ended

#### Scenario: templates give way to clones {#testing/FR-12196/S3}
- **GIVEN** a test server whose templates leave room for one clone
- **WHEN** four runs clone one built template
- **THEN** each gets its database, and that template is still there

#### Scenario: the idle watch asks the server nothing {#testing/FR-12196/S4}
- **WHEN** the entrypoint of a pooled test server is built
- **THEN** its idle watch counts the client backends from the process titles and runs no query

### Requirement: `testing/FR-1507` - a new worktree starts from a clone of the main checkout's builds

In a linked worktree, before its first `mix` step, the plugin's
`SessionStart` hook SHALL clone each of `deps`, `_build` and the
`node_modules` beside each tracked `package.json` that the worktree does not
hold and the main checkout does, copy-on-write where the disk allows (`cp -c`,
then `cp --reflink=auto`, then a plain copy), and SHALL leave the main
checkout unchanged. A cloned `_build` SHALL hold neither the main checkout's
prepare stamp nor its `compile.erlang` manifests. The hook's context SHALL
name each directory cloned. A directory the worktree already holds SHALL be
left as it is.

#### Scenario: a bare worktree is seeded from the main checkout {#testing/FR-1507/S1}
- **GIVEN** a main checkout holding `deps`, `_build` with a prepare stamp and a `compile.erlang` manifest, and `assets/node_modules` beside a tracked `assets/package.json`, and a linked worktree holding none of them, and a `mix` stub
- **WHEN** a session opens in the worktree
- **THEN** the worktree holds the three directories with the main checkout's files, its `_build` holds no prepare stamp and no `compile.erlang` until the steps run, the main checkout is unchanged, and the context names each clone

#### Scenario: a worktree's own directory is kept {#testing/FR-1507/S2}
- **GIVEN** a linked worktree that already holds a `deps` of its own
- **WHEN** a session opens in it
- **THEN** its `deps` holds only its own files

### Requirement: `testing/FR-1310` - a gate run records the peak memory of its process tree

When a gate run that held a gate slot ends with exit 0 or 1, it SHALL append one row to the machine's slot state naming the gate, its wall seconds and the peak resident memory of the run's process tree, the gate process and every process it started, read at least every 2 s. A run that ends by a signal or with another exit code SHALL append no row.

#### Scenario: a run records its tree, not its largest process {#testing/FR-1310/S1}
- **GIVEN** a gate run whose own process stays near 400 MB and which starts two children of 600 MB each that run together for 10 s
- **WHEN** it ends with exit 0
- **THEN** one row names the gate and a peak of at least 1,500 MB

#### Scenario: a killed run leaves no row {#testing/FR-1310/S2}
- **GIVEN** a gate run killed by SIGKILL
- **WHEN** the next run reads the slot state
- **THEN** it finds no row from the killed run

### Requirement: `testing/FR-1311` - a gate slot reserves the memory its gate was measured to use

The memory one gate slot reserves SHALL be 1.5 times the median peak of the last 5 rows of that gate on this machine, rounded up to the next 0.5 GiB, and 6 GiB while fewer than 3 rows exist; `GATEHOUSE_GATE_SLOT_GIB` set to a positive number SHALL replace it. The pool size SHALL be the larger of 1 and the smaller of the cores over 4 and the free memory over that reservation, and `GATEHOUSE_GATE_SLOTS` SHALL still set the count outright. A waiting run SHALL print the reservation and whether it is measured, set or the default.

#### Scenario: a measured gate fits three slots {#testing/FR-1311/S1}
- **GIVEN** a machine with 14 cores and 9 GiB free, and 5 `precommit` rows with peaks of 1.5, 1.7, 1.8, 1.9 and 2.0 GiB
- **WHEN** the pool size is read for `precommit`
- **THEN** a slot reserves 3 GiB and the pool holds 3 slots

#### Scenario: too few rows keep the default {#testing/FR-1311/S2}
- **GIVEN** the machine of S1 with 2 `precommit` rows of 1.8 GiB
- **WHEN** the pool size is read
- **THEN** a slot reserves 6 GiB, the pool holds 1 slot, and a waiting run prints `6 GiB a slot (default)`

#### Scenario: a heavier gate gets bigger slots {#testing/FR-1311/S3}
- **GIVEN** the machine of S1 with 5 `prepush` rows whose median peak is 4 GiB
- **WHEN** the pool size is read for `prepush`
- **THEN** a slot reserves 6 GiB and the pool holds 1 slot

#### Scenario: the settings win {#testing/FR-1311/S4}
- **GIVEN** the rows of S1 and `GATEHOUSE_GATE_SLOT_GIB=4`, and then also `GATEHOUSE_GATE_SLOTS=2`
- **WHEN** the pool size is read each time
- **THEN** it is 2 slots of 4 GiB the first time, with `set` in the waiting line, and 2 slots the second

### Requirement: `testing/FR-1242` - a step admits lanes as cores and memory free, not from one reading

The lane runner SHALL admit a waiting lane whenever the idle cores, read live through the step, less one for each lane admitted within the settle window and one for that lane, stay at least one above the configured headroom, and live free memory less the reserve and the costs of lanes still starting covers the lane's cost, within the machine cap and the database bound of `testing/FR-901`; one lane SHALL always start when none runs. Free memory SHALL be the lowest of the machine's available memory and the room under each `memory.high` and `memory.max` of the run's own control group and its ancestors. A lane's `--max-cases` SHALL be sized from the idle CPU when that lane starts, not when the step starts. The progress line SHALL name the running lanes apart from the waiting ones and give the idle cores. The step SHALL record its CPU time over its wall time and its seconds with at least the headroom plus one core idle while a lane that could start waited, and SHALL warn when its queued work exceeded the idle cores and the ratio fell below the configured target.

#### Scenario: cores that free mid-step start more lanes {#testing/FR-1242/S1}
- **GIVEN** a step that began with 5 of 16 schedulers idle, one lane running and seven waiting, memory to spare and a headroom of 2
- **WHEN** another step ends and 8 schedulers read idle, while the running lane goes on
- **THEN** five waiting lanes start within one recheck and two wait, as 8 idle less 5 counted leaves 3, and no lane had to end first

#### Scenario: a busy machine admits no more and says so {#testing/FR-1242/S2}
- **GIVEN** one lane running, two waiting, and 1 of 16 schedulers idle
- **WHEN** the progress line prints
- **THEN** no lane starts, and the line names one running lane, two waiting lanes and 1 idle core

#### Scenario: the slice's ceiling binds before the machine's memory {#testing/FR-1242/S3}
- **GIVEN** a run whose control group's parent has `memory.high` of 14 GiB with 12 GiB in use, 20 GiB available on the machine, a reserve of 0 and lanes of 2 GiB
- **WHEN** free memory is read
- **THEN** it reads 2 GiB, and one waiting lane is admitted, not ten

#### Scenario: a lane started later on an idler machine runs more cases {#testing/FR-1242/S4}
- **GIVEN** lane A that starts with 4 schedulers idle and lane B that starts with 12 idle, each with no other lane in the settle window
- **WHEN** both run
- **THEN** B's `--max-cases` is three times A's

#### Scenario: idle cores beside a queue warn the step {#testing/FR-1242/S5}
- **GIVEN** a target of 6 cores, a step of 600 s at 1.7 cores whose lanes waited while 8 cores sat idle for 300 s, and a second step of the same ratio whose queue was empty
- **WHEN** each step ends
- **THEN** the first is `warned` naming its ratio, the target and the 300 idle seconds, and the second records its ratio and does not warn

### Requirement: `testing/FR-1243` - a step's work is one queue, by rank and then longest first

A step's selected test work SHALL be one queue across its packages, ranks and gate tiers, each item the files of one directory and one rank, with no item predicted above the step's share (the predicted total over the machine cap of `testing/FR-901`) unless one file alone is longer. The queue SHALL be ordered by rank (`testing/FR-1073`) and within a rank by predicted time, longest first, and a slot that frees SHALL start the first item that can start. Items of one directory SHALL run side by side, each under a test partition no running item of that directory holds, and only machine-global items SHALL wait for one another. The step SHALL print its predicted wall time at its start and, at its end, its actual wall time against the bound of the larger of the predicted total over the mean admitted lanes and the longest item, times the configured factor, and SHALL warn above it.

#### Scenario: a later rank starts when a slot frees, not when the earlier rank ends {#testing/FR-1243/S1}
- **GIVEN** one package with items of rank 0 (60 s), rank 1 (300 s) and rank 4 (200 s), and three slots
- **WHEN** the step runs
- **THEN** all three items start within one admission of each other, in that order, each under a different test partition, and the step ends near 300 s, not 560 s

#### Scenario: within a rank the longest goes first across packages {#testing/FR-1243/S2}
- **GIVEN** rank `:last` items of 50 s in package A, 400 s in package B and 120 s in package C, and one slot
- **WHEN** the step runs
- **THEN** they start B, C, A

#### Scenario: a large directory is cut to the step's share {#testing/FR-1243/S3}
- **GIVEN** 3000 s of predicted files in one directory, 600 s in another, none longer than 200 s, and a machine cap of 12
- **WHEN** the queue is built
- **THEN** no item is predicted above 300 s, and both directories' items are interleaved by predicted time

#### Scenario: the step reports its wall time against the bound {#testing/FR-1243/S4}
- **GIVEN** a factor of 1.25, a predicted total of 2400 s, a mean of 6 admitted lanes, a longest item of 300 s and a step that ran 900 s
- **WHEN** the step ends
- **THEN** it prints the 900 s actual against the 500 s bound, and it is `warned`

### Requirement: `testing/FR-1244` - each lane's prediction is checked against its run

Each lane SHALL record its predicted and actual wall time, and the next prediction for a directory SHALL be scaled by the median of that directory's last five actual-over-predicted ratios. A file with no recorded time SHALL be predicted at its test count times the median per-test time recorded for its directory, else for the whole store, and never at a fixed constant. A lane whose actual time is more than the configured factor above or below its prediction SHALL be named in the step's output with both times and the files that had no recorded time. `mix gatehouse.durations --predictions` SHALL print, for each directory, the lanes recorded, the median ratio and the share of lanes within the factor.

#### Scenario: a miss past the factor is named {#testing/FR-1244/S1}
- **GIVEN** a factor of 2 and a lane predicted at 154 s that ran 600 s, two of its files without a recorded time
- **WHEN** the step ends
- **THEN** its output names the lane, 154 s, 600 s and the two files

#### Scenario: a file with no row is predicted from its tests {#testing/FR-1244/S2}
- **GIVEN** a new file with 12 tests in a directory whose recorded tests take a median of 250 ms, and a second new file in a directory with no recorded test
- **WHEN** the lanes are predicted
- **THEN** the first file counts 3 s, and the second counts its tests times the whole store's median per-test time

#### Scenario: a directory that runs slow is predicted slower next time {#testing/FR-1244/S3}
- **GIVEN** a directory whose last five lanes ran 3, 3, 10, 3 and 2 times their predictions
- **WHEN** its next lane is predicted at 100 s from its files
- **THEN** the lane is predicted at 300 s

#### Scenario: the report gives each directory's accuracy {#testing/FR-1244/S4}
- **GIVEN** recorded lanes of two directories, one with four of five lanes within the factor
- **WHEN** `mix gatehouse.durations --predictions` runs
- **THEN** it prints that directory with 5 lanes, its median ratio and 80% within the factor

### Requirement: `testing/FR-1245` - the serial work that bounds a run is ranked

`mix gatehouse.durations --serial` SHALL rank the recorded test modules by the seconds each adds to a run's wall time: a module that does not run async by its whole recorded time, an async one by its recorded time over the cases its lanes ran with. Each row SHALL give the file, whether it runs async, its test count, whether its tests share a module fixture, its serial seconds and its share of its directory's serial seconds, and the first line SHALL give the share of all serial seconds held by modules that do not run async. The test step of a gate SHALL print, at its end, the five rows that bounded it most. Neither the report nor the step SHALL change a test or fail a gate.

#### Scenario: sync modules rank by their whole time {#testing/FR-1245/S1}
- **GIVEN** a sync module of 857 s with 31 tests, an async module of 400 s whose lanes ran 8 cases, and a sync module of 626 s with a module fixture
- **WHEN** `mix gatehouse.durations --serial` runs
- **THEN** the rows are 857 s, 626 s (shares a fixture) and 50 s, in that order, and the first line gives the sync share of 1483 of 1533 s

#### Scenario: the step names what bounded it {#testing/FR-1245/S2}
- **GIVEN** a test step whose files ran with recorded times
- **WHEN** the step ends
- **THEN** it prints five rows in the report's order for the files it ran, and its status is the one its lanes gave

#### Scenario: an empty store reports nothing and fails nothing {#testing/FR-1245/S3}
- **GIVEN** a store with no recorded module
- **WHEN** `mix gatehouse.durations --serial` runs
- **THEN** it prints that no module is recorded and exits 0

### Requirement: `testing/FR-1246` - independent container scenarios of a tier run side by side

A tier step SHALL split each tier lane into items by the Molecule scenarios its files name, files that share no scenario in separate items and files that share one in the same item. Items SHALL be admitted under `testing/FR-1242`, each costing its declared per-scenario memory plus a lane's, while the costs of the running items stay within the room under the run's control group ceiling and their count within the turns of `testing/FR-1094`. The step SHALL print the most items it ran at once, the bound that held it there, and its CPU time over its wall time with the container engine's CPU for its scenarios included.

#### Scenario: independent scenarios run together {#testing/FR-1246/S1}
- **GIVEN** five due Molecule files naming five different scenarios, a declared 2 GiB a scenario, lanes of 1 GiB, a reserve of 0, a `memory.high` of 14 GiB with 2 GiB in use and three Docker turns
- **WHEN** the tier step runs
- **THEN** three items run at once, the next starts when one ends, and the step prints 3 and that the Docker turns held it

#### Scenario: files sharing a scenario stay in one item {#testing/FR-1246/S2}
- **GIVEN** two files that both name the `loop_host` scenario and a third that names `cohost`
- **WHEN** the tier lane is split
- **THEN** it gives two items, the two `loop_host` files together

#### Scenario: the slice's ceiling binds {#testing/FR-1246/S3}
- **GIVEN** the files of S1, eight Docker turns and a `memory.high` of 14 GiB with 8 GiB in use
- **WHEN** the tier step runs
- **THEN** two items run at once and the step prints that memory held it

### Requirement: `testing/FR-1247` - a lane's precommit runs on the loop host when the workstation is saturated

With a loop host in `.gatehouse.exs` (`handback: [host:]`), a `mix precommit` that has waited for a local gate slot (`testing/FR-1181`) past the configured wait, or that finds the machine's one-minute load above its cores, SHALL ask the host for a lane-gate seat and, given one, run the gate there on its exact working tree, uncommitted edits included, printing the host's output and exiting with its status. A pass on the host SHALL be imported for that tree (`testing/FR-1111`), so a later local `mix precommit` of the same tree finds it passed. A host that refuses or does not answer SHALL leave the command waiting for its local slot, after one line naming the host's reason. `GATEHOUSE_LOCAL_ONLY=1` SHALL keep every run local.

#### Scenario: a long local wait moves the run to the host {#testing/FR-1247/S1}
- **GIVEN** a configured wait of 60 s, every local gate slot held for 90 s, and a host with a free seat
- **WHEN** a lane runs `mix precommit` with an uncommitted edit
- **THEN** after 60 s it runs on the host on a tree holding that edit, prints the host's output and exits with the host's status

#### Scenario: a pass on the host counts locally {#testing/FR-1247/S2}
- **GIVEN** a precommit that passed on the host for tree T
- **WHEN** `mix precommit` runs again locally on T
- **THEN** it reports T as passed without running its steps

#### Scenario: a busy or absent host leaves the run local {#testing/FR-1247/S3}
- **GIVEN** a host that refuses with its seats taken, and again a host that does not answer
- **WHEN** `mix precommit` asks for a seat
- **THEN** it prints one line naming the reason and runs once a local slot frees

#### Scenario: local only stays local {#testing/FR-1247/S4}
- **GIVEN** `GATEHOUSE_LOCAL_ONLY=1` and the wait of S1
- **WHEN** `mix precommit` runs
- **THEN** it asks no host and waits for its local slot

### Requirement: `testing/FR-1506` - a newer detached run of a branch supersedes the earlier one

Once a seat has started a run for `mix gatehouse.remote GATE --detach`, the
task SHALL cancel, through `cancel ID`, the earlier detached run this
repository started on the same seat for the same gate and branch, name it as
superseded, and record the new run in its place. The branch SHALL be the REF
when one is given, else the checkout's branch; with neither, the task SHALL
record and cancel nothing. A failed cancel SHALL be named and SHALL NOT fail
the new run's start.

#### Scenario: a second detach of a branch cancels the first {#testing/FR-1506/S1}
- **GIVEN** a seat that started detached run R1 of branch main for prepush
- **WHEN** `mix gatehouse.remote prepush --detach` starts run R2 of main on that seat
- **THEN** the seat is asked to `cancel R1`, the output names R1 as superseded by R2, and a third detach cancels R2 and not R1

#### Scenario: another gate or branch is left running {#testing/FR-1506/S2}
- **GIVEN** a seat that started detached run R1 of branch main for prepush
- **WHEN** a detached precommit of main, or a detached prepush of another branch, starts
- **THEN** the seat is asked to cancel nothing

### Requirement: `testing/FR-1351` - an agent session's VMs run with busy-wait off

The `SessionStart` hook of the `gatehouse-openspec` plugin SHALL append to
the session's `CLAUDE_ENV_FILE` a line that, each time a shell of the session
sources it, adds `+sbwt none +sbwtdcpu none +sbwtdio none` to `ERL_AFLAGS`
after the words it already holds, unless they already hold a `+sbwt` flag.
The line SHALL add no `+S`, and sourcing it twice in one shell SHALL leave
`ERL_AFLAGS` as sourcing it once does. With no `CLAUDE_ENV_FILE` the hook
SHALL write no such line and go on as before.

#### Scenario: a session with no flags gets busy-wait off {#testing/FR-1351/S1}
- **GIVEN** a fixture checkout, a `CLAUDE_ENV_FILE` and no `ERL_AFLAGS` in the hook's environment
- **WHEN** a session opens in the checkout and a shell sources the env file twice
- **THEN** that shell's `ERL_AFLAGS` is `+sbwt none +sbwtdcpu none +sbwtdio none`, the same three flags the gate's child env adds, and holds no `+S`

#### Scenario: an operator's flags are kept and extended {#testing/FR-1351/S2}
- **GIVEN** the checkout of S1 and a shell whose `ERL_AFLAGS` is `+S 4:4 +A 8`
- **WHEN** the shell sources the env file
- **THEN** its `ERL_AFLAGS` is `+S 4:4 +A 8 +sbwt none +sbwtdcpu none +sbwtdio none`

#### Scenario: an operator's busy-wait choice wins {#testing/FR-1351/S3}
- **GIVEN** the checkout of S1 and a shell whose `ERL_AFLAGS` is `+sbwt short`
- **WHEN** the shell sources the env file
- **THEN** its `ERL_AFLAGS` is `+sbwt short`

### Requirement: `testing/FR-1352` - the heavy-run status counts the VMs left busy-waiting

`mix gatehouse.heavy status` SHALL end its output with one line `vms: <n>
running, <m> without busy-wait off`, where `<n>` counts the `beam.smp`
processes the machine's process list shows and `<m>` those whose command
line carries no `sbwt none` flag, spelled with `+` or `-`. When the process
list cannot be read, the line SHALL be `vms: unknown` followed by the reason,
and the task SHALL exit as it does without the line.

#### Scenario: the VMs are counted {#testing/FR-1352/S1}
- **GIVEN** a process list of three `beam.smp` command lines, one carrying `-sbwt none`, one `+sbwt none` and one no flag, and one `bash` line holding the text `beam.smp`
- **WHEN** `mix gatehouse.heavy status` runs over it
- **THEN** its last line is `vms: 3 running, 1 without busy-wait off`

#### Scenario: an unreadable process list is named, not fatal {#testing/FR-1352/S2}
- **GIVEN** a process list command that exits 1
- **WHEN** `mix gatehouse.heavy status` runs
- **THEN** its last line starts with `vms: unknown` and the task exits 0 as it does with a readable list

### Requirement: `testing/FR-1300` - the canary builds only the products its host declares

When `LAGRANGE_CANARY_PRODUCTS` is set, `Ops.Canary` SHALL build, fetch, read for removed packages and stamp only the git products whose name it lists, and every in-repo (`path:`) product. A git product it does not list SHALL cost no fetch and SHALL print one line, `canary: <product>: not on this host; checked by <where>`, where `<where>` is the product's `elsewhere:` text in `ops/canary.exs`, else `elsewhere`. That line SHALL NOT make the step `warned` or `skipped`. Without the variable, every product is built as before. A `blocking: true` product the host does not list SHALL fail the step, since a check that blocks fails when it cannot reach its verdict (`testing/FR-924`).

#### Scenario: a product the host does not declare is named and never fetched {#testing/FR-1300/S1}
- **GIVEN** `ops/canary.exs` names `axonn` with `elsewhere: "the operator's prepush canary and the product's own pin bump"` and `LAGRANGE_CANARY_PRODUCTS=reelsberry`
- **WHEN** the canary runs
- **THEN** it prints `canary: axonn: not on this host; checked by the operator's prepush canary and the product's own pin bump`, makes no git call for `axonn`, and the output holds no fetch error

#### Scenario: an expected absence leaves the step green {#testing/FR-1300/S2}
- **GIVEN** every declared product builds and one product is not declared
- **WHEN** `report/2` runs
- **THEN** it returns `:ok`

#### Scenario: in-repo products need no declaration {#testing/FR-1300/S3}
- **GIVEN** `LAGRANGE_CANARY_PRODUCTS` lists only a git product
- **WHEN** the canary runs
- **THEN** the `path:` product is built as well

#### Scenario: no variable, nothing changes {#testing/FR-1300/S4}
- **GIVEN** `LAGRANGE_CANARY_PRODUCTS` is unset
- **WHEN** the canary runs
- **THEN** every product is built and no `not on this host` line is printed

#### Scenario: a blocking product the host does not list fails {#testing/FR-1300/S5}
- **GIVEN** a `blocking: true` product the host's list leaves out
- **WHEN** `report/2` runs
- **THEN** it returns `{:error, _}` naming the product, and the removed-package check and the stamp read only the products built here

### Requirement: `testing/FR-1301` - a declared product that cannot be fetched warns

On a host that sets `LAGRANGE_CANARY_PRODUCTS`, a listed git product whose fetch fails SHALL make the step `warned`, never `skipped`, and its line SHALL name the source tried, the tail of git's output and the fact that the host declares the product. A listed name that `ops/canary.exs` does not hold SHALL warn naming it. Without the variable, an unfetched product stays `skipped` (`testing/FR-923`), and a blocking product stays `{:error, _}`.

#### Scenario: a declared product with no mirror warns {#testing/FR-1301/S1}
- **GIVEN** `LAGRANGE_CANARY_PRODUCTS=reelsberry` and a source that cannot be fetched
- **WHEN** the canary runs
- **THEN** `report/2` returns `{:warned, _}` whose text names `reelsberry`, its source and `declared on this host`, and the ledger row says `warned`

#### Scenario: a declared name that the file lacks warns {#testing/FR-1301/S2}
- **GIVEN** `LAGRANGE_CANARY_PRODUCTS=resher` and no `resher` in `ops/canary.exs`
- **WHEN** the canary runs
- **THEN** it warns `resher is declared on this host and is not in ops/canary.exs`, and the other products build

#### Scenario: an undeclaring host keeps the skip {#testing/FR-1301/S3}
- **GIVEN** `LAGRANGE_CANARY_PRODUCTS` is unset and a product cannot be fetched
- **WHEN** `report/2` runs
- **THEN** it returns `{:skipped, _}` as before

### Requirement: `testing/FR-1446` - a remote gate run is started, attached to and asked from the workstation

`mix gatehouse.remote GATE [REF] [--seat NAME] [--detach]`, with GATE
`precommit`, `prepush` or `step:NAME`, SHALL bundle REF, by default the
clean HEAD and else the working tree as a commit, over the newest base the
seat's mirror holds, and send it to `lagrange-lane-gate REPO GATE` on the
seat NAME of `Gatehouse.HeavyRun.Remote.seats/1`, the first when no name is
given. Without `--detach` it SHALL stream the run and exit with its status;
with `--detach` it SHALL print the run's id and the command that attaches
to it, and exit 0, or exit with the seat's refusal.

`mix gatehouse.remote attach ID [--seat NAME]` SHALL stream the seat's
attach (`deployment/FR-483`) and exit with its status, and `mix
gatehouse.remote status ID [--seat NAME]` SHALL print the seat's state
line. When either reads a state line with `exit N`, it SHALL record a
verdict on the line's tree in `Gatehouse.Verdicts`, its `gate` the run's
gate, its `status` `ok` for exit 0 and `failed` otherwise, with the `seat`
and `run`, unless that run's verdict is already the tree's last of that
gate. A green prepush whose tree is the clean HEAD's SHALL also record the
HEAD's prepush pass. An attach whose `ssh` exits 255 SHALL print that the
run goes on, with the command to attach again, exit 255 and record nothing.

#### Scenario: a detach prints the run id {#testing/FR-1446/S1}
- **GIVEN** a lane with a handback seat whose `ssh` answers a `--detach` with the seat line and `lane-gate: run R1 of demo detached`
- **WHEN** `mix gatehouse.remote prepush --detach` runs
- **THEN** the seat was sent `lagrange-lane-gate demo prepush --detach` with a bundle on its stdin, and the task prints `R1` and `mix gatehouse.remote attach R1 --seat` naming the seat

#### Scenario: status of an ended run records its verdict once {#testing/FR-1446/S2}
- **GIVEN** a clean lane at HEAD whose seat answers `status R1` with `lane-gate: run R1 of demo, gate prepush, tree T, exit 0`, T the HEAD's tree
- **WHEN** `mix gatehouse.remote status R1` runs twice
- **THEN** `Gatehouse.Verdicts` holds one `prepush` row on T with status `ok`, run `R1`, and `mix gatehouse.passed prepush HEAD` passes

#### Scenario: a lost attach records nothing {#testing/FR-1446/S3}
- **GIVEN** a seat whose `ssh` prints the running state line of R1 and exits 255
- **WHEN** `mix gatehouse.remote attach R1` runs
- **THEN** it exits 255, names the run as going on with the attach command, and no verdict is recorded on the tree

### Requirement: `testing/FR-1194` - a product's override follows its upstream's pins or says why

The `upstream_pins` gate step, part of the `:product` preset's precommit and prepush, SHALL fail for each `override: true` dependency in a product's root `mix.exs` or a `mix.exs` two levels below it outside `deps/` and `_build/` whose `mix.lock` entry resolves to another tag, ref, branch or version than a `packages/*/mix.exs` of an upstream root named under `openspec: [upstream: ...]` declares, unless a comment on the override's line or the line above it names the reason. An override that resolves to what every upstream declaration asks SHALL be reported as removable without failing the step. A product with no upstream SHALL get no finding.

#### Scenario: an override away from the upstream's pin without a reason {#testing/FR-1194/S1}
- **GIVEN** an upstream package that declares ex_sandbox `tag: "v1.12.2"` and jason `~> 1.4`
- **AND** a product that overrides ex_sandbox to `tag: "v1.12.3"` and jason, with no comment, and locks ex_sandbox v1.12.3 and jason 1.4.4
- **WHEN** the step runs
- **THEN** it fails on the ex_sandbox line, naming the locked tag, the upstream file and its tag
- **AND** it reports the jason override as removable without failing

#### Scenario: an override that names its reason {#testing/FR-1194/S2}
- **GIVEN** the same ex_sandbox override with a comment on the line above it
- **WHEN** the step runs
- **THEN** it reports nothing

### Requirement: `testing/FR-1236` - a gate checks its inputs in seconds before its first step

Before its first step, a `prepush` run and a host seat run SHALL check,
besides the checks of `testing/FR-1212`: that the hash of each
`package-lock.json` whose directory a step of the run lists in `npm`
equals the hash `npm ci` recorded in its `node_modules`, that the browser
revision the Playwright package installed there needs is present, that the
test database answers, that free disk is above
the gate's floor, and that each executable pinned in `mise.toml` is at its
pin. The checks SHALL finish within 10 seconds. A gap SHALL end the run with
status `environment` and exit code 75, naming each missing input and the
command that provides it, and no step SHALL run. A caller that passes no
step list SHALL have every tracked `package-lock.json` and its browser
checked.

#### Scenario: a lock newer than node_modules {#testing/FR-1236/S1}
- **GIVEN** a checkout whose `assets/package-lock.json` changed after its `node_modules` was installed
- **WHEN** `mix prepush` starts
- **THEN** it exits 75 before any step, naming the lock file and `npm ci --prefix assets`

#### Scenario: a missing browser {#testing/FR-1236/S2}
- **GIVEN** a seat whose installed Playwright package needs a browser revision that is not in the browser cache
- **WHEN** the seat run starts
- **THEN** it exits 75 naming the revision and the install command

#### Scenario: the database is down {#testing/FR-1236/S3}
- **GIVEN** a test database that refuses connections
- **WHEN** `mix prepush` starts
- **THEN** it exits 75 within 10 seconds naming the database host and port

#### Scenario: everything present {#testing/FR-1236/S4}
- **GIVEN** a prepared checkout
- **WHEN** `mix prepush` starts
- **THEN** the preflight passes in under 10 seconds and its line names each check

#### Scenario: a lock no step of the run reads is not required {#testing/FR-1236/S5}
- **GIVEN** a checkout with a tracked `tools/package-lock.json` and no `tools/node_modules`, and a run none of whose steps lists `tools` in `npm`
- **WHEN** the run starts
- **THEN** the preflight passes without naming `tools/package-lock.json`, and the same checkout with a step that lists `tools` exits 75 naming it and `npm ci --prefix tools`

### Requirement: `testing/FR-1237` - a script committed without its mode fails a static step

The static tier SHALL fail for each tracked file whose content starts with
`#!` and whose mode in the index is not 100755, naming the file and the
command that sets the mode, and the static tier SHALL finish before the
first test tier starts.

#### Scenario: a script at mode 644 {#testing/FR-1237/S1}
- **GIVEN** a tracked file `roles/x/files/render-roles.py` that starts with `#!` at mode 100644
- **WHEN** the static tier runs
- **THEN** it fails naming the file and `git update-index --chmod=+x`

#### Scenario: a data file with no shebang {#testing/FR-1237/S2}
- **GIVEN** a tracked file at mode 100644 that does not start with `#!`
- **WHEN** the static tier runs
- **THEN** it does not name the file

### Requirement: `testing/FR-1238` - the first failure is shown when it happens

Under keep-going, a gate SHALL print a failing step's findings and append a
`step_red` event naming the step, the tree and the failures the moment the
step ends, before later steps end. The `affected` step SHALL run the test
files the diff added or changed before the other tests it selects.

#### Scenario: an early red in a long gate {#testing/FR-1238/S1}
- **GIVEN** a prepush whose `affected` step fails at minute 3 and whose other steps run until minute 20
- **WHEN** the `affected` step ends
- **THEN** its findings are printed and a `step_red` event exists at minute 3, and the gate still runs its other steps

#### Scenario: the diff's own tests first {#testing/FR-1238/S2}
- **GIVEN** a diff that changes `test/demo_root_test.exs` and a module 40 other test files reach
- **WHEN** `affected` runs
- **THEN** `test/demo_root_test.exs` runs before the 40 others

### Requirement: `testing/FR-2057` - every gate tree copy goes through one clone that keeps mtimes

`packages/gatehouse/priv/bin/gatehouse-clone-tree FROM TO` SHALL copy the directory FROM to TO whole or not at all:
into a partial directory beside TO, renamed to TO only when the copy succeeded, and removed otherwise. Every copied
file SHALL keep its mtime. It SHALL try `cp -c -p -R` on macOS, `cp --reflink=auto -p -R` on Linux, and `cp -p -R`
when the first fails or on any other system. When TO is named `_build` and FROM's parent holds `mix.lock`, it SHALL
write `TO/.gatehouse-clone` with FROM, the time and the SHA-256 of that `mix.lock`. `Gatehouse.Tree.clone/2` SHALL run
the script and return `:ok` or `{:error, output}`. The copies of `deps` and `_build` in `ops/scripts/prepare_deps.exs`,
`Gatehouse.CommitGate`, `Gatehouse.Handback`, `Gatehouse.Tests.Repeat`, `Gatehouse.Worktrees.Add`,
`Gatehouse.OpenSpec.LaneNew`, `Lagrange.Loop.TaskGate`, `mix lagrange.upgrade`, `gate-worker.sh` and `session-start.sh`
SHALL use it.

#### Scenario: a clone keeps mtimes and stamps the build {#testing/FR-2057/S1}
- **GIVEN** a checkout with `mix.lock` and a `_build` file whose mtime is a day old
- **WHEN** `Gatehouse.Tree.clone/2` copies `_build` into another directory
- **THEN** the copied file has the same mtime, and `.gatehouse-clone` names the source and the SHA-256 of `mix.lock`

#### Scenario: a cp without copy-on-write still keeps mtimes {#testing/FR-2057/S2}
- **GIVEN** a `cp` on the path that refuses `-c` and `--reflink`
- **WHEN** the script clones a directory
- **THEN** it copies with `cp -p -R` and every mtime is kept

#### Scenario: a failed copy leaves nothing {#testing/FR-2057/S3}
- **GIVEN** a `cp` on the path that writes one file and then fails
- **WHEN** the script clones a directory
- **THEN** it exits non-zero, TO does not exist and no partial directory is left

### Requirement: `testing/FR-2058` - a new recursive copy of `deps` or `_build` names the clone instead

`source_rules` SHALL report a finding for each recursive `cp` (`-R` or `-r`, in a shell file or a `System.cmd`
argument list) and each `File.cp_r` whose source or target names `deps` or `_build`, in every file it checks except
`packages/gatehouse/priv/bin/gatehouse-clone-tree`. The finding SHALL name `Gatehouse.Tree.clone/2` and the script.

#### Scenario: an Elixir copy of `_build` is refused {#testing/FR-2058/S1}
- **GIVEN** a module calling `System.cmd("cp", ["-p", "-R", Path.join(root, "_build"), to])`
- **WHEN** `source_rules` runs
- **THEN** it reports the line and names `Gatehouse.Tree.clone/2`

#### Scenario: a shell copy of `deps` is refused and the clone script is not {#testing/FR-2058/S2}
- **GIVEN** a shell script with `cp -R "$dir/deps" "$shadow/deps"`, and the clone script itself
- **WHEN** `source_rules` runs
- **THEN** it reports the shell script's line and nothing in the clone script

#### Scenario: another recursive copy passes {#testing/FR-2058/S3}
- **GIVEN** a module calling `File.cp_r(fixtures, tmp)`
- **WHEN** `source_rules` runs
- **THEN** it reports nothing for that line

### Requirement: `testing/FR-1284` - gate and test VMs run on their seat's share of the cores

The gate and lane runners SHALL start every child VM with `+S N:N` in
`ERL_AFLAGS`, beside the busy-wait flags of `testing/FR-908`. N SHALL be
the seat's core share: the online schedulers over `GATEHOUSE_SEATS`
(1 when unset), over the budget's units for a test lane, rounded down
and at least 2. A `+S` the operator already set in `ERL_AFLAGS` SHALL be
kept and no second one added. `vm_schedulers: :off` in `.gatehouse.exs`,
or `GATEHOUSE_VM_SCHEDULERS=off`, SHALL leave `+S` out and keep the
busy-wait flags; `vm_schedulers: N` SHALL pin N. Releases SHALL NOT
carry `+S`.

#### Scenario: the share follows the seats and the units {#testing/FR-1284/S1}
- **WHEN** the child env is built for 16 online schedulers with `GATEHOUSE_SEATS=32` and 3 units, then with `GATEHOUSE_SEATS=4` and 1 unit, then with no `GATEHOUSE_SEATS` and 2 units
- **THEN** `ERL_AFLAGS` holds `+S 2:2`, then `+S 4:4`, then `+S 8:8`, each time with the busy-wait flags once

#### Scenario: an operator's value is kept {#testing/FR-1284/S2}
- **WHEN** the child env is built with `ERL_AFLAGS` already holding `+S 6:6`
- **THEN** `ERL_AFLAGS` holds `+S 6:6` once and no other `+S`

#### Scenario: the setting turns the bound off {#testing/FR-1284/S3}
- **WHEN** the child env is built with `vm_schedulers: :off`, then with `GATEHOUSE_VM_SCHEDULERS=off` and no setting, then with `vm_schedulers: 3`
- **THEN** the first two hold the busy-wait flags and no `+S`, and the third holds `+S 3:3`

### Requirement: `testing/FR-2063` - a lane's task commit is not graded

On a lane branch, a branch other than the base `mix gatehouse.base --ref` prints, a `git commit` made with no `GATEHOUSE_ACTOR` SHALL start no background precommit (`testing/FR-1033`) and SHALL NOT be refused because the commit it builds on holds a red precommit verdict. The `readonly` and `test_integrity` guards SHALL still run before it. On the base branch, on a detached HEAD, and where the base cannot be read, the commit SHALL be graded as `testing/FR-1033` states.

#### Scenario: a lane commit starts no gate {#testing/FR-2063/S1}
- **GIVEN** a fixture checkout with the plugin's hooks on branch `lane/x`, base `main`
- **WHEN** a session with no `GATEHOUSE_ACTOR` commits
- **THEN** the commit is made and no precommit run starts or is queued for it

#### Scenario: a red parent does not refuse a lane commit {#testing/FR-2063/S2}
- **GIVEN** the checkout of S1 whose last commit's recorded verdict is red
- **WHEN** the session commits again
- **THEN** the commit is made

#### Scenario: a guard still runs on a lane {#testing/FR-2063/S3}
- **GIVEN** the checkout of S1 and a staged edit to a file a `readonly` row protects
- **WHEN** the session commits
- **THEN** no commit is made and the refusal names the file and `readonly`

#### Scenario: the base branch is graded as before {#testing/FR-2063/S4}
- **GIVEN** the checkout of S1 on `main` whose last commit's verdict is red
- **WHEN** the session commits
- **THEN** the commit is made and the hook's warning names the red commit and its failed step

### Requirement: `testing/FR-2064` - an agent's or the runner's lane commit runs only the guards

With `GATEHOUSE_ACTOR=agent` or `runner` on a lane branch, the `pre-commit` hook SHALL run the `readonly` and `test_integrity` steps on the commit and no other step, SHALL record no verdict, and SHALL make the commit when both pass. With `GATEHOUSE_ACTOR=orchestrator`, or on the base branch, `testing/FR-1344` holds unchanged.

#### Scenario: a subagent's lane commit runs two guards {#testing/FR-2064/S1}
- **GIVEN** a fixture checkout with the gatehouse hooks on branch `lane/x`, base `main`
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the commit is made, `readonly` and `test_integrity` ran, `gatehouse.run` did not and no verdict is recorded

#### Scenario: a guard refuses it {#testing/FR-2064/S2}
- **GIVEN** the checkout of S1 whose `readonly` step fails
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** no commit is made and the output names the step

#### Scenario: the orchestrator's commit is still the gate {#testing/FR-2064/S3}
- **GIVEN** the checkout of S1
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=orchestrator`
- **THEN** `gatehouse.run precommit --tree` runs

### Requirement: `testing/FR-2065` - a lane ends with one green precommit

The lane protocol SHALL tell an agent in a lane to run one `mix precommit` on the branch head once its tasks are committed, fix every finding in one pass and commit once more; and `mix gatehouse.lane.push` SHALL refuse a head with no green precommit verdict, as it does today.

#### Scenario: the protocol names the one gate {#testing/FR-2065/S1}
- **GIVEN** the lane protocol skill
- **WHEN** it is read for the gate rules
- **THEN** it says a task commit runs no gate and the lane ends with one `mix precommit` on the head

### Requirement: `testing/FR-1385` - the drift report names the bumps the locked dependencies need

`mix gatehouse.deps_drift` SHALL print one candidate for each finding the
audit of `testing/FR-297` fails on, with the package, the lock, the locked
version and the first version that clears it when the advisory names one,
and one candidate for each direct dependency of each audited project whose
latest release lies outside its requirement, with the requirement and that
release. `--json` SHALL print the candidates as a JSON list instead. The
task SHALL exit 0 whatever it finds, and SHALL exit non-zero only when an
audit or `mix hex.outdated` cannot run, naming which. `testing/FR-297` and
the accepted list SHALL be read as they are and not changed.

#### Scenario: an unaccepted advisory is a candidate {#testing/FR-1385/S1}
- **GIVEN** a lock holding `idna` 6.1.1 and an advisory against it first patched in 6.1.2 that `deps.accepted` does not name
- **WHEN** `mix gatehouse.deps_drift --json` runs
- **THEN** it prints a candidate for `idna` with the lock, 6.1.1, 6.1.2 and the advisory id, and exits 0

#### Scenario: an accepted advisory is no candidate {#testing/FR-1385/S2}
- **GIVEN** the advisory of S1 named in `deps.accepted`
- **WHEN** the task runs
- **THEN** it prints no candidate for `idna`

#### Scenario: a breaking release of a direct dependency is a candidate {#testing/FR-1385/S3}
- **GIVEN** a direct dependency required as `~> 1.4` whose latest release is 2.0.0, and a transitive dependency whose latest release lies outside its parent's requirement
- **WHEN** the task runs
- **THEN** it prints a candidate for the direct dependency with `~> 1.4` and 2.0.0, and none for the transitive one

#### Scenario: an audit that cannot run fails the task {#testing/FR-1385/S4}
- **GIVEN** an advisory feed that cannot be fetched
- **WHEN** the task runs
- **THEN** it exits non-zero naming the audit that could not run

### Requirement: `testing/FR-1076` - a broken Docker VM ends the gate as an environment failure

When Docker is installed and a gate run has a due `:integration_docker`
lane, the gate SHALL check, before the first such lane starts, that
`docker info` answers 0 within 10 s and that a named volume can be
created and removed within 10 s. A failed check SHALL end the run with
the `environment` status of `testing/FR-1059`, kind `docker`, naming the
failed command, the first line of its output and the fix, SHALL exit 75,
and SHALL start no `:integration_docker` lane. A step whose output holds
`Read-only file system` with a Docker signature SHALL be confirmed as
kind `docker` when the volume check fails at the step's end. With no
`docker` executable the tier SHALL be reported as not run, as before.

#### Scenario: a read-only VM stops the Docker lanes {#testing/FR-1076/S1}
- **GIVEN** a `docker` on the PATH whose `info` answers 0 and whose `volume create` fails with `Read-only file system`, and a gate run with one due Docker lane and one due unit lane
- **WHEN** the gate runs
- **THEN** it prints `environment:` with kind `docker`, `volume create` and `Read-only file system`, exits 75, runs the unit lane, and starts no Docker lane

#### Scenario: a daemon that does not answer in time {#testing/FR-1076/S2}
- **GIVEN** a `docker` on the PATH whose `info` sleeps 15 s
- **WHEN** the gate runs with a due Docker lane
- **THEN** it ends `environment` with kind `docker` naming `docker info` and the 10 s limit, within 12 s of the check's start

#### Scenario: a healthy daemon runs the tier {#testing/FR-1076/S3}
- **GIVEN** a `docker` on the PATH whose `info`, `volume create` and `volume rm` answer 0
- **WHEN** the gate runs with a due Docker lane
- **THEN** the Docker lane starts and no probe volume is left

#### Scenario: a step's read-only failure is confirmed as docker {#testing/FR-1076/S4}
- **GIVEN** a fixture step whose output holds `docker: Error response from daemon` and `Read-only file system`, a writable `_build`, and a `docker` whose `volume create` fails
- **WHEN** the step ends
- **THEN** the step reads `ENVIRONMENT` with kind `docker`, not `failed`

### Requirement: `testing/FR-9166` - a commit guard reads the tree without compiling it

`mix gatehouse.step NAME` for a guard of a commit (`readonly`,
`test_integrity` and `task_ledger`, `testing/FR-1033`, `testing/FR-2063`)
SHALL load the code paths of the build the checkout already holds, without
checking or compiling the project or its dependencies, and SHALL read the
tree's files as data. It SHALL run its VM on the seat's scheduler share
(`testing/FR-1284`). When that build holds no compiled Gatehouse, the guard
SHALL compile as before, run, and print one line
`gatehouse.step NAME: compiled N files in S s before the guard`. A guard
SHALL never pass without running.

#### Scenario: a guard on a built checkout compiles nothing {#testing/FR-9166/S1}
- **GIVEN** a checkout whose build holds Gatehouse and whose tree has a changed `lib/` file and a moved `mix.lock` since that build
- **WHEN** `mix gatehouse.step readonly --format json` runs there
- **THEN** the guard's verdict is printed, no file under the build changes its mtime, and no "compiled" line is printed

#### Scenario: a guard with no built Gatehouse compiles and says so {#testing/FR-9166/S2}
- **GIVEN** a checkout with no build
- **WHEN** `mix gatehouse.step test_integrity --format json` runs there
- **THEN** the guard runs and gives its verdict, and stderr holds `gatehouse.step test_integrity: compiled N files in S s before the guard` with N above 0

### Requirement: `testing/FR-1405` - a lane-gate client gives up a silent host

Every `ssh` that gatehouse opens to `lagrange-lane-gate`, the precommit
offload of `testing/FR-1247` and the remote seat of `testing/FR-1347` and
`testing/FR-1350` (its report, its heavy verbs and its runs), SHALL pass
`-o ServerAliveInterval=15 -o ServerAliveCountMax=4` beside its present
options, so a host that stops answering ends the call within about a minute
and the host sees the session close (`deployment/FR-446`). A run the host
started whose `ssh` then exits 255 SHALL end non-zero with a line naming the
host and the lost connection, and SHALL record no pass for its tree.

#### Scenario: both clients keep the session alive {#testing/FR-1405/S1}
- **GIVEN** a stub `ssh` on `PATH` that records its arguments
- **WHEN** a precommit offloads to the host, and a remote seat is asked for its report and runs a prepush
- **THEN** every recorded call carries `ServerAliveInterval=15` and `ServerAliveCountMax=4`

#### Scenario: a lost host after the start is no pass {#testing/FR-1405/S2}
- **GIVEN** a stub `ssh` that prints the host's seat line for tree T and then exits 255
- **WHEN** a precommit offloads tree T to it
- **THEN** the command exits non-zero, its last line names the host and the lost connection, and a later local precommit of T does not find it passed

### Requirement: `testing/FR-12194` — a database call in a loop or Elixir work over a read is refused in new code

`Gatehouse.SourceRules.DbInLoop` SHALL provide `db_in_loop`, naming an `Ash` read or write, a `Repo` call, a call to a module of `source_rules: [db_in_loop: [modules:]]` or a call to a function of the same file that makes one, inside an `Enum.map`, `each`, `reduce`, `flat_map`, `filter` or similar callback or a `for` body; and `filter_after_read`, naming an `Enum` filter, reject, find, sum, reduce or count over a variable bound from such a call in the same function. A file in the rule's `seams:` row SHALL pass; a file counted in the `db_in_loop: [baseline:]` file SHALL pass while its hits do not exceed its row, and a row above its hits or with none SHALL be reported.

#### Scenario: each shape is named, other loops are not {#testing/FR-12194/S1}
- **GIVEN** a callback that calls `Ash.get!`, a `for` body that calls `Ash.calculate!`, a capture of a configured module's function and a capture of a local function that reads
- **WHEN** `db_in_loop` scans them
- **THEN** each is named, and a read before a loop, a read in a generator and a pure callback are not

#### Scenario: Elixir work over a bound read is named {#testing/FR-12194/S2}
- **GIVEN** `rows = Ash.read!(q)` then `Enum.filter(rows, ...)`, and `with {:ok, rows} <- Ash.read(q), do: Enum.sum(rows)`
- **WHEN** `filter_after_read` scans them
- **THEN** both are named, and `Enum.filter` over a function argument is not

#### Scenario: only new hits fail {#testing/FR-12194/S3}
- **GIVEN** a baseline row of 1 for a file with 1 hit, a row of 1 for a file with 2, a seams row for a third file and a new file with a hit
- **WHEN** the rule runs
- **THEN** the second file's hits and the new file's are named, the counted and permitted files are not, and a row for a file with no hit is reported stale

### Requirement: `testing/FR-1512` - an idle heavy run lets one queued run in

The heavy-run queue SHALL admit the next queued run beside a holder that has no waiting lane, runs at most two lanes or only its reruns, and leaves at least half the seat's cores idle; SHALL admit at most one such guest at a time; SHALL keep the guest under the load ceiling of `testing/FR-1420`; and SHALL name the guest and its holder in its status.

#### Scenario: a queued run starts beside an idle holder {#testing/FR-1512/S1}
- **GIVEN** a holder reporting one running lane, no waiting lane and 12 of 16 cores idle, and one queued run
- **WHEN** the queue checks admission
- **THEN** the queued run starts, and the status names it as the holder's guest

#### Scenario: a busy holder keeps the seat {#testing/FR-1512/S2}
- **GIVEN** a holder reporting four running lanes, or any waiting lane
- **WHEN** the queue checks admission
- **THEN** the queued run keeps waiting

#### Scenario: one guest at a time {#testing/FR-1512/S3}
- **GIVEN** an idle holder with a guest already running and a second queued run
- **WHEN** the queue checks admission
- **THEN** the second run keeps waiting

### Requirement: `testing/FR-1439` - one debt ledger filled from what the gates read

The platform SHALL compute the repository's debt entries from their sources at each read: quarantine tags, skip tags, TODO comments, exclusions, debt ratchet rows, blocked and measurement tasks of approved changes, open parks, test files over the slow threshold, pins behind their upstream, and manual rows. Each entry SHALL hold what, where, origin, a cost as a metric and a value, an expiry and a closing change, each null when its source gives none. A manual row that a source also yields SHALL be named as a duplicate.

#### Scenario: a quarantine tag {#testing/FR-1439/S1}
- **GIVEN** a test tagged `quarantine: {"fix-x", ~D[2026-11-10]}`
- **WHEN** the entries are read
- **THEN** one entry has origin `quarantine`, metric `unguarded_tests`, cost 1, expiry 2026-11-24 and closing `fix-x`

#### Scenario: an annotated TODO and an open measurement task {#testing/FR-1439/S2}
- **GIVEN** a file with `# TODO tidy  debt: fix-x 2026-12-01` and an approved change with an open `{no-behavior: measurement}` task 2.1
- **WHEN** the entries are read
- **THEN** one entry has origin `todo`, expiry 2026-12-01 and closing `fix-x`, and one has origin `measurement`, where `CHANGE/2.1` and closing the change

#### Scenario: a slow test file {#testing/FR-1439/S3}
- **GIVEN** a `time.ceiling` row `median:test/a_test.exs 14000` and a slow threshold of 10000
- **WHEN** the entries are read
- **THEN** one entry has origin `slow_test`, metric `slow_ms` and cost 4000

#### Scenario: a manual duplicate {#testing/FR-1439/S4}
- **GIVEN** a manual row whose where is the quarantined test of S1
- **WHEN** the entries are read
- **THEN** the manual row is named as a duplicate of the quarantine entry

### Requirement: `testing/FR-1440` - a new marker needs its debt annotation

The precommit step `debt_markers` SHALL refuse each line the work adds that holds a TODO, FIXME, XXX or HACK comment, a skip tag, or a check exclusion, unless that line or the line above holds `debt: CLOSING DATE` naming an open change or a handle and a date after today. A line that was there before the work SHALL NOT be judged.

#### Scenario: an unannotated skip {#testing/FR-1440/S1}
- **GIVEN** work that adds `@tag :skip` above a test
- **WHEN** `debt_markers` runs
- **THEN** it fails naming the file, the line and the missing annotation

#### Scenario: an annotated TODO {#testing/FR-1440/S2}
- **GIVEN** work that adds `# TODO split  debt: fix-x 2026-12-01` with change `fix-x` open
- **WHEN** `debt_markers` runs
- **THEN** it passes

#### Scenario: a closed or past annotation {#testing/FR-1440/S3}
- **GIVEN** work that adds one marker annotated with a change that does not exist and one annotated with a past date
- **WHEN** `debt_markers` runs
- **THEN** it fails with two findings, one naming the unknown change and one the past date

#### Scenario: an old marker {#testing/FR-1440/S4}
- **GIVEN** a committed unannotated `# TODO` and work that edits another line of the same file
- **WHEN** `debt_markers` runs
- **THEN** it passes

### Requirement: `testing/FR-1441` - a debt budget, a trend and due work

`mix gatehouse.debt` SHALL print the entries with their cost per metric, the count against the configured budget, the expired entries and the count now, 7 and 28 days ago, and SHALL append one `debt_total` journal event per UTC day. `mix gatehouse.debt due --write` SHALL write one draft change with `priority: 0` holding one task per expired entry and, when the count is over the budget, per costliest entry until the rest fits. Both SHALL exit 0 whatever the ledger holds.

#### Scenario: over the budget {#testing/FR-1441/S1}
- **GIVEN** a budget of 2 and three entries, none expired, with costs 5, 1 and 3 in one metric
- **WHEN** `mix gatehouse.debt due --write` runs
- **THEN** it writes a draft with `priority: 0` and one task, for the entry of cost 5

#### Scenario: one total per day {#testing/FR-1441/S2}
- **GIVEN** a journal with no `debt_total` event today
- **WHEN** `mix gatehouse.debt` runs twice
- **THEN** the journal holds one `debt_total` event for today

#### Scenario: never a failure {#testing/FR-1441/S3}
- **GIVEN** expired entries and a count over the budget
- **WHEN** `mix gatehouse.debt` and `mix gatehouse.debt due` run
- **THEN** both exit 0

### Requirement: `testing/FR-1232` - the gates reap their own temporary worktrees

Before its first step, every gate entry point that creates temporary
worktrees SHALL remove the hand-back trial worktrees whose owner process
no longer exists and the shadow worktrees whose checkout is gone or that
were not used for 2 days, registered or not, and SHALL then prune the
checkout's worktree list. It SHALL NOT remove a temporary worktree whose
owner process exists.

#### Scenario: a trial left by a killed run {#testing/FR-1232/S1}
- **GIVEN** a registered `gatehouse-handback-<pid>-<n>` worktree whose pid does not exist
- **WHEN** a hand-back starts
- **THEN** the directory is gone and `git worktree list` does not name it

#### Scenario: a trial in use {#testing/FR-1232/S2}
- **GIVEN** a trial worktree whose pid is a live process
- **WHEN** another hand-back starts
- **THEN** the trial worktree stays

#### Scenario: an orphan shadow {#testing/FR-1232/S3}
- **GIVEN** an unregistered `gatehouse-shadow-<key>` directory 3 days old
- **WHEN** the gate worker starts
- **THEN** the directory is gone

### Requirement: `testing/FR-1832` - a gate keeps going past a red unless the run stops at its first red

A gate run SHALL run every step past a failed step and SHALL start every test lane of a step past a failed lane, unless `GATEHOUSE_KEEP_GOING` is `0`; unset, it SHALL keep going. `mix gatehouse.run GATE --stop-at-first-red`, and so `mix prepush --stop-at-first-red` and `mix precommit --stop-at-first-red`, SHALL run as under `GATEHOUSE_KEEP_GOING=0`. Under `GATEHOUSE_KEEP_GOING=0` the stop rules of `testing/FR-1073` and `testing/FR-1308` SHALL hold as written; otherwise a red of the prepush cheap stage or a fast red SHALL stop no step. The run SHALL fail when any step failed, and its summary SHALL list every failed step.

#### Scenario: every step runs past a red {#testing/FR-1832/S1}
- **GIVEN** a prepush of three steps run one after another, the first two of which fail, and no `GATEHOUSE_KEEP_GOING`
- **WHEN** the gate runs
- **THEN** all three steps start, the summary lists the first two as failed and the third as ok, and the gate fails

#### Scenario: a run that stops at its first red {#testing/FR-1832/S2}
- **GIVEN** the steps of S1
- **WHEN** the gate runs under `GATEHOUSE_KEEP_GOING=0`, and again as `mix gatehouse.run prepush --stop-at-first-red`
- **THEN** in both only the first step starts and the others are listed `not run: cheap red in` the first

#### Scenario: a cheap red stops nothing by default {#testing/FR-1832/S3}
- **GIVEN** the run of `testing/FR-1308/S1`, with no `GATEHOUSE_KEEP_GOING` and again with `GATEHOUSE_KEEP_GOING=1`
- **WHEN** the gate runs
- **THEN** in both `affected` starts after `compile` and passes, `loop.rehearsal` is listed failed, no row reads `cheap red`, and the gate fails

### Requirement: `testing/FR-1833` - each red is said and recorded the moment it lands

When a step fails, the gate SHALL print at once on stderr one line `gatehouse: red STEP: LINE`, LINE the first non-blank line of the step's failure, and SHALL append one JSON line to `.gatehouse/reds.jsonl` under the run's root, holding `step`, `file` and `line` of the first `*_test.exs:N` the failure names (null when none), `failure` (LINE) and `at` (ISO 8601). A gate run's start SHALL empty that file and, where `.gatehouse/.gitignore` is absent, write one naming the file and itself, so git does not see them. A file that cannot be written SHALL NOT fail the run. The loop host's mix shim SHALL bring back the record a command wrote on its seat with the files it changed, replacing the local untracked record.

#### Scenario: a red is said and recorded before the run ends {#testing/FR-1833/S1}
- **GIVEN** a prepush whose first step fails naming `test/a_test.exs:12` and whose second step reads `.gatehouse/reds.jsonl` while it runs
- **WHEN** the gate runs
- **THEN** the line `gatehouse: red tests: 1) test a red (ATest)` is printed before the second step reads, and the second step reads one row with `step` `tests`, `file` `test/a_test.exs`, `line` 12, that `failure` and an ISO 8601 `at`

#### Scenario: a run's start empties the record, which git does not see {#testing/FR-1833/S2}
- **GIVEN** a `.gatehouse/reds.jsonl` holding a row of an earlier run
- **WHEN** a green gate runs
- **THEN** the file is empty and `git status --porcelain` prints nothing

#### Scenario: the record of a seat run comes back {#testing/FR-1833/S3}
- **GIVEN** a loop host whose mix runs on a seat, and a command that writes a record of reds there and fails
- **WHEN** the command runs twice
- **THEN** after each run the work tree's record is the one that run wrote, and `git status --short` shows no `.gatehouse` file

### Requirement: `testing/FR-1539` - a credo step the preset's planner narrows to the changed files

A gate that names `:credo` SHALL get a step `credo` that runs the project's
`credo` task with `--strict` and the paths its planner gives, and blocks
when that task fails. `Gatehouse.Planner.Diff` SHALL give it the changed
`.ex` and `.exs` files that still exist and lie outside `deps/` and
`_build/`; SHALL run it whole when a changed path is `.credo.exs`; and SHALL
skip it when no changed path is either. `Gatehouse.Planner.Whole` SHALL run
it whole. No preset SHALL add `:credo` by itself.

#### Scenario: the diff's sources are linted, nothing else {#testing/FR-1539/S1}
- **GIVEN** a diff with `lib/a.ex`, `test/b_test.exs`, `deps/x/lib/y.ex`, `_build/z.ex`, `README.md`, `lib/d.heex` and a deleted `lib/c.ex`
- **WHEN** `Gatehouse.Planner.Diff` plans the scope `credo`
- **THEN** it answers `{:run, ["lib/a.ex", "test/b_test.exs"]}`

#### Scenario: a changed credo config lints the whole tree {#testing/FR-1539/S2}
- **GIVEN** a diff with `.credo.exs` and `lib/a.ex`
- **WHEN** `Gatehouse.Planner.Diff` plans the scope `credo`
- **THEN** it answers `{:run, []}`

#### Scenario: a diff without sources skips credo {#testing/FR-1539/S3}
- **GIVEN** a diff with `README.md` and `assets/app.js`
- **WHEN** `Gatehouse.Planner.Diff` plans the scope `credo`
- **THEN** it answers `:skip`

#### Scenario: the step hands the planned paths to credo and blocks on its failure {#testing/FR-1539/S4}
- **GIVEN** a stub `credo` Mix task that records its arguments and fails when one of them is `lib/bad.ex`
- **WHEN** the step `credo` runs with the paths `lib/a.ex` and then `lib/bad.ex`
- **THEN** the stub recorded `--strict lib/a.ex` and `--strict lib/bad.ex`, the first run passes and the second blocks with the fix line naming `mix credo --strict`

#### Scenario: the preset does not add credo {#testing/FR-1539/S5}
- **GIVEN** the preset `:product`
- **WHEN** its precommit and prepush steps are listed
- **THEN** neither holds `credo`

### Requirement: `testing/FR-1015` — code per declaration only falls

When `complexity: [declarations:]` is set, the complexity step SHALL
measure, per package, its `lib` lines and its `test` lines, each divided by
its declaration count and rounded down. It SHALL report each measure that
is above its row in `complexity.ceiling`, and SHALL NOT block. Writing the
ceiling SHALL only lower these rows.

#### Scenario: code grows faster than declarations {#testing/FR-1015/S1}
- **WHEN** a commit adds 500 `lib` lines and no declaration, and the measure passes its row
- **THEN** the step ends `warned` and reports `lines_per_declaration` with both values

#### Scenario: writing never raises {#testing/FR-1015/S2}
- **WHEN** `--write` runs while `test_lines_per_declaration` is above its row
- **THEN** the row keeps its value

### Requirement: `testing/FR-1016` — a declaration is a module that uses a declared DSL

A declaration SHALL be a module under the package's `lib` that `use`s a
module named in `declarations:`, read from source. A module SHALL count
once however many such `use` lines it holds. With no declaration, the step
SHALL write neither row.

#### Scenario: a test support resource does not count {#testing/FR-1016/S1}
- **WHEN** a module under `test/support` uses `Ash.Resource`
- **THEN** the declaration count is unchanged

#### Scenario: no declarations {#testing/FR-1016/S2}
- **WHEN** `declarations:` is set and the package has no module that uses a named module
- **THEN** `complexity.ceiling` gains neither row and nothing is reported

### Requirement: `testing/FR-1361` - a recorded test time carries the load it ran under

Each recorded time of a test file, a test, a lane and a prediction row SHALL be stored with the load factor at its end, the one-minute load over the seat's CPUs and at least 1, or 1 where the load cannot be read. The store's typical time of a row SHALL be the median of its times each divided by its factor. A row that holds a factored sample SHALL ignore its unfactored samples, and a row with none SHALL read its unfactored samples as before.

#### Scenario: a loaded sample counts at its work {#testing/FR-1361/S1}
- **GIVEN** a file recorded at 100 s with a load of 8 on 16 CPUs, 300 s with a load of 48 on 16 CPUs and 110 s with a load of 4 on 16 CPUs
- **WHEN** its typical time is read
- **THEN** it is 100 s, the median of 100, 100 and 110 s

#### Scenario: old samples give way to the first factored one {#testing/FR-1361/S2}
- **GIVEN** a row with four unfactored samples of 500 s and then one factored sample of 120 s at factor 1
- **WHEN** its typical time is read
- **THEN** it is 120 s

#### Scenario: an unreadable load counts as no load {#testing/FR-1361/S3}
- **GIVEN** a seat whose load cannot be read and a file that ran 90 s
- **WHEN** the file's time is recorded and read
- **THEN** the sample's factor is 1 and the typical time is 90 s

### Requirement: `testing/FR-1362` - a step predicts its wall time at the current load

A test step's start line SHALL print its predicted wall time as the typical times scaled by the current load factor, and SHALL name that factor. The directory ratio of `testing/FR-1244` SHALL compare each lane's actual time divided by its load factor with its prediction.

#### Scenario: the start line names the factor {#testing/FR-1362/S1}
- **GIVEN** items whose typical times give a predicted wall of 400 s and a current load factor of 2.5
- **WHEN** the step starts
- **THEN** its start line gives about 1000 s and names the factor 2.5

#### Scenario: a slow lane on a loaded host is not a miss {#testing/FR-1362/S2}
- **GIVEN** a lane predicted at 100 s that ran 300 s at a load factor of 3, and a prediction factor of 2
- **WHEN** the lane ends
- **THEN** no prediction miss is named and the directory's next ratio reads 1.0 from that row

### Requirement: `testing/FR-1364` - the duration store reports the load of its samples

`mix gatehouse.durations` SHALL print, for each row, its typical time, the median of its raw times and the median factor of its samples, and `--loaded` SHALL list only the rows whose every sample was taken above a factor of 2.

#### Scenario: the report shows raw and typical times {#testing/FR-1364/S1}
- **GIVEN** the row of `testing/FR-1361/S1`
- **WHEN** `mix gatehouse.durations` runs
- **THEN** its line shows a typical time of 100 s, a raw median of 110 s and a median factor of 1.0

#### Scenario: loaded rows are listed {#testing/FR-1364/S2}
- **GIVEN** one row whose three samples had factors 2.5, 3 and 4, and one with factors 1, 3 and 3
- **WHEN** `mix gatehouse.durations --loaded` runs
- **THEN** it lists the first row and not the second

### Requirement: `testing/FR-9163` - a queued heavy run has a wall time

A heavy run whose enqueuer gives no timeout SHALL get the wall time
`heavy: [wall_s:]` of the root's `.gatehouse.exs`, 14400 seconds when unset,
counted from its admission; `nil` SHALL leave it unbounded. A run at its
wall time SHALL end as one at its enqueuer's timeout: the run and every
process it started stopped, exit 124, the ticket `timed_out`.

#### Scenario: a busy run ends at its wall time {#testing/FR-9163/S1}
- **GIVEN** `heavy: [wall_s: 3]` and a run that loops on the CPU, with run B queued behind it
- **WHEN** the run is admitted
- **THEN** `wait` on it exits 124 with `the run's timeout passed`, its ticket holds `timeout_ms` 3000 and `timed_out`, and B starts

#### Scenario: an enqueuer's timeout wins, and nil turns the wall off {#testing/FR-9163/S2}
- **GIVEN** no `wall_s`, then `wall_s: nil`
- **WHEN** a run is enqueued with `--timeout 2`, one without, and one under `nil`
- **THEN** their tickets hold `timeout_ms` 120000, 14400000 and none

### Requirement: `testing/FR-1402` - an advisory the base already holds does not fail a lane

At the commit gate, at the hand-back and at a lane's prepush, `deps.audit`
SHALL report an advisory or retirement whose lock row the diff against the
base's merge base neither adds nor changes, and which the base's lock also
holds, as a base finding naming the package, the lock and the advisory,
and SHALL NOT fail on it. It SHALL record each base finding once per base
commit as an event `deps_base_finding`. A finding on a lock row the diff
adds or changes SHALL fail as before, and the run that lands on the base
SHALL fail on every finding.

#### Scenario: an advisory published after the lane began {#testing/FR-1402/S1}
- **GIVEN** a base whose `mix.lock` locks `idna` at a version an advisory names, and a lane whose diff changes no lockfile
- **WHEN** the lane's commit gate runs `deps.audit`
- **THEN** the step passes, prints one base finding naming `idna`, the lock and the advisory, and records one `deps_base_finding` event

#### Scenario: a lane that locks the vulnerable version fails {#testing/FR-1402/S2}
- **GIVEN** a base with no advisory, and a lane whose diff changes the `idna` row of `mix.lock` to a version an advisory names
- **WHEN** the lane's commit gate runs `deps.audit`
- **THEN** the step fails naming `idna` and the advisory

### Requirement: `testing/FR-1437` - Gatehouse reads the host's seats file
`Gatehouse.HeavyRun.Remote.seats/1` SHALL add the seats the host seats file
(`GATEHOUSE_HEAVY_SEATS`, default `/etc/lagrange/heavy-seats.exs`) names for
the checkout's repository, by the basename of its main checkout (for a
linked worktree, the directory that holds its common `.git`), to the seats of
`.gatehouse.exs`; a seat named in both is taken from `.gatehouse.exs`. A
missing or unreadable file adds none. `GATEHOUSE_LOCAL_ONLY=1` still gives
none.

#### Scenario: a host file adds a check host {#testing/FR-1437/S1}
- **GIVEN** a checkout `lagrange` with the handback seat `dev1`, and a seats file naming `check` for `lagrange` and `other` for `resher`
- **WHEN** its seats are read
- **THEN** they are `dev1` and `check`

#### Scenario: a linked worktree takes its main checkout's seats {#testing/FR-1437/S2}
- **GIVEN** the seats file of S1 and a worktree `slot-3` whose `.git` file points into `lagrange/.git/worktrees/slot-3`
- **WHEN** its seats are read
- **THEN** they hold `check`

### Requirement: `testing/FR-1438` - a seat with no duration is estimated
When a remote seat answered and has no duration for the run's kind,
`Gatehouse.HeavyRun.Route.decide/4` SHALL take the local seat's duration
for it; with no duration anywhere the local seat wins as before.

#### Scenario: a busy local seat sends the run to a new seat {#testing/FR-1438/S1}
- **GIVEN** a local seat with a 600 s precommit and two precommits queued ahead, and a remote seat with none held and no durations
- **WHEN** a precommit is decided
- **THEN** it goes to the remote seat

### Requirement: `testing/FR-1117` - a read-only gate step runs beside the build writers

A `reads` step of `mix precommit` and `mix prepush` SHALL wait for `compile` and the `alone` steps and SHALL NOT wait for a `writes` step. For that to hold, no step other than an `alone` step SHALL change the Mix project or the working directory of the gate's VM, directly or through a Mix task that loads dependencies; a step that must do so SHALL run `mix` as an OS subprocess. The gate SHALL sample both while it runs, outside the `alone` steps, and SHALL fail naming the states it saw when either moves. This replaces the clause of `testing/FR-1116` that makes a `reads` step wait for the `writes` steps.

#### Scenario: a project entered in process is seen by a reader and by the guard {#testing/FR-1117/S1}
- **GIVEN** a process that enters another Mix project in process and a reader of `Mix.Project.config()` and `File.cwd!/0`
- **WHEN** both run with the guard sampling
- **THEN** the reader sees a second project and directory, and the guard returns that state

#### Scenario: an alone step may move the project {#testing/FR-1117/S2}
- **GIVEN** a step run as an `alone` step that enters another Mix project
- **WHEN** the guard stops
- **THEN** it returns no state, and `layers` is classed `alone`

### Requirement: `testing/FR-9184` - a fallback seat takes a gate only when no other seat has room

A check row of the fleet file with `fallback: true` SHALL come last among a
loop host's derived check hosts and seats, and its entry in the seats file
SHALL carry `fallback: true`. The route of a run SHALL take a fallback seat
only when no other remote seat has room, and its line SHALL then end with
`(fallback: no other seat has room)`. A loop gate that a seat refused SHALL be
sent once to a fallback seat of the repository before it runs on this host.
Every gate run claimed on a fallback seat SHALL carry `--fallback`, so that
seat admits it only while its CPU busy share, steal counted, is under its
ceiling (`coding-loop/FR-1919`) and runs it under its CPU quota
(`testing/FR-9162`).

#### Scenario: the primary over its ceiling {#testing/FR-9184/S1}
- **GIVEN** a primary seat at load 173 over its ceiling 96 and a fallback seat at load 4 under its ceiling 24
- **WHEN** a precommit is routed
- **THEN** the fallback seat takes it and the line ends with `(fallback: no other seat has room)`

#### Scenario: a primary with room keeps the run {#testing/FR-9184/S2}
- **GIVEN** a primary seat under its ceiling with fewer free cores than a fallback seat
- **WHEN** a precommit is routed
- **THEN** the primary seat takes it

#### Scenario: no seat with room {#testing/FR-9184/S3}
- **GIVEN** a primary and a fallback seat each over its ceiling
- **WHEN** a precommit is routed
- **THEN** it runs here with `(overflow: no seat has room)`

#### Scenario: the fleet marks the fallback row {#testing/FR-9184/S4}
- **GIVEN** a fleet whose fallback check row is listed before the other check row of a loop host's product
- **WHEN** the loop host's values are derived
- **THEN** the fallback row is the last seat and check host, and only it carries `fallback: true`

### Requirement: `testing/FR-12195` - worktrees share one deps/ per lock and one dependency build per lock and env

The cache of a `mix.lock` SHALL be
`<GATEHOUSE_DEPS_CACHE>/<the first 16 hex digits of the sha256 of mix.lock>`
(default root `<_loop>/deps-cache` beside the loop directory the worktree
sits in, its directories set-group-ID and writable by the pool group, never
under a home directory; a worktree outside a loop shares nothing), read-only
and readable by every account, made once per lock
under a `flock(1)` of `<cache>.lock` into a scratch directory renamed into
place, from a `deps/` of the same lock that holds nothing the lock does not
lock. A worktree's `deps/` SHALL be its own directory, a copy of the cache
(copy-on-write where the disk allows) writable by its owner and group in
the group of its parent, never a link, so a path dependency inside `deps/`
resolves inside the worktree; `deps.get` SHALL run only when the cache is
absent. The files of each dependency app of a
worktree's `_build/ENV/lib` SHALL be hard links into the build cache of
(lock, env, account, Elixir, OTP), read-only, with the app's `.mix/`
manifests copied; a path dependency inside a dependency's tree and the
project's own apps SHALL be copied. A `deps/` that is a link SHALL become
the worktree's own copy before anything writes it; the cache SHALL never be
written. `gc` SHALL drop a cache no registered worktree holds a copy of,
with its build caches, and keep a held one.

#### Scenario: worktrees of one lock copy one cache made once {#testing/FR-12195/S1}
- **GIVEN** a checkout holding `deps/` of its lock and six worktrees of the same lock
- **WHEN** the six take it at once
- **THEN** each `deps/` is a writable directory of its own copied from the one cache named by the lock's hash, a write to the cache is refused, no scratch directory is left, and a worktree of another lock gets another cache

#### Scenario: a deps/ the lock does not account for is not shared {#testing/FR-12195/S2}
- **GIVEN** a `deps/` holding a dependency `mix.lock` does not lock
- **WHEN** it is offered to the cache
- **THEN** no cache is made, the `deps/` stays the worktree's directory, and a worktree asking only for an existing cache gets none

#### Scenario: a linked deps/ becomes a copy of its own {#testing/FR-12195/S3}
- **GIVEN** a worktree whose `deps/` is a link to a cache
- **WHEN** it takes its own `deps/`
- **THEN** its `deps/` is a writable directory and a write there leaves the cache as it was

#### Scenario: gc drops only a cache no worktree holds {#testing/FR-12195/S4}
- **GIVEN** two caches, one held by a worktree and one whose worktree is gone
- **WHEN** `gc` runs twice
- **THEN** the first run drops the cache no worktree holds only and the second drops nothing

#### Scenario: a new worktree copies only the project's apps {#testing/FR-12195/S5}
- **GIVEN** a checkout whose `_build/test/lib` holds two dependency apps and one project app
- **WHEN** a worktree of the same lock is cloned from it
- **THEN** its `deps/` is a copy of the cache, the dependency apps' files are the build cache's inodes with their own `.mix/`, and the project app is a copy of its own

#### Scenario: a slot's path dependencies inside deps/ compile {#testing/FR-12195/S6}
- **GIVEN** a seed under a `_loop` directory whose `deps/lagrange/packages/lagrange_resource` names `../../packages/lagrange_test_kit` and a product that names both under `deps/lagrange/packages`, with no `GATEHOUSE_DEPS_CACHE`
- **WHEN** a slot takes the cache of its lock and Mix compiles it
- **THEN** the cache sits in `<_loop>/deps-cache`, set-group-ID and group-writable, its files readable by every account, the slot's `deps/` is a writable directory of its own, and the compile passes with no diverged path dependency

### Requirement: `testing/FR-1363` - the kernel packages compile once and the starter runs beside the suites

In Lagrange's push gate, the step that runs the boundary compiler SHALL compile each kernel package that must compile alone with warnings as errors and SHALL report a warning there as that package failing to compile alone, so no other step compiles those packages again. The starter product check SHALL be its own step that runs after the boundary step and beside the suites, which SHALL NOT wait for it, and a red starter check SHALL fail the gate.

#### Scenario: the suites start before the starter ends {#testing/FR-1363/S1}
- **GIVEN** the push gate's steps with a starter step that is held until released
- **WHEN** the gate runs
- **THEN** the suites start while the starter is held, and the gate ends only after the starter is released

#### Scenario: a kernel warning fails the boundary step by name {#testing/FR-1363/S2}
- **GIVEN** a fixture kernel package whose module compiles with one warning and no boundary finding
- **WHEN** the boundary step runs
- **THEN** it fails naming that package as not compiling alone and the warning, and no other step compiled that package

#### Scenario: a red starter fails the gate {#testing/FR-1363/S3}
- **GIVEN** the gate of S1 whose starter step fails
- **WHEN** the gate runs
- **THEN** the suites run to their end, the summary names `starter` with its fix, and the gate exits non-zero

#### Scenario: no compile-alone step in the push list {#testing/FR-1363/S4}
- **GIVEN** the push gate's step list
- **WHEN** it is read
- **THEN** it holds a `starter` step and no `packages compile alone` step, and neither is among the suites step's needs

### Requirement: `testing/FR-1426` - the gettext step reports each package to the build registry

In Lagrange's push gate, the `gettext` step SHALL report each package it checks to the build registry of `testing/FR-1124` as it finishes that package, and each package it skips on its hash as done when it starts, and the suites step SHALL NOT wait for the whole `gettext` step: a lane SHALL wait only for the packages its directory reads.

#### Scenario: a lane starts once its package's catalogues are checked {#testing/FR-1426/S1}
- **GIVEN** a push gate whose `gettext` step checks package `a` and then package `b`, held until released, and a lane in package `a`
- **WHEN** the gate runs
- **THEN** the lane of `a` starts while the check of `b` is held, and `gettext` is not among the suites step's needs

#### Scenario: a stale catalogue holds its own package's lanes {#testing/FR-1426/S2}
- **GIVEN** the gate of S1 whose check of `b` finds a stale catalogue, and a lane in each package
- **WHEN** the gate runs
- **THEN** the lane of `a` runs, the lane of `b` does not start, and the gate fails naming `b`'s stale catalogue

#### Scenario: a package skipped on its hash does not wait {#testing/FR-1426/S3}
- **GIVEN** the gate of S1 where the project hash of `a` holds a pass and the check of `b` is held
- **WHEN** the gate runs
- **THEN** the lane of `a` starts before the check of `b` is released, and `a` is not checked

### Requirement: `testing/FR-1113` - a precommit the tree already passed is not run again on commit

A green `mix precommit` SHALL append a `precommit` verdict, `status` `ok`, to
the verdict record of `testing/FR-1033`, keyed by the hash of the working tree
it checked (`Gatehouse.Gates.tree_hash/1`), and SHALL append none when the
run fails or when the working tree is not that tree after the run. After a
commit, the commit gate SHALL treat the tree of the commit as passed, print
`precommit: passed on tree <short>` and start no run, when the record holds a
green `precommit` verdict on that tree and no tracked file differs from the
index; in every other case it SHALL run precommit as it does without a verdict.
`mix precommit` itself SHALL do the same before running a step: when the
record holds a green `precommit` verdict on the current working-tree hash and
neither `--all` nor `--base` is given, it SHALL print
`precommit: passed on tree <short>, nothing to rerun`, run no step and exit 0;
with a red verdict, no verdict, `--all` or `--base` it SHALL run.

#### Scenario: the same tree skips {#testing/FR-1113/S1}
- **GIVEN** a green `mix precommit` recorded on the staged tree
- **WHEN** that tree is committed and the commit gate's PostToolUse hook runs
- **THEN** it prints `precommit: passed on tree <short>` and starts no precommit run

#### Scenario: an extra staged edit reruns {#testing/FR-1113/S2}
- **GIVEN** a green `mix precommit` recorded on a tree, and a further file staged after it
- **WHEN** the commit is made and the hook runs
- **THEN** the commit's tree has no verdict and precommit runs

#### Scenario: an unstaged tracked edit reruns {#testing/FR-1113/S3}
- **GIVEN** a green `mix precommit` recorded on the staged tree, and a tracked file edited without staging
- **WHEN** the staged tree is committed and the hook runs
- **THEN** it prints no `passed on tree` line and precommit runs

#### Scenario: a failed precommit records nothing {#testing/FR-1113/S4}
- **WHEN** `mix precommit` fails a step, or a step changes the working tree
- **THEN** the verdict record holds no row for the tree

#### Scenario: precommit returns early on a passed tree {#testing/FR-1113/S5}
- **GIVEN** a green `mix precommit` recorded on the working tree
- **WHEN** `mix precommit` runs again on the same tree, with no `--all`
- **THEN** it prints `precommit: passed on tree <short>, nothing to rerun`, runs no step and exits 0, while `--all` or a red verdict on the tree runs every step

### Requirement: `testing/FR-1508` - the lane table bounds the machine-global items

A test step SHALL cut each rank's machine-global files of the serial lane by recorded duration into at most the table's `machine_global_partitions/0` items, or at most two items when the table exports no such function, and SHALL run at most that many machine-global items at once, the longest first. Each item SHALL keep its own name in the prediction record, so a prediction miss names it.

#### Scenario: a table of four cuts a rank into four items {#testing/FR-1508/S1}
- **GIVEN** a table whose `machine_global_partitions/0` returns 4 and one rank of machine-global files recorded at 700, 700, 700, 700, 100 and 80 s
- **WHEN** the step's items are built
- **THEN** the rank has four machine-global items and none is predicted above 800 s

#### Scenario: no more items run at once than the table holds {#testing/FR-1508/S2}
- **GIVEN** a table returning 2 and machine-global items in three ranks
- **WHEN** the step runs
- **THEN** at no tick do more than two machine-global items run, and a waiting machine-global item starts when one ends

#### Scenario: a table that exports nothing keeps two {#testing/FR-1508/S3}
- **GIVEN** a table without `machine_global_partitions/0` and one rank of six machine-global files
- **WHEN** the step's items are built
- **THEN** the rank has at most two machine-global items

### Requirement: `testing/FR-1360` - the long poles of a step start first

A test step's queue SHALL start every item whose predicted time is at least the long-pole share of the step's predicted wall time (the larger of the predicted total over the lane cap and the longest item) before every other item except items of rank 0, the long poles longest first and the rest in the order of `testing/FR-1243`. The share SHALL be the `long_pole:` test setting, one half when unset, and a share of 0 SHALL keep the order of `testing/FR-1243` unchanged. The step's start line SHALL name each item it moved ahead with its predicted time. When two steps share one slot pool, a free slot SHALL go to the waiting item with the longest prediction across both steps, the same long-pole rule applied to their joined queues.

#### Scenario: a far long pole starts before near short items {#testing/FR-1360/S1}
- **GIVEN** items of rank 1 (60 s), rank 2 (90 s) and rank `:last` (400 s), a lane cap of 2 and no `long_pole:` setting
- **WHEN** the queue is ordered
- **THEN** the 400 s item is first, then the rank 1 and rank 2 items

#### Scenario: a rank-0 item still starts first {#testing/FR-1360/S2}
- **GIVEN** a rank 0 item of 20 s, a rank `:last` item of 400 s and a rank 1 item of 50 s
- **WHEN** the queue is ordered
- **THEN** the order is the rank 0 item, the 400 s item, the rank 1 item

#### Scenario: items under the share keep the rank order {#testing/FR-1360/S3}
- **GIVEN** a predicted total of 1600 s on 4 lanes (a wall of 400 s), items of 150 s at rank `:last` and 100 s at rank 1
- **WHEN** the queue is ordered
- **THEN** the 100 s item precedes the 150 s item and the start line names no pole

#### Scenario: several long poles go longest first {#testing/FR-1360/S4}
- **GIVEN** a predicted wall of 400 s and long poles of 250 s at rank 2 and 380 s at rank `:last`
- **WHEN** the queue is ordered
- **THEN** the 380 s item precedes the 250 s item, and both precede every other item but rank 0

#### Scenario: the setting turns it off and the start line names the poles {#testing/FR-1360/S5}
- **GIVEN** the items of S1, once with `long_pole: 0` and once unset
- **WHEN** each step starts
- **THEN** with `long_pole: 0` the order is that of `testing/FR-1243` and the start line names no pole; unset, the start line names the 400 s item and its predicted time

#### Scenario: two steps on one slot pool start the longer item first {#testing/FR-1360/S6}
- **GIVEN** two steps sharing a pool of 2 slots, the first with ten items of 60 s, the second with one item of 1400 s
- **WHEN** both steps start together
- **THEN** the 1400 s item holds a slot from the first admission

### Requirement: `testing/FR-12193` - the task check compiles nothing on a built checkout

`mix gatehouse.openspec.task`, through the alias `Gatehouse.StepAlias` gives a project, SHALL load the build in place with no dependency check and no compile, and run the task; only when the task is not built SHALL it compile the dependencies first, with that output on standard error, as `testing/FR-9166` does for the commit guards.

#### Scenario: a task check on a built checkout compiles nothing {#testing/FR-12193/S1}
- **GIVEN** a project whose build holds `gatehouse_openspec`, and a source file changed since
- **WHEN** `mix gatehouse.openspec.task CHANGE ID` runs
- **THEN** it prints the task, no file of the build changes and no `Compiling` line is written

### Requirement: `testing/FR-1233` - a pass is imported by tree, with no checkout

`mix gatehouse.passed.import GATE COMMIT REMOTE` SHALL record the remote
pass for COMMIT when the remote row's tree equals the tree of COMMIT as git
stores it, whatever the caller's checkout holds, and SHALL refuse, naming
both trees, when they differ. It SHALL refuse a COMMIT the repository does
not hold.

#### Scenario: a dirty checkout on another branch {#testing/FR-1233/S1}
- **GIVEN** a checkout on branch X with uncommitted edits, and a remote pass row for commit C whose tree equals C's tree
- **WHEN** the import runs for C
- **THEN** the pass for C is recorded and the checkout is unchanged

#### Scenario: a tree that differs {#testing/FR-1233/S2}
- **GIVEN** a remote pass row whose tree differs from C's tree
- **WHEN** the import runs for C
- **THEN** it refuses naming both trees and records nothing

### Requirement: `testing/FR-2076` - the lane pool's load hold ends after a bound

While at least one lane runs, the lane pool SHALL hold a further lane for the
seat's load (`testing/FR-1420`) for at most `load_hold` milliseconds (default
300 000), counted from the first admission the load held. Past that, the load
SHALL NOT hold the next admission, the pool's other limits still apply, and
the run SHALL print `lanes: REASON held a lane S s; starting it`. Each such
admission, and each reading under the ceiling, SHALL restart the count.

#### Scenario: a lane held past the bound starts, the next waits again {#testing/FR-2076/S1}
- **GIVEN** a pool of four lanes, a five-minute load of 25 over a ceiling of 24, a `load_hold` of 300 000 ms and one lane running
- **WHEN** a second and a third lane ask, and the clock passes 300 000 ms after the first held admission
- **THEN** the second lane starts, the third waits until another 300 000 ms pass

#### Scenario: a fall under the ceiling restarts the count {#testing/FR-2076/S2}
- **GIVEN** the pool of S1 holding a second lane for 200 000 ms
- **WHEN** the load reads under the ceiling and the second lane starts, then the load rises again and a third lane asks
- **THEN** the third lane waits a full 300 000 ms

### Requirement: `testing/FR-1422` - an overload rerun of the suites step reruns only what load can change

When a gate's suites step ends failed at or over its seat's ceiling and any of its failed tests failed alone (`testing/FR-1006`), the step SHALL be failed at once without the rerun of `testing/FR-1349` and without a wait for a seat, and its report SHALL name each test that failed alone and that the step was not rerun because of them. Otherwise the rerun of `testing/FR-1349` SHALL run only the test files the first run did not pass, the files of its failed items and of the items it did not start, on the same tree, and SHALL report those files with its outcome. A step whose rerun, taken as long as its first run, cannot end before the rerun time `GATEHOUSE_RERUNS_UNTIL` (`deployment/FR-1679`) SHALL NOT be rerun: it SHALL stay failed with a line saying it was not rerun and why, so the gate ends on the step's red and not on its wall stop.

#### Scenario: a red proven alone is not rerun {#testing/FR-1422/S1}
- **GIVEN** a prepush whose suites step fails at a highest load of 52 against ceiling 21, with one test that failed alone, and a remote seat at load 6 against 24
- **WHEN** the step ends
- **THEN** no rerun or wait starts, no ssh call names the suites step, no `step_overload` event is written, and the step is failed with a line naming the test, that it failed alone and that the step was not rerun

#### Scenario: a timed-out item reruns alone {#testing/FR-1422/S2}
- **GIVEN** a prepush whose suites step ran 12 items over 40 test files and failed at a highest load of 52 against ceiling 21 because one item of 3 files timed out, with no test that failed alone
- **WHEN** the step ends
- **THEN** the rerun runs those 3 files and no other, passes, and the step is reported `ENVIRONMENT (overload)` naming the 3 files

#### Scenario: a red rerun names what it ran {#testing/FR-1422/S3}
- **GIVEN** the prepush of S2 whose rerun fails again
- **WHEN** the rerun ends
- **THEN** the step is failed with both outputs and the 3 files the rerun ran, and the gate fails

#### Scenario: a rerun that cannot end before the rerun time is not started {#testing/FR-1422/S4}
- **GIVEN** a precommit whose `precommit` step failed after 2857 s at load 26.98 against ceiling 24, with `GATEHOUSE_RERUNS_UNTIL` 143 s ahead
- **WHEN** the step ends
- **THEN** no rerun starts, and the step is failed with its own message and a line that a rerun of 2857 s cannot end before the rerun time

### Requirement: `testing/FR-1115` - a push gate runs the steps its suites do not read beside the suites

In a push gate, the step that runs the test suites SHALL start as soon as `compile` and the steps that write the build the suites read have passed, and SHALL NOT wait for any other step. Every step that is not the suites and reads nothing they write SHALL run while the suites run. A step the suites wait for SHALL be named in that step's `Needs` cell of the gate table, and `mix gates.check` SHALL accept those edges. A step that starts a build or a script and takes no machine slot of its own SHALL hold a lane slot and a machine seat while it runs, so on a machine with one slot it runs in sequence with the lanes and the other held steps. The summary, its step order, the exit code and the pass record in `_build/prepush.passed` SHALL be those of a run where every step ran in list order. A step that fails beside the suites SHALL fail the gate and be reported with its fix after the suites finish. This amends `testing/FR-939` only for the step that runs the suites.

#### Scenario: independent steps overlap the suites {#testing/FR-1115/S1}
- **GIVEN** a gate whose suites step needs only `compile`, and two static steps that each sleep
- **WHEN** the gate runs
- **THEN** each static step starts after the suites start and before they end, and the step that waits for the suites starts after they end

#### Scenario: a declared edge keeps its order {#testing/FR-1115/S2}
- **GIVEN** the gate of S1 with the suites step also needing one static step
- **WHEN** the gate runs
- **THEN** that static step ends before the suites start, and the other static step still overlaps them

#### Scenario: one slot runs held steps in sequence {#testing/FR-1115/S3}
- **GIVEN** two steps that hold a slot and one that does not, all ready together, and one lane slot or one machine seat
- **WHEN** the gate runs
- **THEN** the two held steps do not overlap and the third overlaps the first; with four seats and four lane slots all three overlap

#### Scenario: a failing step beside the suites {#testing/FR-1115/S4}
- **GIVEN** the gate of S1 where one static step fails
- **WHEN** the gate runs
- **THEN** the suites still run to the end, the summary names the failed step with its fix, the step that waits for all static steps is skipped naming it, and the report raises

### Requirement: `testing/FR-1116` - a gate runs its read-only static steps side by side

Every static step of `mix precommit` and `mix prepush` SHALL have one class in a single table: `reads` (reads sources or the root build and writes nothing shared), `writes` (writes a build, `deps` or a shared file) or `alone` (changes the working directory, environment or Mix project stack of the gate's VM). A `reads` step SHALL start as soon as `compile`, the `alone` steps and the `writes` steps have finished and SHALL NOT wait for another `reads` step, since a writer may change the Mix project stack or the build a reader loads. A `writes` step SHALL keep its place in the chain. An `alone` step SHALL run right after `compile`, before any other static step starts. A static step with no class, or a class naming no step, SHALL fail a test. The report, its step order, the exit code and the pass record in `_build/prepush.passed` SHALL be those of a run where every step ran in list order. This refines `testing/FR-1115`, which already lets the steps its suites do not read run beside them.

#### Scenario: every static step has a class {#testing/FR-1116/S1}
- **GIVEN** the static steps of `precommit` and `prepush`
- **WHEN** the class table is compared with them
- **THEN** each step has one class and each class names a step

#### Scenario: read-only steps start together {#testing/FR-1116/S2}
- **GIVEN** a gate whose read-only steps each wait to be released
- **WHEN** the gate runs
- **THEN** every read-only step has started before any is released, each started after `compile`, the `alone` steps and every writer ended, and the writers end in list order

### Requirement: `testing/FR-1328` - a lane that will not start does not wait for a slot

Once the stop of `testing/FR-1073` is set, the lane runner SHALL withdraw every lane that waits for admission from the slot pool, SHALL report each as `not_started` within 1 s, and SHALL let no lane take a slot after the stop is set. A lane whose predecessor ends after the stop SHALL ask for no slot. The set of lanes held back, the order lanes start in and what the run reports for them SHALL be those of `testing/FR-1073`, and `GATEHOUSE_KEEP_GOING=1` SHALL leave every lane waiting for its slot as before. Lanes of another run in the same pool SHALL keep their places.

#### Scenario: queued lanes report at once {#testing/FR-1328/S1}
- **GIVEN** a slot pool whose settle window is 30 s, one running lane that fails, and 60 more lanes queued behind it
- **WHEN** the running lane fails and sets the stop
- **THEN** each of the 60 lanes reports `not_started` within 1 s of the stop, none of them takes a slot, and the step names all 60 as not started

#### Scenario: a lane behind a predecessor asks for nothing {#testing/FR-1328/S2}
- **GIVEN** lane B that waits for lane A, its predecessor in one directory and rank, and a stop set while A runs
- **WHEN** A ends
- **THEN** B reports `not_started` at once and the pool never receives a take for B

#### Scenario: a take that arrives after the stop {#testing/FR-1328/S3}
- **GIVEN** a stop set before the last lane's take reaches the pool
- **WHEN** the run starts its plan
- **THEN** that lane also reports `not_started` within 1 s, and no lane of the run is left waiting in the pool

#### Scenario: keep-going still runs every lane {#testing/FR-1328/S4}
- **GIVEN** `GATEHOUSE_KEEP_GOING=1` and the run of S1
- **WHEN** the first lane fails
- **THEN** every queued lane waits for its slot and runs, and none reports `not_started`

#### Scenario: another run keeps its place {#testing/FR-1328/S5}
- **GIVEN** two runs in one slot pool, each with queued lanes, and a failure in the first
- **WHEN** the first run stops
- **THEN** only the first run's lanes leave the queue, and the second run's lanes are still queued in their order

### Requirement: `testing/FR-1329` - lanes held back by a red run compile no directory a second time

When the lane runner starts the lanes it held back on the same tree in the same run, it SHALL compile no lane directory again, and the first held-back lane SHALL start within 5 s of the rerun's start. A directory that the first pass compiled SHALL be compiled by no other step of the rerun. A failed compile in the first pass SHALL still start no lane, as `testing/FR-1229` requires.

#### Scenario: the rerun compiles nothing {#testing/FR-1329/S1}
- **GIVEN** a first pass that compiled lane directories A, B and C on one tree, failed a lane and held back lanes of A and B
- **WHEN** the held-back lanes run
- **THEN** no `mix compile` starts for A, B or C, and the first held-back lane starts within 5 s of the rerun's start

#### Scenario: a first-pass compile failure is final {#testing/FR-1329/S2}
- **GIVEN** the fixture of S1 with a compile error in directory C
- **WHEN** the lane runner runs it
- **THEN** no lane of C starts, the run fails naming C and its compiler output, and nothing is held back for a rerun

### Requirement: `testing/FR-1330` - lane directories with their own build compile side by side

The lane runner SHALL compile the lane directories of a run at the same time, up to `GATEHOUSE_COMPILE_JOBS` at once (4 when unset), SHALL compile directories that share one build path one after another, and SHALL start no lane until every compile has ended. A directory that fails to compile SHALL start none of the run's lanes, and the failure SHALL name every directory that failed with the compiler output of each, in the order of the lane table, whichever ended first. `testing/FR-1229` SHALL hold unchanged: each directory and build env compiles once.

#### Scenario: independent directories overlap {#testing/FR-1330/S1}
- **GIVEN** four lane directories with their own `_build`, each with a compile stub that takes 3 s
- **WHEN** the lane runner compiles them
- **THEN** the compiles end within 6 s in all, no more than 4 run at once, and no lane starts before the last has ended

#### Scenario: directories that share a build do not overlap {#testing/FR-1330/S2}
- **GIVEN** two lane directories whose builds are one `MIX_BUILD_PATH`, each with a 3 s compile stub
- **WHEN** the lane runner compiles them
- **THEN** one compile ends before the other starts

#### Scenario: the cap holds {#testing/FR-1330/S3}
- **GIVEN** six independent directories and `GATEHOUSE_COMPILE_JOBS=2`
- **WHEN** the lane runner compiles them
- **THEN** no more than 2 compiles run at once

#### Scenario: every failure is named, in table order {#testing/FR-1330/S4}
- **GIVEN** three directories where the third compile fails fast and the first fails slowly
- **WHEN** the lane runner compiles them
- **THEN** no lane starts, and the failure names the first and the third in that order with each one's compiler output

#### Scenario: one compile per directory {#testing/FR-1330/S5}
- **GIVEN** a lane table with two lanes in one directory and one build env
- **WHEN** the lane runner compiles
- **THEN** that directory compiles once

### Requirement: `testing/FR-1837` - a seat report reads the events store at most once

When `Gatehouse.HeavyRun.Seat.report/2` builds a report, it SHALL read the
events store at most once, and only when at least one kind it reports has
fewer green rows in the seat history than a duration needs
(`testing/FR-1346`). Every duration that falls back to the events store in
that report SHALL take its samples from that one read. The durations, their
`source` and their `samples` SHALL be the same as a separate read per kind
would give.

#### Scenario: several sparse kinds share one read {#testing/FR-1837/S1}
- **GIVEN** a seat history with one green row each for `step:affected`, `step:tree_guards` and `mix precommit`, and an events store with five passed `precommit` gate runs and five `ok` gate steps of each step, read through a counting reader
- **WHEN** the seat builds its report
- **THEN** the reader was called once, and each of the three kinds has the duration, `source` `gate_run` and `samples` that a read for that kind alone gives

#### Scenario: a seat whose history is full does not read the store {#testing/FR-1837/S2}
- **GIVEN** a seat history with three green rows for every kind it holds, and the counting reader of S1
- **WHEN** the seat builds its report
- **THEN** the reader was not called, and every duration has `source` `history`

### Requirement: `testing/FR-1444` - Gatehouse reads the user's seats file

When `GATEHOUSE_HEAVY_SEATS` is unset and `/etc/lagrange/heavy-seats.exs` does not exist, `Gatehouse.HeavyRun.Remote.seats/1` SHALL read the seats file `$XDG_CONFIG_HOME/lagrange/heavy-seats.exs`, else `~/.config/lagrange/heavy-seats.exs`, as it reads the host's file (`testing/FR-1437`). `GATEHOUSE_LOCAL_ONLY=1` still gives none.

#### Scenario: a workstation without a host file takes the user's seats {#testing/FR-1444/S1}
- **GIVEN** a checkout `lagrange` with the handback seat `dev1`, no `GATEHOUSE_HEAVY_SEATS`, no host file, and a user seats file naming `check` for `lagrange`
- **WHEN** its seats are read
- **THEN** they are `dev1` and `check`

### Requirement: `testing/FR-1445` - a tie between remote seats goes to the most free cores

When remote seats have the same lowest expected finish, `Gatehouse.HeavyRun.Route.decide/4` SHALL take the one whose report's `cpus` minus `load` is greatest; a seat with no `cpus` or `load` counts as none free. The local seat SHALL still win a tie with any remote seat.

#### Scenario: an idle check host beats a busy loop host listed first {#testing/FR-1445/S1}
- **GIVEN** a local seat with two precommits held, a remote `dev1` with 16 CPUs at load 12 and a remote `check` with 32 CPUs at load 1, both with no runs held and the same precommit duration, `dev1` listed first
- **WHEN** a precommit is decided
- **THEN** it goes to `check`

### Requirement: `testing/FR-9330` - one measured decision admits every start on a host

`Gatehouse.HeavyRun.Room.held/3` SHALL answer, for a start of kind `turn`,
`lane`, `gate` or `heavy`, nil or the reason it does not fit, in this order:
for a `gate` or `heavy` start CPU pressure `some avg60` at or over 20; idle vCPUs, the vCPUs times the
idle share of the `cpu` ticks between two readings with steal and IO wait
busy, under the kind's cores; for a `gate` or `heavy` start IO pressure
`full avg60` at or over 10, for a `lane` at or over 35 (`deployment/FR-9362`),
never for a `turn`, which writes no build; `MemAvailable` less the swap in
use and a 4096 MB reserve under the kind's MB. A reading that is missing SHALL hold nothing. `mix gatehouse.heavy room
--kind KIND` (default `turn`) and the heavy queue's local admission SHALL
ask it after the load ceiling.

#### Scenario: each pressed resource holds and names itself {#testing/FR-9330/S1}
- **GIVEN** a quiet reading, then CPU pressure 32.45, IO pressure 11.76, or 9000 MB available with 6400 MB of swap in use
- **WHEN** `held/3` is asked
- **THEN** the quiet reading answers nil and each other names its resource and bound for a `gate` start; IO pressure 44.03 holds no turn, and CPU pressure 27.02 holds none while a core is idle

#### Scenario: steal counts as busy {#testing/FR-9330/S2}
- **GIVEN** the two `/proc/stat` lines read on 178, 21.8% of the ticks stolen
- **WHEN** a heavy start asks on 32 vCPUs
- **THEN** it is held with `5.3 idle cores of 32`, and a turn on 64 vCPUs is not

#### Scenario: room holds on IO pressure under the load ceiling {#testing/FR-9330/S3}
- **GIVEN** a load under the ceiling and a `GATEHOUSE_PROC` whose IO pressure `full avg60` is 11.76
- **WHEN** `mix gatehouse.heavy room --kind gate` runs
- **THEN** it prints `held: io pressure 11.76 at or over 10.0 (full avg60)` and exits 75

### Requirement: `testing/FR-9331` - starts wait in one host-wide room ranked by value

A start that does not fit SHALL wait in the host's waiting room, never fail.
The room SHALL admit the best-ranked live waiter first, first come among
equals: class 0 a landing or a fix of a red main or a broken loop, 1 a
change another open change waits on, 2 product work by its roadmap
`priority`, 3 the rest. A deferred or held change SHALL take no place. A
waiter whose process is gone SHALL hold nothing. Running work SHALL never be
stopped or reniced.

#### Scenario: a better-ranked waiter goes first {#testing/FR-9331/S1}
- **GIVEN** a live class 1 waiter
- **WHEN** a class 2 start and a class 0 start ask
- **THEN** the class 2 start is held `behind` it and the class 0 start is not

#### Scenario: a waiter is let in once the better one left {#testing/FR-9331/S2}
- **GIVEN** a live class 0 waiter that leaves after one pause
- **WHEN** a class 2 lane waits on a quiet host
- **THEN** it is told it waits behind the class 0 waiter, then admitted, and its file is gone

### Requirement: `testing/FR-9332` - a new lane waits its turn in the room

`mix gatehouse.lane.new` SHALL wait in the room as a `lane` start, ranked by
its `--change`, before it creates the worktree and its first compile.

#### Scenario: a lane on a pressed host waits {#testing/FR-9332/S1}
- **GIVEN** the task's source
- **WHEN** it is read
- **THEN** `Gatehouse.HeavyRun.Room.wait("lane", ...)` runs before `LaneNew.create`

### Requirement: `testing/FR-1478` - a heavy run's schedulers and test lanes follow its share of the host's budget

Every gate run that a seat admits as heavy or light SHALL run on its
share of the host. This SHALL hold whether the run starts through
`lagrange-lane-gate`, `lagrange-prepush` or the heavy queue's start.

The run's seats SHALL be, in this order:
- `GATEHOUSE_SEATS` when it is set.
- Else, when the host profile gives a lane gate core budget, the budget's
  cores divided by the run's weight (heavy or light), rounded down and at
  least 1.
- Else, for a heavy run, `GATEHOUSE_HEAVY_RUNS` when it is above 1.
- Else 1.

The run's share N SHALL be the seat's CPUs divided by those seats, rounded
down and at least 2, as `testing/FR-1284` divides them.

The starter SHALL put `+S N:N` in the `ERL_AFLAGS` of the gate's own VM
and SHALL pass the seats on to it, so every child VM gets the same N. An
operator's `+S` and the off switch of `testing/FR-1284` SHALL keep working
as they do now.

The gate SHALL plan its test lanes, its cases per lane and every other
count it bases on the online schedulers from N, never from the host's
CPUs.

#### Scenario: three heavy prepushes on a 32-core host with a 40-core budget {#testing/FR-1478/S1}
- **GIVEN** a seat with 32 CPUs, a lane gate core budget of 40, heavy weight 13 and light weight 4, and no `GATEHOUSE_SEATS`
- **WHEN** `lagrange-prepush` starts a heavy prepush, and the lane gate starts a light run
- **THEN** the prepush's gate VM and each of its test VMs carry `+S 10:10` (seats 3), and the light run's carry `+S 3:3` (seats 10)

#### Scenario: no budget falls back to the heavy seats {#testing/FR-1478/S2}
- **GIVEN** a seat with 32 CPUs, no lane gate core budget, `GATEHOUSE_HEAVY_RUNS=3` and no `GATEHOUSE_SEATS`
- **WHEN** the heavy queue starts a heavy run
- **THEN** its gate VM and test VMs carry `+S 10:10`, and with `GATEHOUSE_SEATS=4` set as well they carry `+S 8:8`

#### Scenario: the test lanes are planned for the share {#testing/FR-1478/S3}
- **GIVEN** the heavy prepush of S1 and an affected step of 40 test files on an idle seat
- **WHEN** the step plans its lanes
- **THEN** its budget line names 10 CPUs, and its lanes at once times its `--max-cases` are at most the case total the budget plans for 10 schedulers, not the one for 32

### Requirement: `testing/FR-1479` - a red of timeouts alone under load over the budget reruns once and is marked load-red

A gate step can end failed, not blocked, with all of these true:
- Every failure in its output is a timeout: an `ExUnit.TimeoutError`, an
  exit with reason `:timeout`, or the step's own time limit.
- The highest load sampled during the step (`testing/FR-1349`) was over the
  host's core budget, or over the seat's CPUs when the host has no budget.
- `testing/FR-1349` did not already rerun the step.

Such a step SHALL run once more, alone, in the way `testing/FR-1349` reruns
a step: the same command, the same tree and the same choice of seat, with
no other heavy run admitted on that seat while it runs.

When the rerun passes:
- The step SHALL be reported `ENVIRONMENT (load-red)` with the load, the
  budget, the timeout count and the seconds of both runs.
- A `step_load_red` event SHALL be written.
- The step SHALL NOT fail the gate.

When the rerun fails with any failure that is not a timeout, the step SHALL
be failed with both outputs.

When the rerun fails with timeouts alone again:
- The gate SHALL fail with the verdict `load-red`, naming both loads.
- The loop SHALL NOT start a fix turn for that verdict, and SHALL NOT count
  it as the lane's red.
- The loop SHALL queue the prepush once more after the host's load is under
  its budget.

A step SHALL rerun at most once per gate run, counting both this rerun and
the one of `testing/FR-1349`. A step that has any failure other than a
timeout SHALL NOT rerun under this requirement.

#### Scenario: a timeouts-only red under load reruns green {#testing/FR-1479/S1}
- **GIVEN** a prepush on a seat with a core budget of 40 and a ceiling of 48, whose `affected` step fails with 7 failures, all `ExUnit.TimeoutError`, at a highest load of 44
- **WHEN** the step ends
- **THEN** it reruns once alone, passes, and is reported `ENVIRONMENT (load-red)` with load 44, budget 40 and 7 timeouts. A `step_load_red` event is written and the gate passes

#### Scenario: a timeouts-only red again is load-red and not charged to the diff {#testing/FR-1479/S2}
- **GIVEN** the step of S1 failing again on its rerun with timeouts alone
- **WHEN** the rerun ends
- **THEN** the gate fails with the verdict `load-red`, the loop starts no fix turn and counts no lane red, and the prepush is queued again once the load is under 40

#### Scenario: a mixed red or a calm red does not rerun {#testing/FR-1479/S3}
- **GIVEN** one step that fails with 4 timeouts and 1 assertion failure at a highest load of 44, and another that fails with timeouts alone at a highest load of 30
- **WHEN** each step ends
- **THEN** both are failed at once, no rerun starts, and neither is reported `load-red`

### Requirement: `testing/FR-9172` - a run reaches its test server through the server's Unix socket

On Linux a test server the test kit starts SHALL mount a host directory, `lagrange-test-pg/NAME` under `XDG_RUNTIME_DIR` (else the temporary directory), at `/var/run/postgresql`. A run SHALL connect through the socket that directory holds, and the run's URL SHALL name it in its `socket` parameter, which the kit's repo, role and template connections SHALL use. A server without that socket, or whose socket does not answer, SHALL be reached over its published TCP port, as before. Elsewhere no directory SHALL be mounted.

#### Scenario: the socket directory is mounted and named {#testing/FR-9172/S1}
- **GIVEN** a test server named `pg` on Linux
- **WHEN** its `docker run` arguments are built and a run URL carries `socket=PATH`
- **THEN** the arguments mount `lagrange-test-pg/pg` at `/var/run/postgresql`, and the URL's connection options hold `socket: PATH`

### Requirement: `testing/FR-1605` - an item whose files have no recorded time is not merged

When the queue is built, an item of which every test file has no recorded time (`Gatehouse.Tests.Prediction.fill/4` gave it a count times the per-test fallback) SHALL NOT be merged with another item (`testing/FR-1331`), whatever its predicted time, and SHALL stay as the cut made it. An item with at least one recorded file SHALL merge as `testing/FR-1331` says. The step report SHALL print the number of unrecorded items left unmerged when it is not zero.

#### Scenario: unrecorded items stay apart {#testing/FR-1605/S1}
- **GIVEN** directory D with nine items of 6 s whose files all have no record, and a floor of 60 s
- **WHEN** the queue is built
- **THEN** D yields nine items, each with its own files, and the report prints `9 unrecorded items left unmerged`

#### Scenario: recorded items still merge {#testing/FR-1605/S2}
- **GIVEN** directory D with three items of 6 s whose files all have a record, and a floor of 60 s
- **WHEN** the queue is built
- **THEN** D yields one item holding the three items' files, and the report prints no unrecorded line

#### Scenario: one recorded file makes an item mergeable {#testing/FR-1605/S3}
- **GIVEN** directory D with two items of 6 s, one whose files all lack a record and one with a single recorded file among unrecorded ones, and a floor of 60 s
- **WHEN** the queue is built
- **THEN** the first stays alone and the second is the only candidate, so D yields two items

### Requirement: `testing/FR-1606` - the per-test fallback time is a product setting

The time a test counts when the store holds no recorded test time SHALL be the `fallback_test_ms:` key of the project's `tests:` settings, an integer of at least 1, 100 when it is not set. `Gatehouse.Tests.Prediction.per_test/2` SHALL end in that value both when the directory has no recorded test and when the store has none. A value that is not a positive integer SHALL be refused when the settings are read.

#### Scenario: the setting replaces the constant {#testing/FR-1606/S1}
- **GIVEN** a store with no recorded test, `fallback_test_ms: 1500` and a file of four tests with no record
- **WHEN** its time is predicted
- **THEN** the file counts 6000 ms

#### Scenario: the default is today's value {#testing/FR-1606/S2}
- **GIVEN** a project that sets no `fallback_test_ms:`
- **WHEN** the settings are read and the same file is predicted
- **THEN** the setting is 100 and the file counts 400 ms

#### Scenario: a recorded median still wins {#testing/FR-1606/S3}
- **GIVEN** a store with recorded tests whose median is 40 ms and `fallback_test_ms: 1500`
- **WHEN** an unrecorded file of three tests is predicted
- **THEN** it counts 120 ms

#### Scenario: a bad value is refused {#testing/FR-1606/S4}
- **GIVEN** `fallback_test_ms: 0` and `fallback_test_ms: 1.5` in the project's `.gatehouse.exs`
- **WHEN** the settings are read
- **THEN** each raises a settings error naming the key

### Requirement: `testing/FR-9176` - a new lane reuses the cloned build

When `mix gatehouse.lane.new` clones a checkout's `_build/` into a lane
(`testing/FR-1109`), each cloned Elixir compile manifest SHALL name the
lane's directories wherever it names the checkout's, or the directory the
checkout's own project or a dependency under its `deps/` was compiled in,
with the manifest's modification time kept. A source that read a
compile-time config value naming such a directory SHALL be compiled again in
the lane, and when the lane's config files and `mix.lock` equal the
checkout's, the manifest SHALL record them as not changed, so that the
lane's first `mix compile` compiles only what differs from the checkout and
what read its directory.

#### Scenario: the lane compiles only what differs and what read the directory {#testing/FR-9176/S1}
- **GIVEN** a checkout built in test whose compile-time config names its directory and holds a regex
- **WHEN** a lane is made from it, or from a copy of it, and `mix compile` runs there after one source changed
- **THEN** only the changed source's module and the module that read the directory are compiled again, and that module returns the lane's directory

### Requirement: `testing/FR-1592` - a config data file or a test support module selects only its users

A changed file under `config/` that is not a `tests: [globals:]` entry SHALL select the test files whose closure names its path, and a changed module under `test/support` SHALL select the test files whose closure references it. A path built at run time SHALL select every test that reads a file under the same directory. A declared global SHALL keep selecting every test.

#### Scenario: a data file selects its reader {#testing/FR-1592/S1}
- **GIVEN** `config/rates.tsv` read by one test file, not a global, and 40 other test files
- **WHEN** `rates.tsv` changes
- **THEN** the selection is that one test file

#### Scenario: a support module selects its users {#testing/FR-1592/S2}
- **GIVEN** `test/support/fake_clock.ex` used by 3 test files
- **WHEN** it changes
- **THEN** the selection is those 3 files

#### Scenario: a declared global stays wide {#testing/FR-1592/S3}
- **GIVEN** `config/test.exs` listed in `globals`
- **WHEN** it changes
- **THEN** every test file is selected

#### Scenario: a run-time path widens to its directory {#testing/FR-1592/S4}
- **GIVEN** a test that reads `Path.join("config/data", name)`
- **WHEN** any file under `config/data` changes
- **THEN** that test is selected

### Requirement: `testing/FR-1593` - the lane gate runs named test files

`lagrange-lane-gate REPO files:PATH[,PATH...]` SHALL run the named test files as one focused run on a seat, after the prepare line and with no static step. It SHALL refuse a path outside the repository and a file that is not a test file, before taking a seat.

#### Scenario: named files run alone {#testing/FR-1593/S1}
- **GIVEN** a bundle and `files:test/a_test.exs,test/b_test.exs`
- **WHEN** the gate runs
- **THEN** the run line tests exactly those two files and no static step runs

#### Scenario: a bad path is refused {#testing/FR-1593/S2}
- **GIVEN** `files:../x_test.exs`
- **WHEN** the gate is started
- **THEN** it refuses before taking a seat

### Requirement: `testing/FR-1594` - a precommit's selection share is recorded and counted

A precommit's verdict record SHALL carry `selected: N/M` (selected over all test files), and the weekly delivery figures SHALL print the share of precommits with N equal to M.

#### Scenario: the record carries the share {#testing/FR-1594/S1}
- **GIVEN** a precommit that selects 3 of 501 test files
- **WHEN** the verdict is recorded
- **THEN** it carries `selected: 3/501`

#### Scenario: the week counts whole selections {#testing/FR-1594/S2}
- **GIVEN** 10 precommit records of a week, 4 with N equal to M
- **WHEN** the figures print
- **THEN** the share line reads 40%

### Requirement: `testing/FR-9162` - a focused run spills to the next check host

`lagrange-lane-run REPO GATE` SHALL read its check hosts, in order, from
`LANE_RUN_HOST`, the first the primary, and SHALL send each run to the
primary first. When the primary answers 75 before a seat took the run, or
does not answer (ssh's 255), the run SHALL go to each next host in order
with `--fallback`, which that host refuses with 75 while its CPU is at its
ceiling (`coding-loop/FR-1919`). The first host whose seat takes the run
SHALL stream its output here and its exit SHALL be this one's, a 75 after
a seat took the run included. When no host takes it, every host SHALL be
asked again, the primary first, every `LANE_RUN_POLL_S` until the wait
ends; then it SHALL exit with the primary's code of the last round. A
next host that answers any other exit before a seat took the run (a
lane-gate that does not know `--fallback` answers 2 with its usage line)
SHALL end the run at once with that exit and one line naming the host and
telling to converge it or drop it from the check hosts, and SHALL NOT be
asked again. A
lane-gate entry that admits a fallback claim SHALL run it under a
`CPUQuota` of `(LANE_GATE_FALLBACK_CPU_MAX_PCT - B) x nproc` percent, B the
host's CPU busy percent read at its start, at least 100. The loop role
SHALL write every check host of `lagrange_check_hosts` into
`LANE_RUN_HOST` and `lagrange_loop_fallback_cpu_max_pct` (85) into the
lane-gate settings.

#### Scenario: a busy primary spills the run {#testing/FR-9162/S1}
- **GIVEN** check hosts `seat other`, a primary that answers 75 and a second host whose seat ends the run with exit 3
- **WHEN** `lagrange-lane-run p GATE` runs
- **THEN** the second host is asked with `--fallback`, its output streams here, the run exits 3, a line names the spill, and no `mix` stub ran here

#### Scenario: a free primary is filled first {#testing/FR-9162/S2}
- **GIVEN** the hosts of S1 and a primary that takes the run
- **WHEN** it runs
- **THEN** the second host is never asked

#### Scenario: every host busy waits with the primary first {#testing/FR-9162/S3}
- **GIVEN** the hosts of S1, both busy for two rounds
- **WHEN** it runs with `--wait 1`
- **THEN** the hosts are asked `seat other seat other` and it exits 75 saying nothing ran here

#### Scenario: an admitted fallback run is held under the host bound {#testing/FR-9162/S4}
- **GIVEN** a check host at 79% CPU busy with `LANE_GATE_FALLBACK_CPU_MAX_PCT=85` and a run another host sends with `--fallback`
- **WHEN** the entry starts the run's unit
- **THEN** the unit gets `CPUQuota` of 6 x nproc percent, at least 100, and a run claimed without `--fallback` gets none

#### Scenario: the role writes every check host {#testing/FR-9162/S5}
- **GIVEN** check hosts `gate@178.0.0.1` then `dev1@130.0.0.1`
- **WHEN** the role renders `lane-run.env`
- **THEN** it holds `LANE_RUN_HOST="gate@178.0.0.1 dev1@130.0.0.1"`, and the lane-gate settings carry the bound 85

#### Scenario: a next host whose lane-gate does not know the flags fails closed {#testing/FR-9162/S6}
- **GIVEN** check hosts `seat other`, a primary that answers 75 and a second host that answers 2 with its usage line and takes no seat
- **WHEN** `lagrange-lane-run p GATE --wait 60` runs
- **THEN** it exits 2 after one round, with one line naming `other` and `--fallback`, and no host is asked again

### Requirement: `testing/FR-2170` - the lane guards run in one `mix gatehouse.step`

`mix gatehouse.step NAME,NAME...` SHALL run each named step in one VM, print each step's report as a run of that step alone prints it, and exit 1 when any step blocks. It SHALL refuse step arguments and `--files` with a name list. The `pre-commit` hook of `testing/FR-2064` and the plugin's `precommit.sh` SHALL run the `readonly` and `test_integrity` guards as one `mix gatehouse.step readonly,test_integrity`, and each refusal SHALL name every guard that blocked.

#### Scenario: one run gives the verdicts of two {#testing/FR-2170/S1}
- **GIVEN** fixture lane trees that are clean, edit a `readonly:` path, drop an assertion from a test, and do both
- **WHEN** `readonly`, `test_integrity` and `readonly,test_integrity` each run with `GATEHOUSE_ACTOR=agent`
- **THEN** on each tree the one run's exit status is the larger of the two and its report lines are the two runs' report lines in order

#### Scenario: a lane commit starts one guard run {#testing/FR-2170/S2}
- **GIVEN** a fixture checkout with the gatehouse hooks on branch `lane/x`
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the hook called `mix gatehouse.step` once, as `gatehouse.step readonly,test_integrity`

### Requirement: `testing/FR-2171` - the lane guards start in the recorded gate environment

When `Gatehouse.Gates.in_gate_env/4` re-runs a task in the environment `cli/0` declares for `precommit`, it SHALL record that environment in `<git common dir>/gatehouse/gate_env`. When `MIX_ENV` is unset, the `pre-commit` hook of `testing/FR-2064` SHALL start its guard run with `MIX_ENV` set to the recorded environment and `GATEHOUSE_GATE_ENV_GUESS` set. A run that starts so SHALL run in place when `cli/0` declares that environment, SHALL re-run in the declared environment when `cli/0` declares another, and SHALL re-run with `MIX_ENV` unset, and remove the record, when `cli/0` declares none, so every verdict comes from the environment the run takes without the record.

#### Scenario: a rerun records its environment {#testing/FR-2171/S1}
- **GIVEN** a project whose `cli/0` declares `prod` for `precommit`, and a run in `test`
- **WHEN** `in_gate_env/4` runs a task
- **THEN** the task re-runs with `MIX_ENV=prod` and `gate_env` holds `prod`

#### Scenario: a right guess runs in place {#testing/FR-2171/S2}
- **GIVEN** a project whose `cli/0` declares the current environment, and `GATEHOUSE_GATE_ENV_GUESS` set
- **WHEN** `in_gate_env/4` runs a task
- **THEN** the task runs in this VM, no `mix` starts, and `GATEHOUSE_GATE_ENV_GUESS` is unset for what it starts

#### Scenario: a guess with nothing declared reruns as by name {#testing/FR-2171/S3}
- **GIVEN** a project whose `cli/0` declares nothing, a `gate_env` record, and `GATEHOUSE_GATE_ENV_GUESS` set
- **WHEN** `in_gate_env/4` runs a task
- **THEN** the task re-runs with `MIX_ENV` unset and the record is removed

#### Scenario: the hook starts the guards in the recorded environment {#testing/FR-2171/S4}
- **GIVEN** a fixture checkout with the gatehouse hooks on branch `lane/x` and `gate_env` holding `test`
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent` and `MIX_ENV` unset
- **THEN** `mix gatehouse.step readonly,test_integrity` ran with `MIX_ENV=test` and `GATEHOUSE_GATE_ENV_GUESS=1`

### Requirement: `testing/FR-1556` - every precommit step takes its base from one setting

Every step of `mix precommit` that compares against a base SHALL read it from `Gatehouse.Base.ref/1`: `--base`, else `GATEHOUSE_BASE`, else the `base:` setting of `.gatehouse.exs`, else the origin default branch (`origin/HEAD`, else `origin/main`), and the local `main` only when the repository has no mirror ref. A step SHALL NOT read the local `main` while a mirror ref of the same name exists. A step that prints its base SHALL print the ref and its source. A precommit whose `GATEHOUSE_BASE` and a product's base variable differ SHALL end before the first step, naming both.

#### Scenario: a stale local main {#testing/FR-1556/S1}
- **GIVEN** a fixture checkout whose local `main` is A and whose `origin/main` is B, a descendant of A, and no `--base`, `GATEHOUSE_BASE` or `base:` setting
- **WHEN** `Gatehouse.Base.resolve/1` runs
- **THEN** it returns `{"origin/main", :default}`

#### Scenario: no remote {#testing/FR-1556/S2}
- **GIVEN** a fixture repository with a local `main` and no remote
- **WHEN** any base-reading step runs with no setting
- **THEN** it takes the local `main`, as before

#### Scenario: GATEHOUSE_BASE wins {#testing/FR-1556/S3}
- **GIVEN** the checkout of S1 and `GATEHOUSE_BASE=origin/release`
- **WHEN** `Gatehouse.Base.resolve/1` runs
- **THEN** it returns `{"origin/release", :env}`

#### Scenario: two bases in one run {#testing/FR-1556/S4}
- **GIVEN** the checkout of S1, `GATEHOUSE_BASE=origin/main` and a product variable naming `main`
- **WHEN** `mix precommit` starts
- **THEN** it ends before the first step, names both refs, and exits non-zero

#### Scenario: the migrations check reads the one base {#testing/FR-1556/S5}
- **GIVEN** the checkout of S1 with a migration added between A and B
- **WHEN** `mix lagrange.migrations.check` runs with no `--base` and no `GATEHOUSE_BASE`
- **THEN** it takes B as the base, does not list that migration as added, and prints `base origin/main (default)`

### Requirement: `testing/FR-12197` - a new module of a declared family needs a reasoned exit

`Gatehouse.SourceRules.Families` SHALL read a product's families from
`source_rules: [families: [...]]`: a name, a match (a `use`, a behaviour, a
path or a block), an optional line limit, a hint and a ceiling file. A module
that matches a family, whose name no file changed since the base held there,
SHALL be a finding naming the module, the family and the hint, unless it
carries `@moduledoc manual_exit: [family:, reason:]` or `@manual_exit`. An
exit with an empty reason SHALL be a finding. A family with more modules
without an exit than its ceiling SHALL be a finding, and so SHALL a ceiling
above its base value that no person's commit raised.

#### Scenario: a new module without an exit {#testing/FR-12197/S1}
- **GIVEN** the family `small_validation` and a branch that adds a module of it
- **WHEN** `source_rules` runs
- **THEN** the finding names the module, the family and its hint, and a moved or edited module of the base has none

#### Scenario: an exit carries a reason {#testing/FR-12197/S2}
- **GIVEN** two new modules of the family with an exit, one with an empty reason
- **WHEN** `source_rules` runs
- **THEN** only the empty reason is a finding

#### Scenario: a ceiling falls {#testing/FR-12197/S3}
- **GIVEN** a ceiling of 1
- **WHEN** an agent's commit sets it to 2, or a second module joins the family
- **THEN** each is a finding, and a lower ceiling that the count meets is none

### Requirement: `testing/FR-12198` - the lines a branch adds are reported per ticked task

The lane report, the hand-back and a gate run SHALL state the `lib` and
`test` lines a branch adds and removes against its base, the tasks it ticks,
the net `lib` lines per task and the net `test` lines per `lib` line. The
report SHALL refuse nothing. A change moved to the archive SHALL count no
tick.

#### Scenario: two tasks {#testing/FR-12198/S1}
- **GIVEN** a branch with 120 net `lib` lines, 48 `test` lines and two ticked tasks
- **WHEN** the lane report is written
- **THEN** it states 60 `lib` lines per task and 0.4 `test` lines per `lib` line

### Requirement: `testing/FR-12199` - a long module description is a warning in the file a branch touches

The comment budget SHALL warn of a `@moduledoc` over 8 lines in a file the
branch touched, naming the file, and SHALL not name an untouched one. A
description that shows a code example SHALL pass at any length.

#### Scenario: a touched file {#testing/FR-12199/S1}
- **GIVEN** two touched files whose descriptions have 9 lines, one with a code block
- **WHEN** `source_rules` runs
- **THEN** it warns of the one without a code block and fails nothing

### Requirement: `testing/FR-12278` - a selection records the test files it would widen for

A test file with no valid compiler record (`testing/FR-12202`) keeps its
module links (`testing/FR-12205`), so a change to one function selects it by
all its modules reach. When a selection by function holds such test files,
chosen neither by their own change nor by a global file, the run SHALL
predict how many of them a record would leave out: for each app, their number
times the share of the app's recorded test files that the selection leaves
out, or all of them when the app has no recorded test file. From 50 files on
the run SHALL load the ones of each app with any to leave out, with the
compiler's links traced and with no test run, SHALL record each file that
loads, and SHALL select once more. A test file that does not load SHALL be
named with its reason, SHALL keep its module links and SHALL NOT cost another
file its record. Below 50, and for files named by hand, the run SHALL load
nothing.

A gate that drops the passes whose key moved while it ran SHALL NOT count a
compiler record written during the gate as such a move.

#### Scenario: a macro every test file uses changed earlier {#testing/FR-12278/S1}
- **GIVEN** 50 test files whose records expired with a macro they use, where the first calls `A.one` and the others call `A.two`
- **WHEN** `A.one` changes and a selection runs
- **THEN** the 50 files are loaded once, no test runs, each has a valid record, and the selection holds the first file alone

#### Scenario: a test file that does not load {#testing/FR-12278/S2}
- **GIVEN** the files of S1, where the changed macro file makes the second raise while it loads
- **WHEN** `A.one` changes and a selection runs, and then another
- **THEN** the first selection names the second file with its reason and holds the first and the second, the other 49 have a valid record, and the second selection loads nothing and holds the same two

#### Scenario: fewer files than a load pays for {#testing/FR-12278/S3}
- **GIVEN** 49 test files whose records expired
- **WHEN** a change selects all of them
- **THEN** all 49 are selected and none is loaded

#### Scenario: a change that selects every recorded file {#testing/FR-12278/S4}
- **GIVEN** 50 test files whose records expired and one with a valid record
- **WHEN** a change selects the recorded file too
- **THEN** all 51 are selected and none is loaded

#### Scenario: a pass whose run gave the file its record {#testing/FR-12278/S5}
- **GIVEN** a gate that started with a test file that has no valid record
- **WHEN** the test file passes in the gate, and its run writes the record
- **THEN** the gate keeps the pass

### Requirement: `testing/FR-12279` - one walk of the graph serves every test file

The closures and the keys of all test files SHALL come from one walk of the
graph's strongly connected components, in which each component gathers the
marks of the components it reaches once. A closure and a key SHALL equal those
of a walk that starts at that test file alone.

#### Scenario: any graph, cycles included {#testing/FR-12279/S1}
- **GIVEN** any graph of up to 12 nodes, any marks on its nodes and any set of starts
- **WHEN** the walk runs once for all the starts
- **THEN** each start has exactly the marks of the nodes a walk from it alone visits

### Requirement: `testing/FR-2045` - a file's pass is recorded once the file is done, not when the suite ends

While a run goes on, the recorder SHALL record a test file's pass once
every module the file defines is loaded, every test module of it has
finished, at least one of its tests passed and none failed, at the latest a
few seconds after its last module finished. A run that is stopped, killed or
ends red afterwards SHALL keep the passes it recorded. A file whose key had
no pass before the run, recorded by it and failing afterwards, SHALL lose
the pass and SHALL NOT be reported as a closure miss; a file whose key had
a pass before the run and fails SHALL still be a closure miss
(`testing/FR-004`). A file a module of which has not been loaded yet SHALL
NOT be recorded before the suite ends.

#### Scenario: a passed file is kept when the run stops {#testing/FR-2045/S1}
- **GIVEN** a run whose file's only module passed and finished
- **WHEN** a second passes and the run is then stopped
- **THEN** the file's key has a recorded pass

#### Scenario: a later failure undoes the run's own pass only {#testing/FR-2045/S2}
- **GIVEN** a file recorded during the run, and another whose key passed before the run
- **WHEN** a test of each fails afterwards and the suite ends
- **THEN** the first loses its pass and is no closure miss; the second is a closure miss

#### Scenario: a file still compiling waits {#testing/FR-2045/S3}
- **GIVEN** a file defining two modules, the first finished and the second not loaded
- **WHEN** two seconds pass
- **THEN** no pass is recorded for the file

### Requirement: `testing/FR-1040` — every suite a lane runs records its passes

Every app suite a test lane runs SHALL record its passes and skips in the store the lane names, as `testing/FR-003` defines them. A lane whose tests ran with no failure and which recorded no pass and no skip SHALL fail, naming its app's `test/test_helper.exs`.

#### Scenario: a host suite pass is kept {#testing/FR-1040/S1}
- **GIVEN** a `lagrange_host` test file that passed in its lane
- **WHEN** `mix test.affected` runs again and nothing in the file's closure changed
- **THEN** the file is not selected

#### Scenario: a helper that leaves the recorder out {#testing/FR-1040/S2}
- **GIVEN** an app whose `test/test_helper.exs` starts ExUnit without the recorder
- **WHEN** its lane runs and every test passes
- **THEN** the lane fails, and its message names that `test/test_helper.exs`

#### Scenario: a second run after a failure {#testing/FR-1040/S3}
- **GIVEN** a gate run in which one test file failed and every other selected file passed
- **WHEN** the gate runs again on the same tree
- **THEN** it selects the failed file and no file that passed

### Requirement: `testing/FR-1041` — a tier lane's key covers the inputs its tier declares

Each tier with a gate lane SHALL declare in the tier registry, for each directory its lane runs in, the repository paths outside the Elixir closure that its tests read, or `:all`. The key a tagged file is recorded under in the tier's store SHALL cover its closure and those paths. A gate tier with no declaration SHALL fail the step that plans the tier lanes, naming the tier. A tier that declares `:all` SHALL run its lane on every gate run.

#### Scenario: a role edit makes the host tier due {#testing/FR-1041/S1}
- **GIVEN** every `integration_docker` file of `lagrange_host` recorded passing in the tier's store
- **WHEN** a file under `packages/lagrange_host/priv/ansible/roles/` changes and the tier lanes are planned
- **THEN** the `lagrange_host` tier lane runs

#### Scenario: a docs edit leaves the host tier recorded {#testing/FR-1041/S2}
- **GIVEN** every `integration_docker` file of `lagrange_host` recorded passing in the tier's store
- **WHEN** only a file under `docs/` changes and the tier lanes are planned
- **THEN** no `lagrange_host` tier lane runs, and the plan prints that every tagged file is recorded passing

#### Scenario: a tier with no declaration {#testing/FR-1041/S3}
- **GIVEN** a tier registry entry with a gate lane and no `inputs:`
- **WHEN** the tier lanes are planned
- **THEN** the step fails naming the tier

#### Scenario: a tier that declares everything {#testing/FR-1041/S4}
- **GIVEN** a tier declaring `inputs: :all`, every tagged file of which is recorded passing
- **WHEN** the tier lanes are planned
- **THEN** its lane runs every tagged file

### Requirement: `testing/FR-1042` — the template build reuses the package's dependency builds

When the test template is built in a build path of its own, the lane runner SHALL first seed that build path with each hex dependency build of the package's own test build, under the rules of `testing/FR-934`. A seeded dependency SHALL NOT be compiled again by the template build unless Mix finds it stale. Seeding SHALL leave the package's test build unchanged.

#### Scenario: a first template build {#testing/FR-1042/S1}
- **GIVEN** a package whose `_build/test` holds a finished build of every hex dependency, and no template build path
- **WHEN** the template is built
- **THEN** the build compiles no hex dependency, and the template's tables are the same as a cold build's

#### Scenario: a test build still compiling {#testing/FR-1042/S2}
- **GIVEN** a hex dependency whose `_build/test` build has `ebin` and no `.app`
- **WHEN** the template is built
- **THEN** the template build compiles that dependency itself

#### Scenario: a dependency the package configures {#testing/FR-1042/S3}
- **GIVEN** a hex dependency that the package's `config/` configures
- **WHEN** the template build path is seeded
- **THEN** that dependency is not seeded

### Requirement: `testing/FR-1072` — a Molecule file's tier key covers its scenario's inputs

When a tier declares `{:scenario, fallback}` for a directory, the key of a tagged file there that names one Molecule scenario by a literal SHALL cover the file's closure, that scenario's folder, every role directory its converge reaches, the Ansible files under no role, and the harness files the scenario runs in. It SHALL NOT cover a role the scenario does not reach. A tagged file that names no scenario, or names one by a non-literal, SHALL be keyed over `fallback`. A pass recorded by a lane's tier run SHALL hold for the gate whenever the key is the same.

#### Scenario: a role another scenario converges {#testing/FR-1072/S1}
- **GIVEN** the `cohost` and `escrow` Molecule files recorded passing in the tier's store, and a role only `escrow` reaches
- **WHEN** a task file of that role changes and the tier lanes are planned
- **THEN** the lane runs the `escrow` file and not the `cohost` file

#### Scenario: a role reached by include {#testing/FR-1072/S2}
- **GIVEN** a scenario whose `converge.yml` reaches a role through `include_role` only, recorded passing
- **WHEN** a template of that role changes
- **THEN** the scenario's file is due

#### Scenario: a file under no role {#testing/FR-1072/S3}
- **GIVEN** every Molecule file of `lagrange_host` recorded passing
- **WHEN** a file under `priv/ansible/group_vars/` changes
- **THEN** every Molecule file of `lagrange_host` is due

#### Scenario: a lane's pass holds at landing {#testing/FR-1072/S4}
- **GIVEN** a lane worktree whose `mix test.tiers` recorded the `cohost` file passing
- **WHEN** the lane is merged onto a `main` that changed only roles `cohost` does not reach, and the gate plans the tier lanes on the merge
- **THEN** the `cohost` file is not run

#### Scenario: a file with no scenario name {#testing/FR-1072/S5}
- **GIVEN** a tagged file that runs no `LagrangeHost.Molecule.run/4` with a literal name
- **WHEN** any file its `fallback` matches changes
- **THEN** the file is due

### Requirement: `testing/FR-1073` — a gate runs its likely failures first and stops at the first

The pass store SHALL record each test file whose run failed, by its path, and a later pass of that path SHALL remove the record. The lane runner SHALL rank each selected file. A file with a failure record ranks first. A changed test file, or one that directly references a changed file, ranks next. Other files rank by their reference distance to the nearest changed file, and a file with no reference path to a changed file ranks last. Lanes SHALL start in rank order, a gate tier lane split by rank. A step that fails the gate SHALL start no further lane once one of its lanes has failed, SHALL let running lanes finish and record, and SHALL name each lane it did not start. `GATEHOUSE_KEEP_GOING=1` SHALL start every lane.

#### Scenario: last run's failure goes first {#testing/FR-1073/S1}
- **GIVEN** a file that failed in its last recorded run and is selected again with nine others, at one lane at a time
- **WHEN** the lanes start
- **THEN** the first lane holds that file

#### Scenario: a pass clears the record {#testing/FR-1073/S2}
- **GIVEN** a file with a failure record
- **WHEN** the file passes
- **THEN** the record is gone and the file no longer ranks first

#### Scenario: nearer the change goes earlier {#testing/FR-1073/S3}
- **GIVEN** a change to module A, a test that references A, a test that references B which references A, and a test selected only because `mix.lock` changed
- **WHEN** the lanes start at one lane at a time
- **THEN** they start in that order

#### Scenario: the first failure stops new lanes {#testing/FR-1073/S4}
- **GIVEN** a blocking step with three lanes at one lane at a time, the first of which fails
- **WHEN** the step runs
- **THEN** the other two do not start, the step fails naming them, and with `GATEHOUSE_KEEP_GOING=1` all three run

### Requirement: `testing/FR-1074` — a heavy tier's preflight runs before its first container

A gate tier MAY declare `preflight:` in the tier registry, a list of commands and test globs that start no container. The lane runner SHALL run a tier's preflight before the tier's first lane. A preflight failure SHALL fail the tier's step and SHALL start none of the tier's lanes.

#### Scenario: a preflight failure starts no container {#testing/FR-1074/S1}
- **GIVEN** a tier whose preflight runs a command that fails, and a `docker` on the path that records each call
- **WHEN** the tier lanes run
- **THEN** the step fails naming the preflight command, and `docker` is never called

#### Scenario: a passing preflight lets the tier run {#testing/FR-1074/S2}
- **GIVEN** a tier whose preflight passes
- **WHEN** the tier lanes run
- **THEN** the preflight runs first and each due tier lane starts after it

### Requirement: `testing/FR-1075` — a guard a product runs over Lagrange has a platform-side check

Each guard a canary product runs over its Lagrange dependency SHALL be listed in `ops/consumer_guards.exs` with the Lagrange gate step or test file that finds the same problem in Lagrange's own tree. A row whose platform check names no gate step and no test file SHALL fail precommit, naming the row. When the canary reports a product test failing that reads `deps/lagrange` and has no row, the report SHALL name it as an unmirrored guard.

#### Scenario: a row with no platform check {#testing/FR-1075/S1}
- **GIVEN** a row whose platform check names a test file that does not exist
- **WHEN** precommit runs
- **THEN** the check fails naming the product, its guard and the missing file

#### Scenario: an unmirrored guard fails in the canary {#testing/FR-1075/S2}
- **GIVEN** a canary product whose failing test reads `deps/lagrange` and has no row
- **WHEN** the canary reports that product
- **THEN** its line names the test as an unmirrored guard

### Requirement: `testing/FR-12211` - a silent step gets four silences under overload

While a gate runs, a step whose silence passed the limit of `testing/FR-9173` SHALL run on when the highest load of the seat over that silence was at or over the seat's ceiling, and SHALL be stopped as that requirement says once its silence passed four times the limit. The message SHALL name the limit that ended the step. When no load was read, one limit SHALL count.

#### Scenario: a silent step on an overloaded seat runs to its end {#testing/FR-12211/S1}
- **GIVEN** a silence of 0.6 s and a seat over its ceiling
- **WHEN** a step prints nothing for 1.2 s and ends
- **THEN** the step passes

#### Scenario: a hung step on an overloaded seat is stopped after four silences {#testing/FR-12211/S2}
- **GIVEN** a silence of 0.6 s and a seat over its ceiling
- **WHEN** a step waits 60 s printing nothing
- **THEN** it is stopped and failed after 2.4 s or more, and its message names the longer limit

#### Scenario: the load over the silence decides {#testing/FR-12211/S3}
- **GIVEN** a seat with ceiling 21 whose load was 30 and fell to 1
- **WHEN** the gate asks for the time before the fall and for the time after it
- **THEN** the seat was busy over the first and not over the second

### Requirement: `testing/FR-12276` - a loop test waits for its event, not for a time

A test of a turn's start, of a turn that must not start or of a unit's stop SHALL wait for that event, or for the end of the process that would give it, bounded by the test's own timeout alone. A test that reads a host profile SHALL name its database, so that no test probes another server or starts one.

#### Scenario: a turn that must not start {#testing/FR-12276/S1}
- **GIVEN** a turn that waits for a slot of a full or paused provider
- **WHEN** the test asks whether it starts
- **THEN** the answer is read after the turn has looked for a slot again, and a turn that ended fails the test with its reason

#### Scenario: a host with no database server and no Docker {#testing/FR-12276/S2}
- **GIVEN** a seat where `localhost` holds no loop database and Docker does not answer
- **WHEN** the parity scenario runs `setup`
- **THEN** it uses the run's own database and passes

### Requirement: `testing/FR-12200` - a template build that lost its database is the seat's fault

When a test template build fails and its error names a lost database
connection and no refusal of the server, the run SHALL build the template
once more on a test server it asks for again. When that build loses its
connection too, the run SHALL end with an error that names the seat, not
the tree, and the loop SHALL read it as an environment fault with no finding
for the coder.

#### Scenario: a build that lost its connection {#testing/FR-12200/S1}
- **WHEN** a template build ends in an error that names a lost connection
- **THEN** the error raised is the connection's, says that the seat is red, and names no red tree

#### Scenario: a refusal of the server beside a lost connection {#testing/FR-12200/S2}
- **WHEN** a template build's error names both a refusal of the server and a lost connection
- **THEN** the tree is red, as for any migration that does not build

#### Scenario: the loop reads the loss {#testing/FR-12200/S3}
- **GIVEN** a gate whose run lost the template build twice, and one whose second build passed
- **WHEN** the loop judges each
- **THEN** the first is an environment fault with no finding, and the second keeps the verdict of its own steps

#### Scenario: one loss is built again {#testing/FR-12200/S4}
- **GIVEN** a template build that loses its connection once, and one that loses it twice
- **WHEN** a run asks for its database
- **THEN** the first run gets it after two builds, and the second ends after two builds with the connection's error

### Requirement: `testing/FR-1612` - a rerun alone counts only when it ran the failed tests

A lane's rerun alone of a failed test SHALL count as a pass only when its output shows that it ran every failed test by
name, or the same number of tests with the same names, and it exited 0. A rerun that ran no test, or other tests, SHALL
NOT count as a pass.

#### Scenario: a rerun that selects nothing does not pass {#testing/FR-1612/S1}
- **GIVEN** a lane that failed six tests reported at one `file:LINE`, and a rerun of that line that exits 0 after running 0 tests
- **WHEN** the verdict is decided
- **THEN** the rerun is not a pass for any of the six

#### Scenario: a rerun that ran the named test passes {#testing/FR-1612/S2}
- **GIVEN** a lane that failed one test and a rerun that runs that test by name and exits 0
- **WHEN** the verdict is decided
- **THEN** the verdict is "passes alone" as before

### Requirement: `testing/FR-1613` - a rerun that ran none or other tests is red and names the tests

A rerun that ran 0 tests or other tests than the failed ones SHALL end the lane as "not rerun", which is red and not
flaky, SHALL write no flake ledger pass, and the verdict line SHALL name the tests rerun and the failed tests that were
not.

#### Scenario: the verdict line names both sets {#testing/FR-1613/S1}
- **GIVEN** the lane of `testing/FR-1612/S1`
- **WHEN** the lane ends
- **THEN** it is failed, the line reads `not rerun:` followed by the location, the count of tests run and the names, and the flake ledger has no entry for it

### Requirement: `testing/FR-12280` - a step of the commit gate sees no variable of the hook

Before it starts the first step of a tree, in the checkout or in the shadow worktree (`testing/FR-1344`), the commit
gate SHALL remove from its environment every variable git sets for a hook: the author and the committer
(`GIT_AUTHOR_*`, `GIT_COMMITTER_*`), `GIT_EDITOR`, `GIT_REFLOG_ACTION`, `GIT_CONFIG_PARAMETERS`, `GIT_EXEC_PATH` and
those that name a repository. The commit it makes of the staged tree for a check host or a shadow worktree SHALL still
carry the author git named.

#### Scenario: a step in the checkout {#testing/FR-12280/S1}
- **GIVEN** a gated fixture checkout with every change staged
- **WHEN** `git commit` runs with an author given by `-c`
- **THEN** a command its step starts sees no `GIT_` variable but those the caller of `git commit` had set

#### Scenario: a step in the shadow worktree {#testing/FR-12280/S2}
- **GIVEN** the same checkout with an unstaged edit
- **WHEN** `git commit` runs with an author given by `-c`
- **THEN** the step's command sees no such variable either, and the commit the shadow worktree is checked out at names that author

### Requirement: `testing/FR-1515` - a run stopped at its wall time enters the seat history

`Gatehouse.HeavyRun.Seat.duration/3` SHALL take, with the green rows of a kind, each row of that kind that exited 124 at the larger of its seconds and its wall, so a stop raises the median the route reads. A row with any other non-zero exit SHALL stay out.

#### Scenario: a stop raises the prediction {#testing/FR-1515/S1}
- **GIVEN** five green `precommit` rows of 219 s and then two rows that exited 124 at 3600 s
- **WHEN** the duration of `precommit` is read
- **THEN** it is the median of the last five samples, which holds both 3600 s rows

#### Scenario: a red row stays out {#testing/FR-1515/S2}
- **GIVEN** five green rows of 219 s and one row that exited 1 at 3000 s
- **WHEN** the duration is read
- **THEN** it is 219 s

### Requirement: `testing/FR-1614` - the gate admits test slices by free memory, connections and cores, and holds the port it gives docker

A gate SHALL admit a test slice only when the slices already running plus it stay within the least of the cores bound, the free memory (less a reserve) divided by the slice's measured peak, and the database's `max_connections` (less a margin) divided by the slice's pool. A gate that cannot admit any slice SHALL fail with an `environment: no slice fits` reason, not hang. The starter SHALL take the port of its throwaway database from a socket the gate holds until docker has bound it, and SHALL retry a bind failure with a new port up to 3 times.

#### Scenario: memory bounds the slices {#testing/FR-1614/S1}
- **GIVEN** a host with free memory for 3 slices at their measured peak, 20 cores and a database that holds 10 slices
- **WHEN** a gate with 8 slices starts
- **THEN** at most 3 slices run at once and the rest wait, and all 8 finish

#### Scenario: a taken port is not given to docker {#testing/FR-1614/S2}
- **GIVEN** a port taken by another socket when docker tries to bind it, then a free one
- **WHEN** the starter starts its database
- **THEN** it retries with a new port and succeeds, and each attempt is recorded

### Requirement: `testing/FR-1615` - a gate retries only the named environment classes, records the class and alerts when a class repeats

A gate SHALL classify a failed unit by its log as one of `oom_137`, `port_bind`, `pg_connections_53300`, `pg_deadlock_40P01` or `load_timeout`, or as none. It SHALL rerun a unit with a class once and any other unit never, SHALL append a row naming the class, step, slice, log line and attempt to its verdict stream for each rerun, and SHALL report a second failure of the same class as that environment class and not as the tree's finding. The health pass SHALL raise one alert item for a class recorded 3 or more times in a UTC day, naming the rows.

#### Scenario: a classed failure is retried once and recorded {#testing/FR-1615/S1}
- **GIVEN** a slice that fails once with exit 137 and then passes
- **WHEN** the gate runs
- **THEN** the gate is green, and one row names class `oom_137`, the step, the slice and attempt 1

#### Scenario: an unclassed failure is final {#testing/FR-1615/S2}
- **GIVEN** a slice that fails with an assertion
- **WHEN** the gate runs
- **THEN** the slice is not rerun by class and the gate is red on the assertion

#### Scenario: the third repeat in a day alerts {#testing/FR-1615/S3}
- **GIVEN** three rows of class `pg_deadlock_40P01` on one UTC day
- **WHEN** the health pass runs
- **THEN** one item `gate_env:pg_deadlock_40P01:DAY` exists naming the three rows, and with two rows none exists

### Requirement: `testing/FR-1442` - a test names the branch of every repository it creates

The test-hygiene rows SHALL report, in a test file, a `git init` given as an
argument list, a `~w` word list or shell text that names neither `-b` nor
`--initial-branch`, naming the file, the line and `git init -b main` as the
form to use. A line that names the branch SHALL pass.

#### Scenario: an init without a branch is reported {#testing/FR-1442/S1}
- **GIVEN** a test file with `System.cmd("git", ["init", "-q"], cd: dir)` on
  line 2, `git!(dir, ~w(init -q --bare))` on line 3 and `git init -q` in a
  shell heredoc on line 5
- **WHEN** the hygiene rows read it
- **THEN** they report lines 2, 3 and 5 with `git init -b main`

#### Scenario: an init with a branch passes {#testing/FR-1442/S2}
- **GIVEN** a test file with `["init", "-q", "-b", "main"]`,
  `~w(init --initial-branch=main)` and `["init", "api_retry", "result"]`
- **WHEN** the hygiene rows read it
- **THEN** they report nothing

### Requirement: `testing/FR-1443` - a package test reads no host git configuration

Every package test VM SHALL start each `git` it runs with the system git
configuration ignored and the user and XDG files replaced by one file the
platform ships, which sets only an author and committer identity and `main`
as the branch a new repository starts on, so the host's git configuration
cannot change a test's result. A repository's own config and a `-c` option
SHALL still override that identity.

#### Scenario: a test's repository sees only its own config {#testing/FR-1443/S1}
- **GIVEN** a package test VM started by its test helper on a host whose
  global or system git config sets any key
- **WHEN** a test creates a repository and lists `git config --list
  --show-origin`, then commits with no identity of its own
- **THEN** every listed key comes from the shipped file or the repository's
  own config, the repository starts on `main`, and the commit succeeds

### Requirement: `testing/FR-9158` - `mix gatehouse.passed precommit` reads the green precommit of the commit's tree

`mix gatehouse.passed precommit C` SHALL exit 0 when the last `precommit` verdict of the tree of C in the verdict record (`testing/FR-1033`) has status `ok`, when the `precommit` ledger holds a row for C (`testing/FR-940`, `testing/FR-1411`), or when a recorded `prepush` pass of C exists, and SHALL name which of them it read. A last verdict that is not `ok`, a verdict of another tree, or none of the three SHALL exit 1 with the message of `testing/FR-940` or `testing/FR-1226`. `mix gatehouse.passed prepush C` SHALL read only the `prepush` record.

#### Scenario: a green verdict on the pushed tree {#testing/FR-9158/S1}
- **GIVEN** a commit C with no record, then a green `precommit` verdict on C's tree, then a red one after it
- **WHEN** `mix gatehouse.passed precommit C` runs after each
- **THEN** it exits 1, then 0 naming the green verdict, then 1

#### Scenario: a verdict of another tree {#testing/FR-9158/S2}
- **GIVEN** a green `precommit` verdict on a working tree that differs from C's tree
- **WHEN** `mix gatehouse.passed precommit C` runs
- **THEN** it exits 1

#### Scenario: a prepush pass counts for precommit, not the reverse {#testing/FR-9158/S3}
- **GIVEN** a recorded `prepush` pass of C and no `precommit` verdict, then a green `precommit` verdict on C's tree and no `prepush` pass
- **WHEN** `mix gatehouse.passed precommit C` runs on the first, and `mix gatehouse.passed prepush C` on the second
- **THEN** the first exits 0 and the second exits 1

### Requirement: `testing/FR-1190` - the hooks come from gatehouse, and a push to main reads the landing's precommit record

The repository's git hooks SHALL be the ones under `packages/gatehouse/priv/githooks`, named by `core.hooksPath`, and the repository SHALL keep no other hook directory. The `pre-push` hook SHALL, for a push that updates `refs/heads/main` or `refs/heads/master` to a commit, run `mix gatehouse.passed precommit <sha>`, which reads the green precommit the landing recorded on that tree (`testing/FR-9158`, `coding-loop/FR-249`) and runs no suite. When the pushed range from the remote's head deletes or renames a `packages/<name>/mix.exs`, it SHALL instead run `mix gatehouse.passed prepush <sha>`, since only the prepush's canary step proves `testing/FR-1043`. It SHALL NOT wait on, run or read the whole proof of `main` otherwise: that proof runs after the push (`deployment/FR-295`), and its red files a repair item (`coding-loop/FR-238`) and refuses no push. For a push that updates or deletes any other ref under `refs/heads/` or `refs/tags/` it SHALL run `mix openspec.check`, and for a push of only other refs it SHALL run nothing and exit 0. Its exit status SHALL be that of the first command that fails.

#### Scenario: a landed push to main reads the precommit record {#testing/FR-1190/S1}
- **GIVEN** a repository whose head has a recorded green precommit and no prepush pass
- **WHEN** the hook receives a push of that head to `refs/heads/main` or `refs/heads/master`
- **THEN** `mix gatehouse.passed precommit` runs, no `mix prepush`, `mix precommit` or `mix gatehouse.passed prepush` runs, and the hook exits 0

#### Scenario: a failed check refuses the push {#testing/FR-1190/S2}
- **GIVEN** `mix openspec.check` exits 1, and a head with no recorded precommit
- **WHEN** the hook receives a push to another branch, and a push of that head to `refs/heads/main`
- **THEN** the hook exits 1 both times

#### Scenario: one hook source {#testing/FR-1190/S3}
- **GIVEN** the repository after `mix lagrange.setup` or a fresh clone's install
- **WHEN** `git config core.hooksPath` is read and the tree is listed
- **THEN** it names `packages/gatehouse/priv/githooks`, which holds `commit-msg`, `pre-commit` and `pre-push`, and no `.githooks/` directory exists

#### Scenario: a push of only claim refs runs no check {#testing/FR-1190/S4}
- **GIVEN** `mix openspec.check` would exit 1
- **WHEN** the hook receives a push of only `refs/ids/testing/FR-1` or `refs/claims/x`
- **THEN** no `mix` command runs and the hook exits 0, while a push of a tag in the same repository runs `mix openspec.check`

#### Scenario: a range that removes a package reads the prepush pass {#testing/FR-1190/S5}
- **GIVEN** a remote main at B holding `packages/old/mix.exs`, a head that only edits a file of it, a head that renames `packages/old` to `packages/new`, and a head that deletes it
- **WHEN** the hook receives a push of each to `refs/heads/main` over the one before, and the last as a new branch with an all-zero remote sha
- **THEN** the edit and the new branch run `mix gatehouse.passed precommit`, and the rename and the deletion run `mix gatehouse.passed prepush`

### Requirement: `testing/FR-12272` - a gate's verdict row holds the CPU time the provider took

A row of the verdict record (`testing/FR-1033`) SHALL hold `steal`, the percent of the host's CPU ticks in the steal column of `/proc/stat` over the last ten minutes: since the kept reading nearest to ten minutes ago, from 1 to 20 minutes old. A gate run SHALL take a reading as it starts. Readings SHALL be kept for 24 hours; one of an earlier boot SHALL go. A row that names the `seat` the gate ran on, a host with no steal column and a host with no such reading SHALL leave `steal` out, and none of them SHALL fail the gate.

#### Scenario: the provider takes a third {#testing/FR-12272/S1}
- **GIVEN** a reading of ten minutes ago, since which 300 of 1000 ticks were stolen, and an older one
- **WHEN** a gate records its verdict
- **THEN** the row holds `steal` 30.0, and a row that names a seat holds none

#### Scenario: nothing to compare with {#testing/FR-12272/S2}
- **GIVEN** a reading of an hour ago alone, or a host with no steal column
- **WHEN** a gate records its verdict
- **THEN** the row holds no `steal`

#### Scenario: a restarted host {#testing/FR-12272/S3}
- **GIVEN** readings from before a restart and from the day before
- **WHEN** the next reading is taken
- **THEN** it is the only one kept

### Requirement: `testing/FR-12209` - with no Docker, the kit starts the installed PostgreSQL

When no server is named and Docker does not answer, a run SHALL use a
PostgreSQL server the kit starts from the installed binaries whose major
version is the pinned image's. The server SHALL have the container's
settings and login, listen on 127.0.0.1 alone and keep time in UTC. Runs of
one account SHALL share it. It SHALL stop itself and remove its data after
the idle minutes of `testing/FR-1498`. A run that asks for a server of its
own SHALL get one and remove it at its end. With neither Docker nor those
binaries, the run SHALL stop with one line that names Docker, the installed
PostgreSQL and `DATABASE_URL`.

#### Scenario: two runs share the installed server {#testing/FR-12209/S1}
- **GIVEN** no named server, no answer from Docker and PostgreSQL installed in the pinned major version
- **WHEN** two runs open their databases
- **THEN** each has its own database on one server that keeps time in UTC

#### Scenario: an idle server stops and leaves nothing {#testing/FR-12209/S2}
- **GIVEN** a server the kit started from the installed binaries
- **WHEN** no client was connected for its idle time
- **THEN** the server is stopped and its directory is gone

#### Scenario: a server of a run's own goes with the run {#testing/FR-12209/S3}
- **GIVEN** a run that asked for a server of its own
- **WHEN** the run closes
- **THEN** that server is stopped, its directory is gone, and the shared server still answers

#### Scenario: another major version is not used {#testing/FR-12209/S4}
- **GIVEN** installed binaries of another major version than the pinned image's
- **WHEN** the kit looks for binaries
- **THEN** it finds none, and the run's last line names Docker, the installed PostgreSQL and `DATABASE_URL`

### Requirement: `testing/FR-12288` - an unlinked scenario names the interpolated tag that hides its test

When a scenario has no test keyed by it (`testing/FR-016`) and a test carries an interpolated tag whose literal
beginning is the beginning of the scenario's id, the finding SHALL also name that tag, its file and its line, and SHALL
say to write the full id as a literal. Of several such tags it SHALL name the one with the longest beginning. The tag
SHALL link no scenario.

#### Scenario: a tag built in a loop {#testing/FR-12288/S1}
- **GIVEN** a requirement with two scenarios, a test tagged in a `for` with the requirement's id and an interpolated scenario, and one whose tag is interpolated earlier
- **WHEN** the link check runs
- **THEN** both scenarios are findings, and each names the tag with the longest beginning, its file and line and the fix

### Requirement: `testing/FR-12289` - a product may fail on its quarantine ceiling

`tests: [quarantine_ceiling:]` SHALL say what a count of quarantined tests over a suite's `quarantine` row, a missing row reading 0, does to the `quarantine` step: `:report`, the default, reports it as `testing/FR-059` says, and `:fail` fails the step and names the suite, both numbers and the tests. Any other value SHALL be refused. The setting SHALL change no test's key.

#### Scenario: a ceiling that fails {#testing/FR-12289/S1}
- **GIVEN** `quarantine_ceiling: :fail` and the row `quarantine 0`
- **WHEN** one test is quarantined with an owner and today's date
- **THEN** the step fails and names the test and both numbers

#### Scenario: the default {#testing/FR-12289/S2}
- **GIVEN** the same suite without the setting
- **WHEN** the step runs
- **THEN** the count is reported and nothing fails

#### Scenario: the setting itself {#testing/FR-12289/S3}
- **WHEN** the setting holds another value, or changes between its two
- **THEN** the other value is refused, and no test's key changes

### Requirement: `testing/FR-12290` - the accounts of a repository share the memory of the runs they sent

`lagrange-lane-run REPO GATE --wait S` SHALL remember the host and id of a run it sent, by REPO, GATE and tree, in one directory of the repository that every account of its group may write whatever the caller's umask, and the same command on the same tree SHALL attach to that run from any of those accounts. Where the directory is another account's and closed to the caller, it SHALL say so in one line that names the directory and SHALL keep the memory in a place of its own account. A run it cannot remember SHALL be named in one line. It SHALL follow a remembered host only when its own settings name that host.

#### Scenario: the memory is open to the group whatever the umask {#testing/FR-12290/S1}
- **GIVEN** a memory directory of mode 0755 and a caller with umask 077
- **WHEN** it sends a run with `--wait 1` that outlives the wait
- **THEN** the directory is group writable with setgid, and the group may read and write the record in it

#### Scenario: a closed memory is said and replaced {#testing/FR-12290/S2}
- **GIVEN** a memory directory the caller may not write
- **WHEN** it sends a run that outlives its wait and then gives the same command again
- **THEN** one line names the directory, and the second call attaches to the run and sends nothing

### Requirement: `testing/FR-12282` - a started run counts at what it grows to

The room `Gatehouse.HeavyRun.Room` finds in the slice a kind's work runs in SHALL be less by the growth its units still
owe. For each `lagrange-loop-`, `lagrange-answer-`, `lane-` and `lagrange-lane-gate-` service that holds anonymous
memory the shortfall is what it holds less than the median of its kind. Loops and answers SHALL be one kind, whose median counts as the
cost of a `turn` at least, and a new `turn` SHALL need that much room. A kind SHALL owe its largest shortfalls, one more
of them than it has units that hold that memory, or all its shortfalls less the reserve of the slice, whichever is more.
A loop or an answer that waits SHALL have no shortfall: its unit runs one `beam.smp`, a `sleep` that
polls, and beside them only `erl_child_setup`, `inet_gethost`, `bash`, `sh`, `flock`, `ssh` and `tee`. One without the
`sleep`, with any other process, or with processes that do not read, SHALL be counted as one that runs a turn. Any other unit SHALL owe nothing. A refusal SHALL name
the MB still due.

#### Scenario: a loop, an answer, a lane and a seat are counted alike {#testing/FR-12282/S1}
- **GIVEN** a slice with one loop of 100 MB; or a loop and an answer of 4000 MB and an answer of 100 MB; or five answers of 15656, 1826, 2001, 2261 and 907 MB with a loop of 1620 MB; or lanes of 42, 1211 and 1607 MB with an ended loop
- **WHEN** the room for a turn is read
- **THEN** 1436, 3900, 1650 or 1169 MB are still due, a turn counts as 1536, 4000, 2001 or 1536 MB, and as many turns fit as the rest pays for

#### Scenario: idle loops owe the turns that can start at once {#testing/FR-12282/S2}
- **GIVEN** a slice with a reserve of 4096 MB and three loops of 100 MB; or those beside a loop of 2000 MB; or loops of 67, 100, 150 and 230 MB with an answer of 300 MB
- **WHEN** the room for a turn is read, and by `lagrange-lane-gate` the room for a run
- **THEN** 1436, 2872 or 2737 MB are still due, and with the reserve that is never under the growth of all of them together

#### Scenario: a loop that waits owes nothing {#testing/FR-12282/S3}
- **GIVEN** a slice with a loop of 130 MB with the client of a gate that polls beside its VM and an answer of 148 MB that also runs `flock`; or four such units of 67, 150, 230 and 300 MB and a loop of 100 MB that runs an agent; or one loop of 100 MB with a second `beam.smp`, with a process whose name does not read, with its VM alone, or with a client that does not poll
- **WHEN** the room for a turn is read, and by `lagrange-lane-gate` the room for a run
- **THEN** 0, 1436 or 1436 MB are still due, and a lane with the same processes owes what it did
