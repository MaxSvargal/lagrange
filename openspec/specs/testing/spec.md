# testing Specification

## Purpose
How a test is written, what it declares and how it runs, and the gates and ratchets that grade tests.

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

### Requirement: `testing/FR-047` — a test waits on the event that causes a change, and the number of polling waits only falls

The test kit SHALL let a test assert that a named telemetry event arrives,
or does not arrive, within a bound, with a handler attached for that test
alone and detached when it ends. Where a module's state change emits an
event, a test of that change SHALL wait on the event rather than poll the
rendered output or the state. The workspace watcher's debounce and commit
SHALL be driven by the file-event message it already receives, with its
clock injected, and SHALL emit an event when it commits. Each app's test
tree SHALL carry a ceiling on its polling waits (poll-helper calls and
hand-written monotonic deadlines) that a `precommit` step enforces and that
only falls.

#### Scenario: an event arrives for its test only {#testing/FR-047/S1}
- **GIVEN** two async tests that each assert the same event, and code under each that emits it once with the test's own metadata
- **WHEN** both run
- **THEN** each receives exactly its own event, and after both end no handler is attached

#### Scenario: an absent event is refuted without a poll {#testing/FR-047/S2}
- **WHEN** a test refutes an event that nothing emits, with a 200 ms bound
- **THEN** the refutation passes after one bounded receive, and no state or render is read in a loop

#### Scenario: a burst commits once, without the file system {#testing/FR-047/S3}
- **GIVEN** a workspace watcher with an injected clock and no file-system subscription
- **WHEN** the test sends it five file-event messages inside the debounce window, sends its flush message once before the window ends and once after advancing the clock past it
- **THEN** the early flush commits nothing, one checkpoint event arrives after the second naming the five paths, and the repository holds one new commit

#### Scenario: the poll ceiling holds {#testing/FR-047/S4}
- **GIVEN** an app's ceiling for polling waits at the measured count
- **WHEN** a test file adds one `Eventually` call
- **THEN** `precommit` fails naming the app, the row and both counts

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

### Requirement: `testing/FR-052` — a test spawns a tool only where the spawn is its subject, and keeps one spawned test per subject

A test module whose tests each need a git repository SHALL initialise a
repository once per module and give each test its own copy. A test of a
mix task SHALL call the task in the test's process with the shell captured,
and only one test per task SHALL run it as a nested `mix` invocation,
tagged slow. The admin console's page declaration SHALL be validated by a
pure function that compile-time checks call, so each error is testable
without compiling a module; one compile test per error kind SHALL remain.
A test of how the platform drives the model CLI's process (start, stream,
interrupt, exit) SHALL run against a scripted executable that makes no
model call; a test whose subject is what the real CLI can do SHALL stay on
the `:integration_cli` tier, run only through `mix test.live` on request.

#### Scenario: each test owns a copy of the module's repository {#testing/FR-052/S1}
- **GIVEN** a test module whose `setup_all` initialised a template repository with one commit
- **WHEN** two async tests each commit a different file to their copy
- **THEN** each copy holds its own commit only, the template is unchanged, and `git init` ran once

#### Scenario: a mix task runs in the test's process {#testing/FR-052/S2}
- **GIVEN** the mutation and the Ash-verify tasks' tests
- **WHEN** their default-tier tests run
- **THEN** each test's output arrives through the process shell, no OS `mix` process starts, and exactly one test per task, tagged slow, starts one

#### Scenario: every declaration error is a value {#testing/FR-052/S3}
- **GIVEN** a declaration with a page at a platform path, a page in an unknown group, a page declared twice, a missing module and a section under a platform section's name
- **WHEN** it is validated
- **THEN** the result lists one error per fault with the message compilation raises for it, and no module is compiled

#### Scenario: an interrupt is proved without a model {#testing/FR-052/S4}
- **GIVEN** a scripted executable standing in for the model CLI that streams a line and then waits
- **WHEN** a run using it is stopped
- **THEN** the child process exits, the run records the interrupt, and no network connection was opened

#### Scenario: the live boundary stays live {#testing/FR-052/S5}
- **WHEN** the default, reference and prepush lanes list their tests
- **THEN** no `:integration_cli` test is among them, and `mix test.live` lists the tool-boundary and interrupt live tests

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

### Requirement: `testing/FR-013` — a browser test is a smoke journey

A product test SHALL run in a real browser only as a journey marked
`smoke: true` (`verification/FR-034`). Any other test tagged `:playwright`
SHALL be refused.

#### Scenario: a browser test outside a smoke journey is refused {#testing/FR-013/S1}
- **WHEN** a test module tagged `:playwright` does not use `LagrangeWeb.Journey`
- **THEN** the form check fails, naming the file

### Requirement: `testing/FR-014` — product tests are fast by default

The default product test run SHALL bind the engine's ports to their fakes
and SHALL need no service but one Postgres. A test that needs Docker, a
sandbox, the network or a real model SHALL carry its tier's tag, and the
default run SHALL exclude it. A suite run SHALL write each test file's wall
time. A file over two seconds with no `slow:` reason SHALL be reported
after the suite, and each app's count of slow files SHALL have a ceiling
that only goes down. Each app's single-invocation wall clock SHALL be
recorded as a budget that only goes down. A run over the budget by more
than a fifth SHALL be reported with its slowest files. A speed finding
SHALL NOT fail the run.

#### Scenario: a slow file without a reason is reported {#testing/FR-014/S1}
- **WHEN** the timing report holds a file that took three seconds and carries no `slow:` reason
- **THEN** the speed check reports the file and its time, and the run does not fail

#### Scenario: an untagged test that reaches the network is refused {#testing/FR-014/S2}
- **WHEN** a product test with no tier tag opens a connection to a host outside the test's own endpoint and database
- **THEN** the test fails, naming the host

#### Scenario: a run over budget names its slowest files {#testing/FR-014/S3}
- **WHEN** an app's recorded budget is 100 seconds and a run takes 130
- **THEN** the speed check reports the five slowest files and their times, and the run does not fail

### Requirement: `testing/FR-015` — product tests give the same outcome every run

The rules of `testing/FR-009` SHALL hold for product test trees:
- no test sleeps;
- each `async: false` states its reason;
- each app's synchronous count has a ceiling that only goes down.

`prepush` SHALL run the repeat check over the product test files it selects,
and SHALL fail on any test whose outcome differed between seeds.

#### Scenario: a sleeping product test is refused {#testing/FR-015/S1}
- **WHEN** a product test file calls `Process.sleep`
- **THEN** the determinism check fails, naming the file and line

#### Scenario: an order-dependent product test fails prepush {#testing/FR-015/S2}
- **WHEN** the selected product tests hold one whose outcome depends on the seed
- **THEN** the repeat step fails, naming that test and a failing seed

### Requirement: `testing/FR-027` — a test module declares the resources it shares

An `async: true` test module SHALL be able to declare the resources it shares
with other modules of the same run by name, each claimed as one unit or as the
whole resource. Before the module's first test the run SHALL grant all of its
claims together, holding each resource to its capacity, and SHALL keep them
until the module's last test has ended or its process has died. A module whose
claims do not fit SHALL wait, and SHALL NOT hold any part of its claim while
it waits. A waiting claim SHALL NOT delay a later claim that fits, except that
units of a resource SHALL be held back for the oldest waiting exclusive claim
on it, so that claim is granted once the resource's current holders end. A
name that is not a declared resource SHALL fail the module, naming the
declared resources. One run SHALL be able to set a resource's capacity
without editing a file.

#### Scenario: claims beyond capacity wait {#testing/FR-027/S1}
- **GIVEN** a resource of capacity 2 and three modules that each claim one unit of it
- **WHEN** the three start at once
- **THEN** two hold it at the same time and the third starts only after one of them has ended

#### Scenario: an exclusive claim holds the whole resource {#testing/FR-027/S2}
- **GIVEN** a module holding one unit of a resource
- **WHEN** another module claims that resource exclusively
- **THEN** it starts only after the first has ended, and no module claiming a unit starts while it holds the resource

#### Scenario: claims on two resources do not deadlock {#testing/FR-027/S3}
- **GIVEN** two resources of capacity 1 and two modules that each claim both, named in opposite orders
- **WHEN** the two start at once
- **THEN** both finish, one after the other

#### Scenario: a dead holder releases {#testing/FR-027/S4}
- **WHEN** a module's process dies while it holds a claim
- **THEN** a waiting module is granted it

#### Scenario: an undeclared resource is refused {#testing/FR-027/S5}
- **WHEN** a module claims a name that is not a declared resource
- **THEN** the module fails before its first test, naming the declared resources

#### Scenario: a data-case module holds its claim while its tests run {#testing/FR-027/S6}
- **WHEN** a module on the data case declares an exclusive claim
- **THEN** none of that resource is free while its tests run

#### Scenario: a plain-case module holds its claim while its tests run {#testing/FR-027/S7}
- **WHEN** a module on the plain case with the shares kit declares an exclusive claim
- **THEN** none of that resource is free while its tests run

#### Scenario: a blocked claim does not hold back a free resource {#testing/FR-027/S8}
- **GIVEN** resource A fully held, a module waiting for a unit of A, and resource B free
- **WHEN** a later module claims a unit of B
- **THEN** the later module is granted B at once, while the first keeps waiting

#### Scenario: an exclusive claim is not starved by later unit claims {#testing/FR-027/S9}
- **GIVEN** a resource of capacity 2 with one unit held, and a module waiting to claim it exclusively
- **WHEN** later modules keep claiming single units of it
- **THEN** none of them is granted a unit until the exclusive claim has been granted and released

### Requirement: `testing/FR-028` — a machine-global module's serial reason names a declared resource

