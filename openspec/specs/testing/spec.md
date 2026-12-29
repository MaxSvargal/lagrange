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
print it as a finding and SHALL exit 0 for it. A reviewer reads the findings
and decides; a gate SHALL NOT block on a ceiling. The rows SHALL keep
recording the measure and SHALL fall when a gate writes them. A raised value
or a new row SHALL need no trailer, annotation or exempt row, and no count of
raising commits SHALL be checked.

A check that grades correctness SHALL keep failing: compile, format, credo,
tests, OpenSpec structure, telemetry declarations, the tier table, source
reads, framework subjects, forbidden domain edges, uncited or dangling doc
rules.

#### Scenario: an app's counts over their rows are reported {#testing/FR-059/S1}
- **GIVEN** an app whose `slow` and `support_lines` rows are below their measured counts
- **WHEN** the product tests are checked
- **THEN** both findings are marked reported, none fails the step, and the report names each count and row

#### Scenario: a package's counts over their rows are reported {#testing/FR-059/S2}
- **GIVEN** a package whose `lines` row is below its measured test lines
- **WHEN** the package tests are checked
- **THEN** the finding is marked reported and the step passes

#### Scenario: a rule still fails {#testing/FR-059/S3}
- **GIVEN** a doc rule with no citation and an `(unenforced)` count over its ceiling
- **WHEN** `docs.rules` runs
- **THEN** the uncited rule is an error and the count is a printed note

#### Scenario: a domain edge over its baseline is reported {#testing/FR-059/S4}
- **GIVEN** an edge whose measured count is above its baseline row
- **WHEN** the domain graph is checked
- **THEN** the verdict is ok and the report names the edge as reported, not failing

#### Scenario: a raised value needs no reason {#testing/FR-059/S5}
- **WHEN** `mix openspec.check` lists its checks
- **THEN** neither "ratchet raises explained" nor "ratchet raise counts" is among them, and no `Ratchet-Raise:` trailer is read anywhere

### Requirement: `testing/FR-001` — a test file's closure is what can change its outcome

Every test file under `apps/*/test` and `packages/*/test` SHALL have a
closure: the set of repository files whose change can change the file's
outcome. The closure SHALL hold the test file, every source file defining
a module it references (test support included), and, transitively, every
source file defining a module those reference. A reference to a port
listed in `ops/ports.exs` SHALL add the port's file and the file of the
implementation the test environment configures for it, and SHALL NOT add
the port's other implementations. Every closure SHALL hold `mix.lock`,
every file under `config/` and every migration.

#### Scenario: the closure follows references {#testing/FR-001/S1}
- **WHEN** a test references module A, A references B, and nothing references C
- **THEN** the test's closure holds A's and B's files and not C's

#### Scenario: a port is crossed only to its configured implementation {#testing/FR-001/S2}
- **WHEN** a test references a port whose test-environment implementation is F, and the port has another implementation R
- **THEN** the closure holds the port's file and F's file, and not R's

#### Scenario: configuration and migrations are in every closure {#testing/FR-001/S3}
- **WHEN** any test's closure is computed
- **THEN** it holds `mix.lock`, every file under `config/` and every migration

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
A failure, a skip of the whole file and an interrupted run SHALL NOT be
recorded as a pass. A file every test of which the run excluded or skipped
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

Before a push to main, the gate SHALL build each product named in the
canary file against the Lagrange checkout being pushed, compile it with
warnings as errors and run its precommit gate, and SHALL report each
product's result with the Lagrange commit. A product's failure SHALL be
reported and SHALL NOT fail the push, except for a removed package that
a product still names (`testing/FR-1043`).

#### Scenario: a broken product is reported {#testing/FR-295/S1}
- **WHEN** a framework change makes a product fail to compile
- **THEN** the step prints that product, the failing step and the Lagrange commit, and the push proceeds

#### Scenario: healthy products pass {#testing/FR-295/S2}
- **WHEN** every product compiles and passes its precommit
- **THEN** the step prints an `ok` line per product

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

### Requirement: `testing/FR-297` — dependency advisories are gated against an accepted list

The prepush gate SHALL fail on any advisory or retired package in the
project's locked dependencies that the committed accepted list does not
name, naming the package, the advisory and the in-range version that clears
it when one exists. An accepted row whose advisory no longer applies SHALL
be reported as stale.

#### Scenario: a new advisory fails {#testing/FR-297/S1}
- **WHEN** a locked package gains an advisory not on the accepted list
- **THEN** the step fails naming the package and the advisory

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

A full run of the test lanes, a push gate, a Molecule scenario and a test's image build SHALL run
across every worktree on the machine no more than `GATEHOUSE_HEAVY_RUNS` at a time (default 1;
an unset value, a non-integer or a value below 1 is 1), the next waiting and printing who holds
the lock. Inside a run, its container scenarios and image builds SHALL take turns with each
other, so the Docker VM's peak is the largest of them and not their sum, while its lanes still
run side by side. The lock SHALL be held only by the process doing the work, and the kernel SHALL
free it the moment that process dies, with nothing left for anyone to kill or clean up. A light
run, `mix test`, `mix test.affected` without `--gate` and `mix precommit` among them, SHALL start
and finish while a heavy run holds the machine and SHALL NOT wait on one.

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
- **WHEN** the product's precommit fails during the canary
- **THEN** the ledger row and the summary say `warned`, name the failed product step, and the push proceeds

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

For each gate that the trunk pre-push hook reads with `mix gatehouse.passed GATE`, `mix gatehouse.alias.check` SHALL resolve the gate's mix alias in the product's `mix.exs`. When the gate is an alias list whose last element is not `gatehouse.passed.record GATE`, or is a single string or function, the check SHALL fail naming the product, the alias, the gate and the line to add. A gate that Gatehouse runs itself is out of scope. `mix precommit` of a product SHALL run the check as a step, and the pre-push hook's refusal for a gate with no record SHALL name the same missing step.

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
- **GIVEN** a push to `main` whose head has no recorded `prepush` pass in a product with an alias gate
- **WHEN** the pre-push hook runs
- **THEN** its refusal names the alias gate and the `gatehouse.passed.record` step, not only the missing file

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
