# testing Specification

## Purpose
TBD - created by archiving change give-tests-their-context-by-declaration. Update Purpose after archive.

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
shares a package's namespace.

#### Scenario: an app test keyed to a package's module is refused {#testing/FR-022/S1}
- **WHEN** an app test's subject names a module that a package's `lib` defines
- **THEN** the product-tests check fails, naming the test's file and line, the module and the package

#### Scenario: an app module in a package's namespace is not a framework subject {#testing/FR-022/S2}
- **WHEN** an app test's subject names a module the app defines, under a namespace a package also uses
- **THEN** the product-tests check reports nothing for it

#### Scenario: the product app holds no framework subjects {#testing/FR-022/S3}
- **WHEN** the product-tests check runs over every product app in the repository
- **THEN** it reports no framework subject

### Requirement: `testing/FR-023` — a moved test's archived pointer is repaired

When an archived contract file's `# promoted-to:` line names a path that no
longer exists, and git history records that path as renamed, `mix fix` SHALL
rewrite the line to the path's latest name. A pointer whose target was
deleted, or that has no recorded rename, SHALL be left unchanged and stay
reported by `mix openspec.check`.

#### Scenario: a renamed target's pointer is rewritten {#testing/FR-023/S1}
- **WHEN** an archived pointer names a file that was renamed twice in git
- **THEN** `mix fix` rewrites the pointer to the file's last name, and `mix openspec.check` no longer reports it

#### Scenario: a deleted target's pointer is left for a person {#testing/FR-023/S2}
- **WHEN** an archived pointer names a file that git records as deleted
- **THEN** `mix fix` leaves the line unchanged, and `mix openspec.check` still reports it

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