A product test module tagged `:machine_global` that is `async: false` SHALL
carry a `# Sync:` reason that begins with one or more declared resource names.
The product-tests check SHALL refuse a free-text reason, naming the file and
line, and SHALL refuse a module that declares shared resources without
reaching the claim. The number of `async: false` machine-global modules SHALL
be held by a ceiling that only falls.

#### Scenario: a free-text reason is refused {#testing/FR-028/S1}
- **WHEN** a machine-global module is `async: false` under `# Sync: writes to the cluster`
- **THEN** the product-tests check fails, naming the file and line and the declared resources

#### Scenario: a declared reason passes {#testing/FR-028/S2}
- **WHEN** a machine-global module is `async: false` under `# Sync: app_env -- the endpoint is started once per node`
- **THEN** the product-tests check reports nothing for it

#### Scenario: the serial count only falls {#testing/FR-028/S3}
- **WHEN** a change makes one more machine-global module `async: false` than the ceiling holds
- **THEN** the product-tests check fails, naming the module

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

### Requirement: `testing/FR-040` — an engine test settles a run on a fake clock it advances, never on wall time, unless it asks for the real clock

The engine test kit SHALL drive a run on a fake clock unless the test opts
out. When only snoozed or scheduled jobs are left, the kit SHALL advance the
fake clock to the earliest job's scheduled time and drain again, until the
run ends, opens a gate or reaches the test's `until` bound. No settle step
SHALL sleep, poll on a timer or read the wall clock. A test that binds or
advances the fake clock itself SHALL keep control of every advance: its
drive stops at the timer. A test that declares the real clock SHALL settle
on wall time within its bound, as before this requirement.

#### Scenario: a snoozing stage settles without waiting {#testing/FR-040/S1}
- **GIVEN** a pipeline whose second stage snoozes for 60 seconds before it runs
- **WHEN** a test that set no clock option drives the run
- **THEN** the run ends, the second stage ran once, the fake clock reads 60 seconds past the start, and the drive took under one second of wall time

#### Scenario: the outcome does not follow the machine's load {#testing/FR-040/S2}
- **GIVEN** the pipeline of S1 and a scheduler that delays every process by up to 200 ms at random
- **WHEN** the drive runs 20 times
- **THEN** each run ends in the same state with the same stage order

#### Scenario: a test that owns the clock stops at the timer {#testing/FR-040/S3}
- **GIVEN** a test that binds the fake clock itself
- **WHEN** it drives the run of S1
- **THEN** the drive stops with `stop: :timer` and the second stage has not run, until the test advances the clock 60 seconds and drives again

#### Scenario: the real clock is a declared choice {#testing/FR-040/S4}
- **GIVEN** a test module that declares `real_clock: true` and a stage that snoozes for 50 ms
- **WHEN** it drives the run
- **THEN** no fake clock is bound, the run ends, and the drive took at least 50 ms of wall time

### Requirement: `testing/FR-041` — the engine's run path reads the time only through the engine clock

The engine package and the stage modules a run executes SHALL read the
current time only through the engine clock, so a bound fake clock reaches
every time the run path reads. A `precommit` step SHALL fail on a direct
wall-clock call in those trees, naming the file, the line and the engine
clock's function to use. The engine clock's own module is the one place
that reads the wall clock.

#### Scenario: a direct call is refused {#testing/FR-041/S1}
- **GIVEN** a stage module under the engine's run path with a new `DateTime.utc_now()` call
- **WHEN** `precommit` runs
- **THEN** it fails naming the file, the line and `Engine.Clock.now/0`

#### Scenario: the run path is clean {#testing/FR-041/S2}
- **WHEN** the engine package and the stage modules a run executes are searched for direct wall-clock calls
- **THEN** only the engine clock's module holds one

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

### Requirement: `testing/FR-029` — a process started for a test runs as that test and ends with it

Every process started on a test's behalf SHALL read that test's sandbox
connection, configuration overrides, port bindings and share claims, with
no lookup written in the test or in the process's module. On a test's
behalf means:
- a `Task` or a `GenServer` started by the test or by a process already
  running as the test;
- an Oban job the test or such a process enqueued, when it is performed;
- a LiveView mounted from a conn the test built.

When the test ends, each such process still alive SHALL be drained or
stopped before the test's connection is checked in, and each one stopped
SHALL be logged once, naming its module and the test. No process SHALL
raise an ownership error for a test that has ended. A build for `:prod`
SHALL contain no owner lookup.

#### Scenario: a task and a server read the test's world {#testing/FR-029/S1}
- **GIVEN** two async tests that bind different fakes to one port and set one config key to different values
- **WHEN** each starts a `Task`, and that task starts a `GenServer` that reads the key, the binding and a row the test wrote
- **THEN** each server reads its own test's value, fake and row

#### Scenario: a job reads the test that enqueued it {#testing/FR-029/S2}
- **GIVEN** an async test that sets a config key and enqueues a job reading it and a row the test wrote
- **WHEN** the job is performed
- **THEN** it reads the test's value and row

#### Scenario: a mounted LiveView reads the test's world {#testing/FR-029/S3}
- **GIVEN** an async test that binds a fake port and builds a conn
- **WHEN** a LiveView mounted from that conn reads a row the test wrote and calls the port
- **THEN** it reads the row and reaches the test's fake

#### Scenario: a process left running is stopped and named {#testing/FR-029/S4}
- **GIVEN** a test that starts a process which keeps querying after the test's last assertion
- **WHEN** the test ends and the next test starts
- **THEN** the process is stopped before the connection is checked in, one log line names its module and the ended test, and no ownership error is raised

#### Scenario: no owner lookup in production {#testing/FR-029/S5}
- **WHEN** the platform is compiled for `:prod`
- **THEN** no module contains the owner lookup, and no job's meta carries an owner

#### Scenario: no hand-written lookup is left {#testing/FR-029/S6}
- **WHEN** the `lib` trees of the apps and packages are searched for a read of `$callers` or `$ancestors`
- **THEN** only the owner lookup reads them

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

### Requirement: `testing/FR-038` — a guarded transition is tested for one winner under concurrent callers without a hand-written test

For each action a resource guards with `RequireState`, a suite that uses the
transitions kit on that resource SHALL derive a test that runs concurrent
callers of the action from the guarded state and asserts one success, with
every other caller refused naming the state. The engine kit SHALL derive the
same test for a trigger raced against a person's decision on one gate.

#### Scenario: a guarded action has one winner {#testing/FR-038/S1}
- **GIVEN** a resource with an action guarded by `RequireState` and a suite that uses the transitions kit on it
- **WHEN** the suite runs
- **THEN** a derived test runs eight concurrent callers, one succeeds, seven are refused naming the guarded state, and removing the guard makes the derived test fail

#### Scenario: expiry against a decision {#testing/FR-038/S2}
- **GIVEN** a parked gate with an expiry trigger
- **WHEN** a test declares `race(:expire, :decide, one_winner: true)`
- **THEN** exactly one of the expiry and the decision changes the run, and the other is refused

### Requirement: `testing/FR-039` — a test declares its config, temp dir and telemetry handlers

A test SHALL set configuration by a `config:` tag, read through the
per-test override (`testing/FR-025`); SHALL get a temp dir by the `:tmp_dir`
tag; and SHALL attach a telemetry handler by a `telemetry:` tag that
delivers events to the test and detaches at exit. A `precommit` step SHALL
fail on an `Application.put_env` call in a test file the diff touches,
naming the file, the line and the `config:` tag.

#### Scenario: an async config tag {#testing/FR-039/S1}
- **GIVEN** two async modules that tag the same key with different values
- **WHEN** each reads the key from a process it started
- **THEN** each reads its own value

#### Scenario: a temp dir is gone after the test {#testing/FR-039/S2}
- **WHEN** a test tagged `:tmp_dir` writes a file and ends
- **THEN** the directory no longer exists

#### Scenario: a telemetry handler is scoped {#testing/FR-039/S3}
- **GIVEN** a test tagged with a telemetry event
- **WHEN** a process the test started emits the event and the test ends
- **THEN** the test received it, and no handler for that test remains attached

#### Scenario: raw put_env is refused at precommit {#testing/FR-039/S4}
- **WHEN** a test file the diff touches calls `Application.put_env`
- **THEN** the step fails naming the file, the line and the `config:` tag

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

### Requirement: `testing/FR-049` — a test declares the environment and credentials it runs with, and no test writes the node's OS environment

Runtime code SHALL read OS environment variables through one reader. Under
`:test`, the reader SHALL first consult the environment the calling test
declared, carried to every process started on that test's behalf; a
variable the test declared unset SHALL read as unset. A `:prod` build SHALL
contain no read of a test's declared environment. The model client SHALL
obtain credentials from a credential provider; the default provider SHALL
read the same variables, in the same order, as before this requirement. A
test that declares no credential provider and no credential SHALL reach no
credential. A `precommit` step SHALL fail on a test file that writes or
deletes an OS environment variable, naming the file, the line and the
declaration to use, except at enumerated sites whose subject is boot-time
configuration.

#### Scenario: two async tests see their own environment {#testing/FR-049/S1}
- **GIVEN** two async tests that declare different values for one variable, and a process each starts that reads it through the reader
- **WHEN** both run
- **THEN** each process reads its own test's value, and the node's OS environment is unchanged

#### Scenario: an offline replay reaches no credential and no network {#testing/FR-049/S2}
- **GIVEN** the node's OS environment holding a model credential, and a test that declares the empty credential provider and a stub transport
- **WHEN** the golden set replays
- **THEN** the replay passes, no credential is read, and no socket is opened

#### Scenario: a person's credential resolves as before {#testing/FR-049/S3}
- **GIVEN** each combination of the operator credential, an organisation key and the delegated dev grant set in the environment
- **WHEN** the default provider resolves the credential for a run
- **THEN** it returns the same credential the lookup returned before this requirement

#### Scenario: production holds no test environment read {#testing/FR-049/S4}
- **WHEN** the platform is compiled for `:prod`
- **THEN** no module contains a read of a test's declared environment

