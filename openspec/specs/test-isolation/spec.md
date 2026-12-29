# test-isolation Specification

## Purpose
What makes a test deterministic and isolated: waiting on events, owning its processes and shares, quarantine of a flipping test, and the same outcome on each run.

## Requirements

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

### Requirement: `testing/FR-926` — a test that commits does not run async

A test module that commits to the shared database SHALL NOT be async. The
exception is a file a gate's seam names as the proof or the test kit's example of
`testing/FR-083`, which runs beside async sandboxed tests.

#### Scenario: an async test that commits {#testing/FR-926/S1}
- **WHEN** a test module with `async: true` uses a known way of committing past the sandbox
- **THEN** the gate fails and names the module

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

### Requirement: `testing/FR-1261` - a package test's temporary directory belongs to its run

A test under `packages/*/test` that tags `:tmp_dir` SHALL tag it as `tmp_dir: Gatehouse.Tests.TmpDir.run()`, so that runs of one suite side by side in a checkout keep apart. A bare `:tmp_dir` tag SHALL fail a test of the repository.

#### Scenario: no bare tag remains {#testing/FR-1261/S1}
- **GIVEN** the package tests of the repository
- **WHEN** an ops test reads every `@tag`, `@moduletag` and `@describetag` of `:tmp_dir`
- **THEN** none is bare, and one that is bare is reported with its file and line

### Requirement: `testing/FR-1522` - a test lane ends every process it started

A gate's test lane SHALL run its VM with an environment marker of its own run. Once the lane's VM has exited, the lane SHALL find every process of the account that carries that marker, or that was seen in the lane's process tree at a sample and still runs with the same start time, and SHALL end each one's process group with SIGTERM and, after 2 s, SIGKILL, and then each process itself. It SHALL NOT signal a process that carries no marker and was never seen in the lane's tree, nor the gate's own process group.

#### Scenario: a test's port child in a session of its own is ended {#testing/FR-1522/S1}
- **GIVEN** a lane whose only test opens a port running `sh -c 'while :; do echo tick; sleep 0.2; done'`, which starts in a session of its own, and ends without closing it
- **WHEN** the lane's VM exits
- **THEN** within 3 s no process with that command remains, and its process group received SIGTERM before any SIGKILL

#### Scenario: a leftover with its environment cleared is still found {#testing/FR-1522/S2}
- **GIVEN** a lane whose test starts `env -i sh -c 'sleep 60'` in a session of its own, seen in the lane's tree at a sample, beside an unrelated `sleep 60` of the same account started outside the lane
- **WHEN** the lane's VM exits
- **THEN** the lane's `sleep` is ended and the unrelated one still runs

### Requirement: `testing/FR-1523` - a lane that leaves a process running fails

A gate's test step SHALL fail a lane that left a process running after its VM exited, even when every test passed. The step's report SHALL name, under the lanes that left the machine or checkout unclean, each such process with its pid, its command and its working directory, so the test that started it can be found.

#### Scenario: a green lane with a leftover fails by name {#testing/FR-1523/S1}
- **GIVEN** the lane of `testing/FR-1522/S1`, whose test passes
- **WHEN** the test step ends
- **THEN** the step fails, and its report names the lane, the `sh` process's pid, its command and its working directory under the test's tmp directory

#### Scenario: a lane that ends what it started stays green {#testing/FR-1523/S2}
- **GIVEN** a lane whose test starts the same `sh` in a session of its own and kills its process group in `on_exit`
- **WHEN** the test step ends
- **THEN** the step passes and its report names no leftover process

### Requirement: `testing/FR-2073` - the environment reader of a test build works without the test kit

`Lagrange.Env` compiled for `:test` (`testing/FR-049`) SHALL read `LagrangeTestKit.Env` only when that module is loadable
at the call, and otherwise SHALL read the node's OS environment as the build for any other environment does, so a node
that runs test-compiled code without the test kit, such as a loop command on a lane-gate seat, never fails on the read.

#### Scenario: a node without the test kit reads the OS environment {#testing/FR-2073/S1}
- **GIVEN** `Lagrange.Env` compiled for `:test`, on a node whose code path holds no `LagrangeTestKit.Env`, and `LAGRANGE_ENV_PROBE=from-os` in its environment
- **WHEN** `get/2`, `all/0` and `child/0` are called
- **THEN** the first two read `from-os` and the last returns `[]`, and none raises