#### Scenario: a raw OS env write is refused {#testing/FR-049/S5}
- **GIVEN** a test file outside the enumerated sites with a new `System.put_env/2` call
- **WHEN** `precommit` runs
- **THEN** it fails naming the file, the line and `with_env/1`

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

### Requirement: `testing/FR-050` — a flipping test is quarantined with an owner and a date, outside the blocking lanes, under a ceiling on count and age

A test MAY be tagged as quarantined with an owner and a date. A
quarantined test SHALL NOT run in any lane that can fail a push, and SHALL
run in a report-only lane that prints its outcome. A `precommit` step SHALL
fail when a quarantine tag lacks an owner or a date, when its date is more
than 14 days old, when an app's quarantined count exceeds that app's
ceiling, or when a push both changes a test and quarantines it. The
ceiling SHALL only fall. The duration recorder SHALL record each test's
time as well as each file's.

#### Scenario: a quarantined flip does not block a push {#testing/FR-050/S1}
- **GIVEN** a test tagged quarantined with an owner and today's date, that fails under one seed
- **WHEN** `product_repeat` and `test.affected` run
- **THEN** both pass, and the report-only lane prints the test, its owner, its date and its failure

#### Scenario: an old or ownerless tag is refused {#testing/FR-050/S2}
- **GIVEN** one quarantine tag dated 15 days ago and one with no owner
- **WHEN** `precommit` runs
- **THEN** it fails naming each test and what the tag lacks

#### Scenario: the count is capped {#testing/FR-050/S3}
- **GIVEN** an app's quarantine ceiling at its current count
- **WHEN** one more test is quarantined in that app
- **THEN** `precommit` fails naming the app, the row and both counts

#### Scenario: each test has a duration {#testing/FR-050/S4}
- **WHEN** a file with three tests runs under the recorder
- **THEN** the duration store holds the file's time and each of the three tests' times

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

The `package_surface` step SHALL fail on:
- an entry without a doc or an example;
- a hygiene rule whose replacement names no entry;
- a line a diff adds to a product test that calls a kit module that is not
  on the surface.

#### Scenario: the surface lists each entry with its practice and example {#testing/FR-055/S1}
- **WHEN** the kit's surface is listed
- **THEN** it holds the data case, the conn case, `with_config/2`, `with_env/1`, the clock's `freeze/1` and `advance/1`, `assert_event/2` and `refute_event/2`, `stub_port/2` and `expect_port/3`, `seed!/2`, the quarantine tag and `start/1`, each with a practice anchor, the hygiene rules it replaces and an example path that exists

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

### Requirement: `testing/FR-066` — a share can hold across a machine's runs

A resource of `testing/FR-027` SHALL be declarable as machine-wide with a
capacity. A machine-wide resource SHALL hold that capacity across every run
on the machine that declares it, so that no more claims hold it at once than
its capacity, whichever runs they belong to. A claim SHALL wait while the
machine's units are taken and SHALL be granted when a holder in any run ends.
A unit held by a run whose OS process is gone SHALL be free.

#### Scenario: two runs share one machine-wide unit {#testing/FR-066/S1}
- **GIVEN** a machine-wide resource of capacity 1 declared by two runs
- **WHEN** a module of each run claims it at once
- **THEN** one holds it and the other starts only after the first has ended

#### Scenario: a dead run's unit is free {#testing/FR-066/S2}
- **GIVEN** a machine-wide resource of capacity 1 whose unit is recorded for an OS process that is gone
- **WHEN** a module claims it
- **THEN** the claim is granted

### Requirement: `testing/FR-067` — a test settles stage work through the kit, which waits through the shared stage cap on its own run only

A test or a test helper SHALL settle a run's stage work through the
engine test kit. It SHALL NOT drain the stage queue itself.

The kit's settle SHALL behave as follows:
- It runs a stage job that was snoozed because the node's stage cap was
  full once a slot frees, within the test's deadline.
- It treats the run as settled only when that run's own stages and jobs
  are done, whatever other tests' stages are doing.
- When the deadline passes, it fails naming the run, its state and the
  jobs left.

Hand drains of the stage queue in app test trees SHALL be counted, and the
count SHALL have a ceiling that only goes down. A test whose subject is the
queue itself keeps its drain with a stated reason.

#### Scenario: a full cap does not change the outcome {#testing/FR-067/S1}
- **GIVEN** another process holds both of the node's stage slots for 2 seconds
- **WHEN** a test starts a one-stage run and settles it through the kit
- **THEN** the run ends with its stage run once, and the settle returns once a slot frees, without the test retrying

#### Scenario: another test's stage does not hold the settle {#testing/FR-067/S2}
- **GIVEN** a stage owned by another test that keeps running for 10 seconds
- **WHEN** a test settles its own one-stage run through the kit
- **THEN** the settle returns as soon as that run's stage is done, well before the other stage ends

#### Scenario: a new hand drain is reported {#testing/FR-067/S3}
- **WHEN** an app test file adds a drain of the stage queue
- **THEN** precommit reports the hand-drain count above its ceiling, naming the file and line

### Requirement: `testing/FR-068` — a stage a test started ends with the test, and no test stops another test's stages

When a test ends, every stage process it started, directly or through a
process running as the test, SHALL be stopped before the next test
starts. No test or test helper SHALL stop every stage process on the node.

#### Scenario: a left-running stage frees its slot {#testing/FR-068/S1}
- **GIVEN** a test that starts two stages which keep running after its last assertion
- **WHEN** the test ends and the next test starts a run
- **THEN** both slots are free for the next test, and no stage of the ended test is alive

#### Scenario: stopping every stage is refused {#testing/FR-068/S2}
- **WHEN** a test file stops each child of the node's stage supervisor
- **THEN** precommit fails naming the file and line, and points to stopping the stages the test started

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

### Requirement: `testing/FR-078` — a template database is built from the platform

The platform package SHALL provide the files that name a template
database and the command that builds it. A suite outside the app builder
SHALL build its template database from them without naming a path in the
app builder.

#### Scenario: a second product's suite builds its template without the builder {#testing/FR-078/S1}
- **WHEN** a product's test helper starts the kit with the platform's template files and build
- **THEN** the template holds the platform's tables, a test reads a tenant table through the product's repository, and no template file or build directory is under `apps/axonn`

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

### Requirement: `testing/FR-081` — every serial test module gives a reason from a closed list, and their number only falls

An `async: false` test module in any test tree of the repository SHALL carry
a `# Sync:` line whose reason begins with a declared shared resource
(`testing/FR-027`) or one of the intrinsic reasons: `compiles_modules` (it
defines modules in the node's code server), `node_cwd` (it changes the node's
working directory), `production_host` (it grades the one production host).
The test check SHALL refuse any other reason, naming the file and line and
listing the accepted ones. The number of `async: false` modules across all
trees SHALL be held by a ceiling that only falls, reported per tree; an
overflow is a finding and SHALL NOT fail the check (`testing/FR-059`).

#### Scenario: a free-text reason is refused {#testing/FR-081/S1}
- **WHEN** a package test module is `async: false` with `# Sync: fails when run async`
- **THEN** the check fails naming the file and line and the accepted reasons

#### Scenario: an intrinsic reason passes {#testing/FR-081/S2}
- **WHEN** a module that defines fixture modules at runtime is `async: false` with `# Sync: compiles_modules`
- **THEN** the check passes it

#### Scenario: a new serial module over the ceiling is reported {#testing/FR-081/S3}
- **WHEN** a module with an accepted reason is added to a tree already at its ceiling
- **THEN** the check reports a finding naming the tree, the count and the ceiling, and exits 0 for it

### Requirement: `testing/FR-082` — a call into a process the application started runs as the calling test

When a test, or a process running as a test (`testing/FR-029`), calls a
long-lived process the application started, that process SHALL read the
calling test's configuration overrides and port bindings while it handles
that call, and the test's sandbox connection for any query it makes during
the call. Between calls, and for calls from other tests, it SHALL read its
own defaults or the other caller's. A build for `:prod` SHALL contain no
such lookup.

#### Scenario: two async tests reach one launcher with different drivers {#testing/FR-082/S1}
- **GIVEN** two async tests that bind different fake drivers for the application's launcher
- **WHEN** each asks the launcher to start a sandbox at the same time
- **THEN** each request reaches its own test's fake driver, and neither sees the other's

#### Scenario: a production build has no lookup {#testing/FR-082/S2}
- **WHEN** the platform is compiled for `:prod`
- **THEN** no long-lived process module contains the call-scoped owner lookup

### Requirement: `testing/FR-083` — a test that commits cleans up only the tenants it created

A test that runs outside the SQL sandbox so that its transactions commit
SHALL create its own tenants and, when it ends, SHALL delete only rows that
belong to those tenants, and rows it created that belong to no tenant,
by key. It SHALL NOT truncate or delete rows it did not create. Such a test
SHALL be able to run beside async sandboxed tests.

#### Scenario: a concurrency test runs beside an async test {#testing/FR-083/S1}
- **GIVEN** an async sandboxed test reading its own tenant's rows, and a committing concurrency test racing two writers on its own tenant
- **WHEN** both run at the same time
- **THEN** both pass, and after the concurrency test ends no row of its tenants remains and every row of other tenants does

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

#### Scenario: a leaking read fails {#testing/FR-296/S1}
- **WHEN** a resource's read action loses the tenant filter
- **THEN** the helper fails naming that resource and action

#### Scenario: an isolated domain passes {#testing/FR-296/S2}
- **WHEN** every isolated resource's actions keep the tenant
- **THEN** the helper passes and lists any skipped resource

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

#### Scenario: a table without a policy fails {#testing/FR-304/S1}
- **WHEN** a tenant resource opts out of the transformer
- **THEN** the gate fails naming its table

#### Scenario: an orphan policy fails {#testing/FR-304/S2}
- **WHEN** a migration keeps a policy for a table no resource declares
- **THEN** the gate fails naming the policy

#### Scenario: the helper runs with RLS on {#testing/FR-304/S3}
- **WHEN** `LagrangeTestKit.TenantIsolation.assert_isolated/2` runs
- **THEN** row-level security is enabled on every tenant table for its duration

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

### Requirement: `testing/FR-902` — every test lane passes its share of the cases

Every `mix test` lane the runner starts SHALL pass `--max-cases`, its own or
the budget's share, so the lanes that run at once add up to the budget's
cases.

#### Scenario: a single lane carries the cap {#testing/FR-902/S1}
- **WHEN** a table's `:single` lanes are run
- **THEN** each lane's command carries `--max-cases`, and the shares of the lanes at once add up to at most the budget's cases

### Requirement: `testing/FR-903` — a seed-repeat run holds a unit per test VM and compiles once

Each seeded `mix test` run of `package_repeat` and `product_repeat` SHALL
hold a unit of the shared pool, and a directory SHALL compile once per repeat
step.

#### Scenario: many changed packages stay within the pool {#testing/FR-903/S1}
- **WHEN** `package_repeat` runs over six changed packages with three seeds each and a pool of two units
- **THEN** no more than two `mix test` processes run at any moment

### Requirement: `testing/FR-904` — a runaway test VM is stopped and named

The lane runner SHALL sample the resident memory of each OS process it starts
and of that process's children, and SHALL kill one whose total passes a cap
(`GATEHOUSE_LANE_RSS_CAP`, default 4 GB). The lane SHALL fail with a message
naming the lane, its peak and the cap. The run SHALL record each lane's peak
for the budget.

#### Scenario: a lane over the cap fails naming it {#testing/FR-904/S1}
- **WHEN** a lane's process grows past a 100 MB cap
- **THEN** it is killed and the run fails naming the lane, its peak and the cap

### Requirement: `testing/FR-905` — a test run leaves the checkout as it found it

A lane run SHALL compare `git status --porcelain --ignored` before and after
and fail naming each new path, build output and ExUnit `tmp/` roots aside. It
SHALL fail on a symlink made during the run under a lane's `tmp/` that points
into the checkout, and remove an older one, reporting it.

#### Scenario: a stray file fails the run {#testing/FR-905/S1}
- **WHEN** a lane writes a new file into the checkout outside `tmp/` and `_build/`
- **THEN** the run fails naming that path

#### Scenario: a link back into the checkout fails the run {#testing/FR-905/S2}
- **WHEN** a lane leaves a symlink under its `tmp/` pointing at the checkout root
- **THEN** the run fails naming the link

### Requirement: `testing/FR-906` — a test database server of a run's own stays small

A test database server started for one run SHALL get a tmpfs of at most
1.5 GB, smaller when the Docker VM is small, and 128 MB of shared memory. The
machine-global lane SHALL split into at most two partitions, each with a
server of its own.

#### Scenario: an own server's docker args carry the small tmpfs {#testing/FR-906/S1}
- **WHEN** the docker arguments of a run's own server are built
- **THEN** the tmpfs is at most 1.5 GB and the shm is 128 MB

### Requirement: `testing/FR-907` — a test builds a linked tree outside the checkout

A test that links files into a tree SHALL build that tree under the system
temp directory and remove it when it ends. A test-hygiene row SHALL refuse a
new `File.ln_s` or `File.ln_s!` in a test file the `link` seam does not list
with its reason.

#### Scenario: a new link in a test fails the rule {#testing/FR-907/S1}
- **WHEN** a test file the `link` seam does not list gains a `File.ln_s!` call
- **THEN** the rule names its file and line and the replacement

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

### Requirement: `testing/FR-919` — a row that covers nothing fails the gate

The `source_rules` gate step SHALL report a row of
`ops/baselines/old_names.tsv` that covers no tracked line, so a renamed value
cannot leave a row behind that would excuse its return.

#### Scenario: a dead row is reported {#testing/FR-919/S1}
- **WHEN** a row's glob and pattern match no line
- **THEN** the step reports that row by its line in the allowlist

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

The lane runner SHALL seed a package's test build only from a dependency build that holds its `ebin/<dep>.app`. A copy SHALL land whole or not at all. A copy that fails SHALL NOT fail the step, and SHALL leave the package to compile that dependency.

#### Scenario: a build another step is still compiling {#testing/FR-934/S1}
- **WHEN** the only source for a dependency has `ebin` but no `.app` yet
- **THEN** seeding leaves the package without that dependency's build

#### Scenario: a copy that fails {#testing/FR-934/S2}
- **WHEN** a file of the source cannot be read during the copy
- **THEN** seeding returns, and the package's build holds neither the dependency nor a partial copy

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

### Requirement: `testing/FR-937` — a machine-wide share refuses a whole claim

A module SHALL NOT claim a machine-wide resource with `:exclusive`, because taking every unit at once starves against the other runs on the machine. The refusal SHALL name the share. It SHALL come before the claim waits, and when the kit's hook sees the declaration, as the module loads. A claim of units on the same share SHALL still be granted.

#### Scenario: a declaration fails its file as it loads {#testing/FR-937/S1}
- **WHEN** a module using the shares kit or the kit's data or conn case declares `shares: [name: :exclusive]` on a machine-wide resource
- **THEN** compiling it raises, naming the share

#### Scenario: a claim is refused without waiting {#testing/FR-937/S2}
- **GIVEN** a machine-wide resource with a unit held
- **WHEN** another process claims it with `:exclusive`
- **THEN** the claim raises at once, naming the share, and takes no unit

#### Scenario: other claims stand {#testing/FR-937/S3}
- **WHEN** a module declares a unit of a machine-wide resource, or `:exclusive` on a resource of its own run
- **THEN** the module compiles and its claim is granted

### Requirement: `testing/FR-1009` — a fresh checkout's first test run has its dependencies

A product's `test`, `precommit` and `prepush` aliases SHALL each start by
fetching the dependencies of the alias's environment when the product's
`mix.lock` names a dependency the deps directory lacks, and SHALL fetch
nothing otherwise. A generated app SHALL get the step, and the kernel's
upgrade SHALL add it to an existing product's aliases.

#### Scenario: the first test run after a dev fetch {#testing/FR-1009/S1}
- **GIVEN** a product whose only path to `lazy_html` is a Lagrange package's `only: :test` declaration, in a checkout where only `mix deps.get` has run
- **WHEN** `mix test` runs
- **THEN** `lazy_html` is fetched and the suite runs, with no `MIX_ENV=test mix deps.get` by hand

#### Scenario: a complete checkout fetches nothing {#testing/FR-1009/S2}
- **WHEN** every dependency the lock names is in the deps directory and `mix test` runs
- **THEN** no fetch runs

#### Scenario: the bump adds the step {#testing/FR-1009/S3}
- **WHEN** the kernel's upgrade runs on a product whose `test`, `precommit` and `prepush` aliases lack the step
- **THEN** each alias starts with it, and a second run changes nothing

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

### Requirement: `testing/FR-924` — a check that could not run is not a pass

A check that blocks SHALL fail when it could not reach its verdict, and name what stopped it. A report-only check that could not reach its verdict SHALL report it as `warned` or `skipped`, never `ok`. A gate configuration that names a path or glob matching nothing SHALL fail.

#### Scenario: a boundary check that cannot compile {#testing/FR-924/S1}
- **WHEN** a package fails to compile under the boundary check
- **THEN** the step fails and names the package

#### Scenario: a missing tool {#testing/FR-924/S2}
- **WHEN** the `openspec` CLI is absent during validation
- **THEN** the step fails and names the CLI

#### Scenario: a dead path {#testing/FR-924/S3}
- **WHEN** a gate names a baseline file that does not exist, or a glob matching no file
- **THEN** the step fails and names that entry

### Requirement: `testing/FR-925` — the push gate does not depend on one machine's hook

A checkout's hook path SHALL be checkable, and a path that is absolute or leads outside that checkout SHALL be a finding.

#### Scenario: a hook from another checkout {#testing/FR-925/S2}
- **WHEN** a checkout's hook path points into another checkout
- **THEN** the hook check fails and names both paths

### Requirement: `testing/FR-926` — a test that commits does not run async

A test module that commits to the shared database SHALL NOT be async. The
exception is a file a gate's seam names as the proof or the test kit's example of
`testing/FR-083`, which runs beside async sandboxed tests.

#### Scenario: an async test that commits {#testing/FR-926/S1}
- **WHEN** a test module with `async: true` uses a known way of committing past the sandbox
- **THEN** the gate fails and names the module

### Requirement: `testing/FR-933` — a container a gate removes takes its volumes with it

A gate or test harness that removes a container SHALL remove the anonymous
volumes the container's image declares with it. A Postgres image declares one,
and a removal that keeps it leaves about 70 MB on the disk for every run.

#### Scenario: a removal that keeps the volumes {#testing/FR-933/S1}
- **WHEN** framework code or a script runs `docker rm` without `-v`
- **THEN** the gate fails and names the line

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

### Requirement: `testing/FR-1002` — installing the gates points git at their hooks

`mix gatehouse.install` SHALL add `gatehouse.githooks` to the product's
`setup` alias and run it. It SHALL keep a `core.hooksPath` that names a
directory outside any gatehouse's `priv/githooks`.

#### Scenario: a fresh install {#testing/FR-1002/S1}
- **WHEN** `mix gatehouse.install` runs in a checkout with no `core.hooksPath`
- **THEN** `core.hooksPath` names the gatehouse's `priv/githooks` relative to the top level, and the `setup` alias holds `gatehouse.githooks`

#### Scenario: a product's own hooks {#testing/FR-1002/S2}
- **WHEN** `core.hooksPath` names `.githooks` and `mix gatehouse.install` runs
- **THEN** `core.hooksPath` still names `.githooks`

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

### Requirement: `testing/FR-1043` - a push to main that removes a package a product still names is refused

Before a push to main, when the pushed range deletes or renames a
directory under `packages/`, the gate SHALL read the `mix.exs` files of
each product in the canary file and SHALL refuse the push when one of
them names the removed package as a dependency. The refusal SHALL name
the product, the file and line, the package and the commit that removed
it. The check SHALL read the products' dependency lists without
building them. A product that cannot be fetched SHALL be reported as
unchecked and SHALL NOT refuse the push. A range that removes no
package SHALL skip the check.

#### Scenario: a removed package a product still names {#testing/FR-1043/S1}
- **GIVEN** a pushed range whose commit deletes `packages/lagrange_platform`, and a canary product whose `apps/app/mix.exs` lists `{:lagrange_platform, ...}`
- **WHEN** the pre-push to main runs
- **THEN** the push is refused naming the product, `apps/app/mix.exs` and its line, `lagrange_platform` and the commit

#### Scenario: no product names it {#testing/FR-1043/S2}
- **GIVEN** a pushed range that deletes a package no canary product lists
- **WHEN** the pre-push to main runs
- **THEN** the check passes and names the package as unused by every product

#### Scenario: a product out of reach {#testing/FR-1043/S3}
- **GIVEN** the range of S1 and a canary product that cannot be fetched
- **WHEN** the pre-push to main runs
- **THEN** that product is reported as unchecked, and the push is refused only for the products the check could read

### Requirement: `testing/FR-1044` - a change that breaks a product without a Breaking entry is named

When the canary reports a product failing at the pushed head, it SHALL
name each package that the pushed range changed whose `CHANGELOG.md`
gained no line under a `### Breaking` heading in that range. A failing
product with every changed package's Breaking entry present SHALL be
reported as before.

#### Scenario: a breaking change without its entry {#testing/FR-1044/S1}
- **GIVEN** a pushed range that changes `packages/gatehouse_openspec/lib` and adds no line under `### Breaking` in its `CHANGELOG.md`, and a canary product whose precommit fails at the head
- **WHEN** the canary runs
- **THEN** its report names `gatehouse_openspec` as missing a Breaking entry, beside the product's failing step

#### Scenario: the entry is there {#testing/FR-1044/S2}
- **GIVEN** the range of S1 adding a line under `### Breaking` in `packages/gatehouse_openspec/CHANGELOG.md`
- **WHEN** the canary runs
- **THEN** its report names the failing product and step, and no missing entry

### Requirement: `testing/FR-1052` - the package surface step reuses what an unchanged file told it

`package_surface` SHALL derive each file's facts in one parse and one
walk, keep them in the gate's content-keyed source cache, and read them
back for a file whose content and scanning module are unchanged. Its
findings SHALL be the findings it reports without the cache.

#### Scenario: a second run parses nothing {#testing/FR-1052/S1}
- **GIVEN** a fixture repository of two packages, one naming the other's export, after one `package_surface` run
- **WHEN** the step runs again with no file changed
- **THEN** no file is parsed and the findings equal the first run's

#### Scenario: an edited file is read again {#testing/FR-1052/S2}
- **GIVEN** the fixture of S1 after one run
- **WHEN** the consumer file stops naming the export and the step runs again
- **THEN** only that file is parsed and the export is reported unused

### Requirement: `testing/FR-1054` - the boundary step reports a violation without a forced recompile

`boundary.packages` SHALL report every Boundary violation of a package
whose build is current, without recompiling the package's unchanged
modules, and SHALL report the same violations as a forced recompile.

#### Scenario: a violation in an unchanged module {#testing/FR-1054/S1}
- **GIVEN** a fixture package compiled once, with a module that calls another boundary's private module
- **WHEN** `boundary.packages` runs with no source changed since that compile
- **THEN** it fails naming the module and the call, and no module of the package is recompiled

#### Scenario: no build yet {#testing/FR-1054/S2}
- **GIVEN** the fixture package of S1 with no `_build`
- **WHEN** `boundary.packages` runs
- **THEN** it compiles the package and fails naming the same module and call

### Requirement: `testing/FR-1111` - a pass proven in another checkout is imported when its tree is this one's

`mix gatehouse.passed.import <gate> <commit> --from <ssh-target>:<checkout-path>` SHALL read the remote `_build/<gate>.passed` and SHALL append a row for `commit` to the local `_build/<gate>.passed`, with a fourth column `from:<ssh-target>`, only when the remote row's tree equals the local tree of `commit` and the local tree has no tracked change at that commit. It SHALL otherwise exit 1 naming the reason (no row for the commit, a tree mismatch, a dirty tree, or the failed ssh read) and write nothing. `mix gatehouse.passed` SHALL accept a row of three or four columns alike, and its refusal SHALL name the import.

#### Scenario: a remote pass of this tree {#testing/FR-1111/S1}
- **GIVEN** a clean checkout at commit C and a remote record holding `prepush`, C and C's tree
- **WHEN** the import runs
- **THEN** the local record holds that row with `from:<target>` and `mix gatehouse.passed prepush C` exits 0; a remote with no row for C, or an ssh failure, exits 1 and writes nothing

#### Scenario: a tree mismatch {#testing/FR-1111/S2}
- **GIVEN** a remote row for C whose tree differs from C's local tree
- **WHEN** the import runs
- **THEN** it exits 1 naming the mismatch and the local record holds no row for C

#### Scenario: a dirty local tree {#testing/FR-1111/S3}
- **GIVEN** a tracked file changed since C
- **WHEN** the import runs
- **THEN** it exits 1 before reading the remote and writes nothing

#### Scenario: old records {#testing/FR-1111/S4}
- **GIVEN** a local record row of three columns, and another of four
- **WHEN** `mix gatehouse.passed` asks about C
- **THEN** both are accepted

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

### Requirement: `testing/FR-1119` - precommit runs the whole-tree guards a diff can break

`mix precommit` SHALL run every `ops/test` file that declares `@moduletag closure: :tree` when the diff touches a source the tree key covers and the file's key holds no recorded pass, SHALL record the pass it gets, and SHALL run none of them otherwise. A whole-tree guard that reads the package trees SHALL declare the tag.

#### Scenario: a package edit selects the guards {#testing/FR-1119/S1}
- **GIVEN** a recorded pass for each `closure: :tree` file in `ops/test`
- **WHEN** a file under `packages/*/lib` changes
- **THEN** the guards named `package_tests_test.exs` and `package_names_its_dependencies_test.exs` have no recorded pass and the step selects them

#### Scenario: an unchanged tree runs none {#testing/FR-1119/S2}
- **GIVEN** every `closure: :tree` file in `ops/test` has a recorded pass under its current key
- **WHEN** `mix precommit` runs
- **THEN** the step selects no file

#### Scenario: the step is scoped to the sources {#testing/FR-1119/S3}
- **GIVEN** a diff touching only `docs/`
- **WHEN** `mix precommit` plans its steps
- **THEN** `tree_guards` is unaffected by the diff, and it is affected by a diff touching `packages/lagrange_engine/lib`

### Requirement: `testing/FR-1053` - a no-op compile rewrites no build file

A `mix compile` at the repository root with no source, configuration
or dependency changed since the last compile SHALL write no file under
`_build/` and SHALL consolidate no protocol.

#### Scenario: twice in a row {#testing/FR-1053/S1}
- **GIVEN** a workspace compiled once in the test environment
- **WHEN** `MIX_ENV=test mix compile --verbose` runs again
- **THEN** it prints no `Consolidated` line, and no file under `_build/test` has a newer modification time than before the run, except `compile.boundary_view_v2` files whose bytes are unchanged

### Requirement: `testing/FR-1033` - the commit gate runs beside the agent

A commit in a gated checkout SHALL be made without waiting for the
gate. The gate SHALL run on the new commit in the background and record
a verdict keyed by the commit's tree hash, in the one record the
hand-back and the land step also read. A further commit on top of a
commit whose verdict is red SHALL be refused, naming the red commit, its
failed steps and the first finding of each. The `readonly`,
`test_integrity` and contract guards SHALL still run before the commit
with `GATEHOUSE_ACTOR` set. When the coding loop drives the session, the
background gate SHALL NOT start, since the loop runs the gate itself.

#### Scenario: a commit returns at once {#testing/FR-1033/S1}
- **GIVEN** a fixture checkout with the plugin's hooks and a gate whose one step sleeps 30 s
- **WHEN** an agent runs `git commit`
- **THEN** the commit exists within 5 s, and within 60 s a verdict for that commit is recorded as `ok`

#### Scenario: committing over a red verdict {#testing/FR-1033/S2}
- **GIVEN** the checkout of S1 whose last commit's recorded verdict failed `format` on `lib/a.ex`
- **WHEN** the agent runs `git commit` again
- **THEN** the hook refuses it, naming the red commit, `format` and `lib/a.ex`

#### Scenario: a guard still runs first {#testing/FR-1033/S3}
- **GIVEN** the checkout of S1 and a staged edit to a file a `readonly` row protects
- **WHEN** the agent runs `git commit`
- **THEN** no commit is made, the refusal names the file and `readonly`, and the step saw `GATEHOUSE_ACTOR=agent`

#### Scenario: the loop drives the session {#testing/FR-1033/S4}
- **GIVEN** the checkout of S1 with `GATEHOUSE_LOOP` set in the session's environment
- **WHEN** the agent runs `git commit`
- **THEN** the commit is made, and no background gate starts for it

### Requirement: `testing/FR-1034` - a lane ends with a trial merge

`mix gatehouse.handback` SHALL refuse a checkout with uncommitted or
untracked work, naming the paths. Otherwise it SHALL merge the base
branch into a throwaway worktree of the lane's head, run the whole-tree
checks there, record the verdict under the merged tree's hash in the
verdict record and remove the throwaway worktree.

#### Scenario: uncommitted work {#testing/FR-1034/S1}
- **GIVEN** a lane worktree with a modified tracked file `lib/a.ex`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits non-zero, naming `lib/a.ex`, and merges nothing

#### Scenario: a break only the merge shows {#testing/FR-1034/S2}
- **GIVEN** a lane that calls a function the base has since removed, each branch green alone
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits non-zero, naming the compile error from the merged tree, and the lane's worktree is unchanged

#### Scenario: a clean merge {#testing/FR-1034/S3}
- **GIVEN** a lane whose merge with the base passes every whole-tree check
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits 0, the verdict is recorded under the merged tree's hash, and no throwaway worktree remains

### Requirement: `testing/FR-1035` - a checkout runs its own agent hooks

A Lagrange checkout SHALL carry agent settings that enable its own
plugin hooks. An agent's write to a change's `contract.yaml` SHALL be
refused with a message naming the SCR template. A session started in a
checkout that differs from the session's project directory SHALL be told
so at start, with the checkout's path.

#### Scenario: a contract write {#testing/FR-1035/S1}
- **GIVEN** a Lagrange checkout with its settings and an agent session
- **WHEN** the agent writes `openspec/changes/x/contract.yaml`
- **THEN** the write is refused, and the message names `openspec/templates/scr.md`

#### Scenario: another repository's session {#testing/FR-1035/S2}
- **GIVEN** a session whose project directory is another repository and whose working directory is a Lagrange worktree
- **WHEN** the session starts
- **THEN** the start context names both paths and says Lagrange's hooks are not active

### Requirement: `testing/FR-1036` - a lane's brief comes from its change

`mix gatehouse.brief --change <id>` SHALL print, for the contexts the
change's tasks and impact name, what `Gatehouse.Brief` prints for one
context, plus the doc rules whose paths those contexts hold. It SHALL
print nothing about other contexts.

#### Scenario: a one-context change {#testing/FR-1036/S1}
- **GIVEN** a fixture change whose tasks name only `packages/lagrange_kernel/lib/lagrange/outbox.ex`
- **WHEN** `mix gatehouse.brief --change fixture` runs
- **THEN** it prints the outbox context's layer, exports, resources and test command, and no other context's name

### Requirement: `testing/FR-1172` - a process check the tree already passed is not run again

A green `mix openspec.check` SHALL append an `openspec.check` verdict,
`status` `ok`, to the verdict record, keyed by the hash of the working
tree it checked (`Gatehouse.Gates.tree_hash/1`) and a hash of the
compiled modules the checks run from, and naming the commit where HEAD
left the base (`Gatehouse.Base.fork/2`) and the actor
(`Gatehouse.Actor.current/0`), and SHALL append none when a check
fails or when the working tree is not that tree after the run.
Before running a check, `mix openspec.check` SHALL print
`openspec.check: passed on tree <short>, nothing to rerun`, run no
check and exit 0 when the record's last `openspec.check` verdict on
the current working-tree hash is green and names the same check
build, fork commit and actor. With `--all`, a red verdict, no
verdict, another check build, fork commit or actor it SHALL run every
check over every open change, archived change and spec.
`mix prepush` SHALL run `mix openspec.check --all`.

#### Scenario: a second run on the same tree runs nothing {#testing/FR-1172/S1}
- **GIVEN** a green `mix openspec.check` recorded on the working tree
- **WHEN** `mix openspec.check` runs again on the same tree with no `--all`
- **THEN** it prints `openspec.check: passed on tree <short>, nothing to rerun`, runs no check and exits 0

#### Scenario: an edit, a failure or --all runs every check {#testing/FR-1172/S2}
- **GIVEN** a green `mix openspec.check` recorded on a tree
- **WHEN** a change's `tasks.md` is edited, or `--all` is given, or the last verdict on the tree is red or names another check build, fork commit or actor
- **THEN** every check runs, and a run whose check fails appends no verdict

#### Scenario: a broken change outside the diff still fails {#testing/FR-1172/S3}
- **GIVEN** a branch whose diff touches one change, and another open change, untouched by the diff, that holds a file no change may hold, and a green `openspec.check` verdict recorded on the tree
- **WHEN** `mix openspec.check --all` runs, as `mix prepush` runs it
- **THEN** it fails naming the other change's file

### Requirement: `testing/FR-1176` - a product in the Lagrange tree is built from the commit under test

The canary file SHALL accept a product declared by a directory of the
Lagrange checkout (`path:`) in place of a git source. The canary SHALL
copy that directory as the checkout's `HEAD` holds it into the
product's working directory under `tmp/canary/`, with no clone and no
git credentials, commit the copy in a repository of its own, and drop
the files the commit no longer holds while keeping the product's
`deps` and `_build`. It SHALL build that product with the steps,
results and `blocking:` rule of a cloned product (`testing/FR-295`),
with `LAGRANGE_PATH` set to the checkout and `GATEHOUSE_PATH` set to
the checkout's `packages` directory. The step's recorded input for such
a product SHALL be the directory's tree at `HEAD`, and the removed
package refusal (`testing/FR-1043`) SHALL read its `mix.exs` as it
reads a cloned product's. The canary file SHALL name the in-repo
example product `examples/gatehouse_phoenix` as blocking.

#### Scenario: an in-repo product builds from the commit with no clone {#testing/FR-1176/S1}
- **GIVEN** a checkout whose canary file declares `fixture: [path: "example"]`, and a file under `example/` that is not committed
- **WHEN** the canary runs, then runs again after a commit deletes a file under `example/`
- **THEN** each run prints `ok fixture test` with the Lagrange commit, the product sees `GATEHOUSE_PATH` as the checkout's `packages`, its working directory is the top of its own repository, the uncommitted file and the deleted file are absent, and `_build` stays

#### Scenario: a change to an in-repo product changes the step's input {#testing/FR-1176/S2}
- **WHEN** a commit changes a file under the product's directory
- **THEN** the canary's stamp names the directory's new tree, not the old one

#### Scenario: a removed package an in-repo product names {#testing/FR-1176/S3}
- **GIVEN** an in-repo product whose `mix.exs` names `gatehouse_openspec`
- **WHEN** the pushed range removes `packages/gatehouse_openspec`
- **THEN** the canary refuses and names the product's `mix.exs` line and the package

#### Scenario: the example product is a blocking canary product {#testing/FR-1176/S4}
- **WHEN** the canary reads Lagrange's own canary file
- **THEN** it names `example` with `examples/gatehouse_phoenix`, blocking, and that product's `mix.exs` takes its gatehouse packages from `GATEHOUSE_PATH`

### Requirement: `testing/FR-1171` - the telemetry rule reads no product configuration

The events that `Lagrange.Observability.Catalog.events/0` lists to the telemetry
source rule SHALL NOT depend on the configured product, so the rule gives its
verdict in a VM where `config :lagrange_kernel, :product` is not set.

#### Scenario: no product is configured {#testing/FR-1171/S1}
- **GIVEN** a VM where `:product` under `:lagrange_kernel` is not set
- **WHEN** `Lagrange.Observability.Catalog.events/0` is called
- **THEN** it returns the platform's hand-written events and the verification event, and raises nothing

### Requirement: `testing/FR-1184` - a prepared worktree has the checkout's asset dependencies

A worktree that `mix gatehouse.lane.new` or the coding loop prepares for gates
SHALL hold `assets/node_modules`. When the source checkout has
`assets/node_modules`, it SHALL be cloned in, copy-on-write where the OS allows.
When it has none and the new tree holds `assets/package-lock.json`, `npm ci`
SHALL run in its `assets`. A missing `npm` or a failed install SHALL be reported
as a note and SHALL NOT fail the preparation.

#### Scenario: cloned from the checkout {#testing/FR-1184/S1}
- **GIVEN** a checkout holding `assets/node_modules`
- **WHEN** `mix gatehouse.lane.new one` runs
- **THEN** the lane's `assets/node_modules` is a directory of its own with the checkout's contents

#### Scenario: installed when the checkout has none {#testing/FR-1184/S2}
- **GIVEN** a checkout without `assets/node_modules` and a tree holding `assets/package-lock.json`
- **WHEN** `mix gatehouse.lane.new one` runs
- **THEN** `npm ci` ran in the lane's `assets`

#### Scenario: no npm {#testing/FR-1184/S3}
- **GIVEN** no `npm` on the path and a tree holding `assets/package-lock.json`
- **WHEN** the worktree is prepared
- **THEN** a note names `assets`, the worktree is created and the preparation goes on

#### Scenario: the loop's worktrees {#testing/FR-1184/S4}
- **GIVEN** a loop checkout holding `assets/node_modules`
- **WHEN** the loop adds a change's worktree
- **THEN** the worktree's `assets/node_modules` is a clone of it

### Requirement: `testing/FR-1191` - `mix gatehouse.passed.record GATE` records a gate's pass for HEAD

`mix gatehouse.passed.record GATE` SHALL record a pass of `GATE` at `HEAD` in
the `_build/GATE.passed` ledger that `mix gatehouse.passed` reads. On a tree
with a tracked file changed it SHALL record nothing, say so and exit 1. A
product whose `prepush` is a plain mix alias ends the alias with
`gatehouse.passed.record prepush`, so the pre-push hook finds the pass.

#### Scenario: a clean tree is recorded and a dirty one is refused {#testing/FR-1191/S1}
- **GIVEN** a repository with one commit
- **WHEN** a tracked file is changed and the task runs, then the change is reverted and the task runs again
- **THEN** the first run exits 1 with no ledger written, and the second records `HEAD`, which `Gatehouse.Gates.passed?/3` reads as passed

### Requirement: `testing/FR-1181` - gate runs on one machine take a slot from one pool

A gate command a project's `mix.exs` wraps with `Gatehouse.GateSlot.alias/2`
SHALL hold one gate slot of the machine before Mix compiles anything for it,
and SHALL release it when the command returns, raises or its process dies,
with nothing left for anyone to kill or clean up. A slot SHALL be a listening
loopback port the command's own process holds, so the kernel frees it with
that process; there SHALL be no daemon. The pool SHALL hold
`GATEHOUSE_GATE_SLOTS` slots when that is a positive integer, and otherwise
the larger of 1 and the smaller of the schedulers over 4 and the free memory
over 6 GiB, read each time a command looks for a slot. A command marked heavy
SHALL take only the pool's first slots, all but one when the pool holds two
or more, so a light command finds a slot no heavy command holds. A command
that finds every slot it may take held SHALL print one line naming its label
and each holder's label, pid and directory, then wait with no time limit and
run once a slot frees. A command started by a holder, or inside a heavy run
(`testing/FR-935`), SHALL run at once and take no slot. The repository's
`mix precommit`, `mix prepush`, `mix test.lanes`, `mix test.affected`, its
lane sets, `mix openspec.check` and `mix gatehouse.handback` SHALL be wrapped;
`mix prepush`, `mix test.lanes` and `mix gatehouse.handback` as heavy.

#### Scenario: a free slot runs at once {#testing/FR-1181/S1}
- **WHEN** a command asks for a slot and one is free
- **THEN** it runs at once, and a command that raises still frees its slot

#### Scenario: a full pool waits and says for whom {#testing/FR-1181/S2}
- **WHEN** `GATEHOUSE_GATE_SLOTS` is 1, a holder runs, and a second command asks
- **THEN** the second prints one line naming the holder's label, pid and directory, waits, and runs once the holder is out

#### Scenario: a killed holder frees its slot {#testing/FR-1181/S3}
- **WHEN** the one holder is killed with `SIGKILL` while a command waits
- **THEN** the waiter runs at once, and nothing removed a file or killed a process for it

#### Scenario: a holder's children reuse its slot {#testing/FR-1181/S4}
- **WHEN** a holder of the only slot starts a command that asks for a slot, and a process inside a heavy run asks for one
- **THEN** each runs at once and takes no slot, and a process started by a dead holder waits like any other

#### Scenario: the pool size is configurable and derived {#testing/FR-1181/S5}
- **WHEN** `GATEHOUSE_GATE_SLOTS` is 2 and three commands ask, and again with it unset, 0 or not an integer
- **THEN** two run side by side and the third waits, and unset, 0 or not an integer give the larger of 1 and the smaller of schedulers over 4 and free GiB over 6

#### Scenario: a heavy command leaves one slot to light ones {#testing/FR-1181/S6}
- **WHEN** the pool holds 2 slots, one heavy command holds one, and a second heavy and a light command ask
- **THEN** the light command runs at once and the second heavy command waits for the first

#### Scenario: the slot comes before the compile {#testing/FR-1181/S7}
- **WHEN** a project's alias wraps `compile` and every slot is held
- **THEN** the alias prints its wait line and compiles nothing until a slot frees

#### Scenario: the repository's gate commands are wrapped {#testing/FR-1181/S8}
- **WHEN** the root `mix.exs` is read
- **THEN** `precommit`, `prepush`, `test.lanes`, `test.affected`, `test.contracts`, `test.tiers`, `test.live`, `openspec.check` and `gatehouse.handback` call `Gatehouse.GateSlot.alias/2`, and `prepush`, `test.lanes` and `gatehouse.handback` as heavy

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

### Requirement: `testing/FR-1214` - the base resolves with its source

`Gatehouse.Base.resolve/1` SHALL return the base ref and the source that gave
it, in this order: the `--base` flag, the `GATEHOUSE_BASE` environment
variable, the `base:` setting of `.gatehouse.exs`, `main`. No other
environment variable SHALL decide the base.

#### Scenario: the repository beats a stale variable name {#testing/FR-1214/S1}
- **GIVEN** `.gatehouse.exs` with `base: "main"` and the variable `RESHER_BASE_REF=develop`
- **WHEN** `Gatehouse.Base.resolve/1` runs
- **THEN** it returns `main` from `.gatehouse.exs`

#### Scenario: an explicit override wins {#testing/FR-1214/S2}
- **GIVEN** `GATEHOUSE_BASE=release` and `base: "main"`
- **WHEN** `Gatehouse.Base.resolve/1` runs
- **THEN** it returns `release` from the environment

### Requirement: `testing/FR-1215` - a diff gate names its base source

A diff check SHALL print `base: REF (from SOURCE)` once per run, SHALL record
the same in its verdict, and SHALL warn when `GATEHOUSE_BASE` is set and
differs from the setting of `.gatehouse.exs`.

#### Scenario: the source is printed {#testing/FR-1215/S1}
- **GIVEN** `.gatehouse.exs` with `base: "main"`
- **WHEN** `mix precommit` runs
- **THEN** its output holds `base: main (from .gatehouse.exs)`

#### Scenario: a differing override warns {#testing/FR-1215/S2}
- **GIVEN** `GATEHOUSE_BASE=develop` and `base: "main"`
- **WHEN** `mix precommit` runs
- **THEN** a warning names both values

### Requirement: `testing/FR-1216` - hooks read the base from one command

`mix gatehouse.base` SHALL print the resolved ref and its source, and the
plugin's hook scripts SHALL use it where they need a base.

#### Scenario: the command prints the pair {#testing/FR-1216/S1}
- **GIVEN** `base: "main"` in `.gatehouse.exs`
- **WHEN** `mix gatehouse.base` runs
- **THEN** it prints `main` and `.gatehouse.exs`

### Requirement: `testing/FR-1210` - the handback's workstation run takes no heavy slot

When `.gatehouse.exs` names a loop host for handbacks, `mix gatehouse.handback`
SHALL run in the trial-merge worktree only the checks that do not take the
heavy-run slot of `testing/FR-935`, and SHALL NOT take that slot or run the
canary. It SHALL print the heavy tiers it left to the host.

#### Scenario: no slot is taken {#testing/FR-1210/S1}
- **GIVEN** a configured loop host and a committed lane
- **WHEN** `mix gatehouse.handback` runs on the workstation
- **THEN** the heavy-run port stays free throughout the run, the canary does not run, and the output lists the heavy tiers left to the host

#### Scenario: no host configured {#testing/FR-1210/S2}
- **GIVEN** no loop host in `.gatehouse.exs`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it runs the whole prepush gate locally as before

### Requirement: `testing/FR-1211` - the handback's heavy tiers run on the loop host

The handback SHALL start `lagrange-prepush BRANCH SHA` on the configured host
for the merged commit, wait for its exit file, run `mix gatehouse.passed.import
prepush SHA --from TARGET:PATH`, and record the verdict `ok` only when the
local checks and the imported pass both passed. When the host cannot be
reached or does not hold the commit, it SHALL record `pending-heavy` and print
the commands that finish the run.

#### Scenario: both halves pass {#testing/FR-1211/S1}
- **GIVEN** a host seam whose prepush exits 0 and whose pass imports
- **WHEN** the handback runs
- **THEN** the verdict under the merged tree is `ok`

#### Scenario: the host is down {#testing/FR-1211/S2}
- **GIVEN** a host seam that refuses to connect
- **WHEN** the handback runs
- **THEN** the verdict is `pending-heavy` and the output names `lagrange-prepush` and `mix gatehouse.passed.import` with the commit

### Requirement: `testing/FR-1207` - a failed background gate keeps its output and its shadow build is rebuilt

`gate-worker.sh` SHALL write the whole output of each run to `gate.<key>.log` beside its queue files. A failed verdict SHALL name that file in `log`, and a failure with no parsed finding SHALL name it in its finding. After a failed run it SHALL remove the shadow worktree's `_build/`, so the next run clones the checkout's again.

#### Scenario: a failed run leaves a log and no shadow build {#testing/FR-1207/S1}
- **GIVEN** a gate run that prints several lines and fails
- **WHEN** the worker records its verdict
- **THEN** the verdict's `log` names a file holding every line, the finding names the file, and the shadow worktree holds no `_build/`

### Requirement: `testing/FR-1208` - a light process command takes a gate slot of its own

`Gatehouse.GateSlot.alias/2` and `hold/3` SHALL accept `light: true`, which takes one of two slots (the two ports below the gate pool's) that no other kind of command takes, so a light command never queues behind a gate run holding the whole gate pool. The root `mix.exs` SHALL wrap `openspec.check` as light.

#### Scenario: a light command runs while the gate pool is full {#testing/FR-1208/S1}
- **GIVEN** a gate pool of one slot held by a heavy command
- **WHEN** three light commands ask
- **THEN** two run at once and the third prints the wait line naming the two light holders, then runs when one ends

### Requirement: `testing/FR-1234` - a recorded verdict is judged against the mirror's base

A gate whose verdict is recorded or imported (`prepush`, `green`, a landing)
SHALL use as its base the upstream ref of the resolved base branch, after a
fetch of that remote no older than ten minutes, and SHALL say so in its base
line. It SHALL refuse before its first step, naming both commits and the
command that updates the branch, when the local base branch is behind its
upstream ref. When the fetch fails and the last fetch is older than ten
minutes it SHALL refuse naming the age; a base branch with no upstream SHALL
be used as today, and the base line SHALL say "no mirror".

#### Scenario: a stale local main {#testing/FR-1234/S1}
- **GIVEN** a checkout whose local `main` is `340c3fa6f` and whose `origin/main` after the fetch is `223b30960`, a descendant
- **WHEN** `mix prepush` starts
- **THEN** it refuses before any step, naming both commits and `git -C ROOT fetch` followed by the fast-forward

#### Scenario: a fresh mirror {#testing/FR-1234/S2}
- **GIVEN** a checkout whose local `main` equals `origin/main` after a fetch
- **WHEN** `mix prepush` starts
- **THEN** the base line names `origin/main`, its commit and the fetch time, and the steps run

#### Scenario: the remote is unreachable {#testing/FR-1234/S3}
- **GIVEN** a fetch that fails and a last fetch 40 minutes old
- **WHEN** `mix prepush` starts
- **THEN** it refuses naming the 40 minutes and the remote

### Requirement: `testing/FR-1235` - a pass line names its base, scope and count

Every gate's closing line, and the line of each step that judges a set of
items, SHALL name the base commit and its source, the step's scope, and how
many items it judged. A step that judged no item SHALL print "0" and its
reason, not a bare pass.

#### Scenario: the prepush closing line {#testing/FR-1235/S1}
- **GIVEN** a green prepush on base `origin/main` at `223b30960`
- **WHEN** it ends
- **THEN** the closing line names `223b30960`, `origin/main` and the tree, and the `loop.rehearsal` line names scope `all` and 37 changes judged

#### Scenario: nothing judged {#testing/FR-1235/S2}
- **GIVEN** a diff that changes no loop accounting file
- **WHEN** the `loop.rehearsal` step runs
- **THEN** its line says 0 changes judged and that the diff touches no accounting file

### Requirement: `testing/FR-1259` - the shellcheck step takes a script by its shebang as well as its extension

The `shellcheck` step SHALL check a changed file that still exists when its name ends in `.sh`, or when it has no extension and its first line is a shebang naming `sh`, `bash`, `dash` or `ksh`, directly or through `env`. A whole run SHALL check every tracked file that matches the same rule. A file whose shebang names another interpreter SHALL NOT be checked.

#### Scenario: a changed extension-less script is planned {#testing/FR-1259/S1}
- **GIVEN** changed files `bin/tool` (first line `#!/usr/bin/env bash`), `bin/probe` (`#!/bin/sh -eu`), `bin/script` (`#!/usr/bin/env python3`) and `bin/none.py`
- **WHEN** the planner plans `shellcheck`
- **THEN** it runs on `bin/tool` and `bin/probe` only

#### Scenario: a whole run reads the tracked extension-less scripts {#testing/FR-1259/S2}
- **GIVEN** a repository tracking `scripts/run.sh`, `files/lane-gate` (a bash shebang), `files/tool` (a python shebang) and `files/notes.txt`
- **WHEN** the step runs with no file named
- **THEN** shellcheck is given `scripts/run.sh` and `files/lane-gate` and neither of the others

### Requirement: `testing/FR-1260` - the Ansible lint script prints lint output only

`ops/scripts/ansible-lint.sh` SHALL print nothing of the collection install it runs when the install succeeds, so that every line it prints is ansible-lint's. When the install fails the script SHALL print the install output and exit with status 2.

#### Scenario: a fresh install leaves no line behind {#testing/FR-1260/S1}
- **GIVEN** a tree with no installed collections and an install that prints `community.general:10.7.0 was installed successfully`
- **WHEN** the script runs
- **THEN** it exits 0 and its output holds ansible-lint's line and not the install line

#### Scenario: a failed install is shown {#testing/FR-1260/S2}
- **GIVEN** an install that fails with `ERROR: galaxy is down`
- **WHEN** the script runs
- **THEN** it exits 2 and its output holds that line

### Requirement: `testing/FR-1261` - a package test's temporary directory belongs to its run

A test under `packages/*/test` that tags `:tmp_dir` SHALL tag it as `tmp_dir: Gatehouse.Tests.TmpDir.run()`, so that runs of one suite side by side in a checkout keep apart. A bare `:tmp_dir` tag SHALL fail a test of the repository.

#### Scenario: no bare tag remains {#testing/FR-1261/S1}
- **GIVEN** the package tests of the repository
- **WHEN** an ops test reads every `@tag`, `@moduletag` and `@describetag` of `:tmp_dir`
- **THEN** none is bare, and one that is bare is reported with its file and line

### Requirement: `testing/FR-1045` - a package suite in a linked worktree starts from the lock

Before Lagrange's gates run any package's suite in a linked worktree, the
lane preparation SHALL bring the worktree's `deps/` to its `mix.lock`: it
SHALL clone, copy-on-write where the disk allows, each dependency
directory the worktree lacks from the main checkout, then run
`mix deps.get` in the worktree, which fetches what is missing and replaces
what does not match the lock. It SHALL write and honour the stamp of
`testing/FR-1003`, so a worktree whose stamp matches its `mix.lock` runs
no `mix deps.get`. A failed `mix deps.get` SHALL fail the lane and name
the worktree and the dependency `mix` reported.

#### Scenario: the hosting suite in a fresh worktree {#testing/FR-1045/S1}
- **GIVEN** a linked worktree with an empty `deps/` whose main checkout holds `elixir_make`
- **WHEN** the gates run the `lagrange_hosting` lane
- **THEN** `muontrap` compiles and the lane's suite runs, and the output holds no `the dependency is not available`

#### Scenario: deps cloned before a dependency bump {#testing/FR-1045/S2}
- **GIVEN** a linked worktree whose `deps/oban` holds a version older than the one its `mix.lock` names
- **WHEN** the gates run any package lane
- **THEN** `deps/oban` holds the version the lock names before the lane's suite starts

#### Scenario: a matching stamp fetches nothing {#testing/FR-1045/S3}
- **GIVEN** a linked worktree whose stamp holds the hash of its `mix.lock`
- **WHEN** the gates run a package lane
- **THEN** no `mix deps.get` runs

### Requirement: `testing/FR-1109` - one command makes a prepared lane worktree

`mix gatehouse.lane.new NAME [--base REF] [--dir PATH]` SHALL run `git
worktree add -b lane/NAME DIR BASE` (BASE defaults to `origin/main`, DIR to
`<repo>-wt/NAME` beside the main checkout), clone the invoking checkout's
`deps/` and `_build/` into DIR, copy-on-write where the OS allows, run the
once-per-lock preparation of `testing/FR-1003` there, which installs the
githooks, and print DIR. It SHALL refuse, before changing anything, a name
whose branch or directory exists. A failed preparation SHALL keep the
worktree and name it and the failed step.

#### Scenario: a new lane worktree {#testing/FR-1109/S1}
- **WHEN** `mix gatehouse.lane.new one` runs in a checkout holding `deps/` and `_build/`
- **THEN** `lane/one` is checked out at the printed directory, which holds the checkout's `deps/` and `_build/` and the stamp of `testing/FR-1003`, and the preparation ran `mix deps.get` and `mix gatehouse.githooks` there

#### Scenario: an existing branch or directory {#testing/FR-1109/S2}
- **WHEN** the branch `lane/one` or the directory already exists
- **THEN** the command fails naming which, and no branch or directory is created

#### Scenario: a failed preparation {#testing/FR-1109/S3}
- **WHEN** `mix deps.get` fails in the new worktree
- **THEN** the command fails naming the directory and `mix deps.get`, and the worktree remains

### Requirement: `testing/FR-1004` — a role's undefined variable fails precommit without a container

`mix host.scenarios render` SHALL render every task and template of each role a Molecule scenario converges, with the vars that scenario gives it, and SHALL run in precommit with no container or VM. A name that is undefined where a task uses it SHALL fail the step, naming the scenario, the file, the line and the name. A task whose `when` is false for the scenario SHALL be skipped. A name a scenario's `lagrange_render_unbound` list names with a reason SHALL be printed and SHALL NOT fail the step.

#### Scenario: a loop variable used outside its loop {#testing/FR-1004/S1}
- **GIVEN** a role whose task outside an `include_tasks` loop uses a name derived from that loop's `loop_var`
- **WHEN** `mix host.scenarios render` runs
- **THEN** it fails naming the scenario, the task file, the line and the undefined name

#### Scenario: a task guarded by a false condition {#testing/FR-1004/S2}
- **GIVEN** a task using an undefined name under a `when` that is false for the scenario's vars
- **WHEN** `mix host.scenarios render` runs
- **THEN** the task is skipped and the step passes

#### Scenario: a registered name {#testing/FR-1004/S3}
- **GIVEN** a task using a name an earlier task in the role sets through `register`
- **WHEN** `mix host.scenarios render` runs
- **THEN** the name renders and the step passes

#### Scenario: a listed name {#testing/FR-1004/S4}
- **GIVEN** a scenario listing a name under `lagrange_render_unbound` with a reason
- **WHEN** a task uses that name undefined
- **THEN** the step passes and prints the name with its reason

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

### Requirement: `testing/FR-1006` — a failed test is rerun alone and called a bug or load

A test lane SHALL rerun each failed test file alone, up to `GATEHOUSE_ALONE_RERUNS` times (default 3), stopping at the first failure. A test that fails in any rerun SHALL fail the lane and be reported as `fails alone`. A test that passes every rerun SHALL be reported as `passes alone` and SHALL leave the step `warned`, never `ok`. The lane's output SHALL NOT call a test `flaky`.

#### Scenario: a test that fails alone {#testing/FR-1006/S1}
- **GIVEN** a lane whose failed test fails on its second rerun alone
- **WHEN** the lane finishes
- **THEN** the lane fails and the summary names the test as `fails alone`

#### Scenario: a test that passes alone {#testing/FR-1006/S2}
- **GIVEN** a lane whose failed test passes all three reruns alone
- **WHEN** the lane finishes
- **THEN** the step is `warned`, the summary names the test as `passes alone`, and no output says `flaky`

#### Scenario: the rerun count {#testing/FR-1006/S3}
- **GIVEN** `GATEHOUSE_ALONE_RERUNS=5` and a failed test that passes every rerun alone
- **WHEN** the lane finishes
- **THEN** the test ran alone five times

#### Scenario: too many failures to rerun {#testing/FR-1006/S4}
- **GIVEN** a lane with eleven failed tests
- **WHEN** the lane finishes
- **THEN** no test is rerun and the lane fails with the run's status
