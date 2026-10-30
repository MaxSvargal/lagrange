## ADDED Requirements

### Requirement: `testing/FR-910` — a test can hold a private copy of a library's named table

A library module that keeps request-path state in a named ETS table SHALL
reach that table through `Lagrange.Owner`. A test tagged
`private_tables: [name]` SHALL get, for each name, an empty table with the
original's type, key position and concurrency options. Every process that
runs as that test SHALL read and write the copy. Every process that does not
run as a test SHALL keep the named table. The copy SHALL end with the test.
Resolving the table SHALL register nothing.

#### Scenario: two async tests each see only their own pacing rows {#testing/FR-910/S1}
- **GIVEN** two async tests, each tagged `private_tables: [Pacing.Table]`
- **WHEN** each test records a different hostname through Pacing and reads it back
- **THEN** each test sees only its own hostname, and the named table holds neither

#### Scenario: a process the test started writes the copy {#testing/FR-910/S2}
- **GIVEN** a test with a private copy of a named table
- **WHEN** a process started under the test writes a row through the library
- **THEN** the test reads that row from its copy, and the named table is unchanged

#### Scenario: a process with no owner keeps the named table {#testing/FR-910/S3}
- **GIVEN** a test with a private copy of the pacing table
- **WHEN** a request that runs as no test records a hostname through Pacing
- **THEN** the hostname is in the named table and not in the test's copy

### Requirement: `testing/FR-911` — a module that declares itself async never resets or takes over node-wide state

A test-hygiene row SHALL match a node-wide reset in a test module that
declares `async: true`. A node-wide reset is any of:

- a call to `:ets.delete_all_objects/1`
- a call to `:persistent_term.put/2` or `:persistent_term.erase/1`
- `Req.Test.set_req_test_to_shared`
- `Mox.set_mox_global`
- a call to a library reset that the row lists by its last alias segment,
  such as `Pacing.reset` or `AuthorizationLedger.reset`

Each match SHALL point to the `private_tables:` tag, to
`LagrangeTestKit.Config.with_config/2`, or to a private stub.

A second row SHALL match, in the same modules, a takeover of state that the
whole database cluster shares:

- an `Ecto.Adapters.SQL.Sandbox.mode` call given `{:shared, _}`
- a `Sandbox.start_owner!` call given `shared: true`
- a SQL string holding `CREATE TRIGGER`, `DROP TRIGGER`, `DROP DATABASE` or
  `DROP ROLE`

Each match SHALL point to the kit's per-test owner and allowances for a
shared sandbox, and to `async: false` with a `shares: [:pg_cluster]` claim
for cluster DDL. A module that does not declare `async: true` SHALL NOT
match either row.

#### Scenario: a reset in an async module is refused {#testing/FR-911/S1}
- **GIVEN** an added line in an `async: true` test module that calls `Pacing.reset()` through an alias
- **WHEN** `source_rules` runs
- **THEN** it fails on that line and names the `private_tables:` tag

#### Scenario: a shared stub in an async module is refused {#testing/FR-911/S2}
- **GIVEN** an added `Req.Test.set_req_test_to_shared()` in an `async: true` module
- **WHEN** `source_rules` runs
- **THEN** it fails on that line

#### Scenario: a reset in a serial module is allowed {#testing/FR-911/S3}
- **GIVEN** a module with no `async: true`, whose `# Sync:` reason is `node_global`, and that calls `:ets.delete_all_objects/1`
- **WHEN** `source_rules` runs
- **THEN** the row does not match that call

#### Scenario: a shared sandbox in an async module is refused {#testing/FR-911/S4}
- **GIVEN** an added `Ecto.Adapters.SQL.Sandbox.start_owner!(Repo, shared: true)` in the `setup_all` of an `async: true` module
- **WHEN** `source_rules` runs
- **THEN** it fails on that line and names the per-test owner

#### Scenario: cluster DDL in an async module is refused {#testing/FR-911/S5}
- **GIVEN** an added `Repo.query!("DROP DATABASE " <> name)` in an `async: true` module
- **WHEN** `source_rules` runs
- **THEN** it fails on that line and names `async: false` with `shares: [:pg_cluster]`

### Requirement: `testing/FR-912` — the kit scopes a query to the rows the calling test wrote

The test kit SHALL provide `written_here/0`. It returns a SQL predicate that
is true of a row written by the calling test's own open transaction, and
false of a row that another test committed. The kit SHALL also provide a
count of a table's rows filtered by a condition and that predicate.

#### Scenario: a committed row from another test is not counted {#testing/FR-912/S1}
- **GIVEN** a committing test that inserted and committed one run, and a sandboxed test that inserts two runs
- **WHEN** the sandboxed test counts runs through the kit
- **THEN** the count is 2

### Requirement: `testing/FR-913` — a test never counts rows over a bare resource

A test-hygiene row SHALL match a count whose subject is a bare resource or
table with nothing that scopes it. The forms it covers are:

- a repo `aggregate` call whose first argument is a module alias
- an `Ash.count` or `Ash.count!` call whose first argument is a module alias
- a SQL `count(*)` with no `where`

A call SHALL NOT match when its arguments name `tenant:`, `scope:`, `actor:`
or `written_here`. Each match SHALL point to the kit's scoped count
(`testing/FR-912`).

#### Scenario: a bare count is refused {#testing/FR-913/S1}
- **GIVEN** an added line `assert Repo.aggregate(Run, :count) == 1` in a test
- **WHEN** `source_rules` runs
- **THEN** it fails on that line and names the kit's scoped count

#### Scenario: a scoped count is allowed {#testing/FR-913/S2}
- **GIVEN** added lines `Ash.count!(Run, tenant: org)` and a multi-line count whose call names `written_here()`
- **WHEN** `source_rules` runs
- **THEN** the row matches neither

### Requirement: `testing/FR-914` — a process a test starts by name or unlinked runs under the test's supervision

A test-hygiene row SHALL match, inside a `test`, `setup` or `setup_all`
body, any of these calls:

- a `GenServer.start`, `GenServer.start_link`, `Agent.start_link` or
  `Supervisor.start_link` call that passes `name:`
- a `GenServer.start`, `Agent.start` or `Task.start` call

`test_helper.exs` SHALL NOT be scanned by this row. Each match SHALL point to
`start_supervised!/1`.

#### Scenario: a named start is refused {#testing/FR-914/S1}
- **GIVEN** an added line `{:ok, _} = GenServer.start_link(Worker, [], name: Worker)` in a test body
- **WHEN** `source_rules` runs
- **THEN** it fails on that line and names `start_supervised!/1`

#### Scenario: an unnamed linked counter is allowed {#testing/FR-914/S2}
- **GIVEN** an added line `{:ok, counter} = Agent.start_link(fn -> 0 end)` in a test body
- **WHEN** `source_rules` runs
- **THEN** the row does not match that line

### Requirement: `testing/FR-915` — every pass on retry is recorded in a ledger every worktree shares

When the lane runner retries failed tests, it SHALL append one row to
`gatehouse/flakes.tsv`, under the checkout's common git directory, for each
retried test that passed. This SHALL hold even when other retried tests
failed again. Each row SHALL hold:

- the time
- the test module and test name
- the test file and its blob id at HEAD
- the lane and the seed, read from the lane log
- the branch and the HEAD commit
- the number of tests that passed on retry in that lane run

When a settle reports an unattributed job (`testing/FR-076`), the lane
runner SHALL append a row of kind `unattributed` that names the job's worker
module, its source file and that file's blob id, in place of a test.

A write that fails SHALL be printed and SHALL NOT change the lane's result.

#### Scenario: a retry pass is recorded {#testing/FR-915/S1}
- **GIVEN** a lane in which one test fails and then passes when retried alone
- **WHEN** the lane finishes
- **THEN** the lane passes, and the ledger holds one row naming that test's module and name, its file and blob, the lane, the seed and the commit

#### Scenario: a partial retry records the tests that passed {#testing/FR-915/S2}
- **GIVEN** a lane with two failed tests, of which one passes on retry and one fails again
- **WHEN** the lane finishes
- **THEN** the lane fails, and the ledger holds a row for the test that passed

#### Scenario: two worktrees share the ledger {#testing/FR-915/S3}
- **GIVEN** two worktrees of one checkout, each with a lane whose test passes on retry
- **WHEN** both lanes finish
- **THEN** the one ledger holds both rows

#### Scenario: an unattributed job is recorded against its worker {#testing/FR-915/S4}
- **GIVEN** a lane in which a settle reports an unattributed job of one worker
- **WHEN** the lane finishes
- **THEN** the lane's result is unchanged, and the ledger holds an `unattributed` row naming that worker, its file and blob

### Requirement: `testing/FR-916` — a test over its flake budget is reported, and blocks the push that touches it

The `quarantine` step SHALL read the flake ledger and drop rows older than
14 days from the file. A test is over budget when it is not quarantined
(`testing/FR-050`) and has two or more rows in that window whose blob id
equals its file's blob in the current tree. A row from a lane run in which
three or more tests passed on retry SHALL NOT count towards any one test:
the step SHALL report that run as a lane-wide burst. A worker is over budget
in the same way when it has two or more `unattributed` rows on its file's
current blob, and the rules below apply to it with its file in place of the
test's.

- In `prepush`, the step SHALL fail for an over-budget test only when the
  push changes the test's file or a module in its closure, or when its rows
  were recorded on the pushing branch.
- In every other case it SHALL report the test.

The message SHALL name the test, its rows, and the two ways out: fix it, or
quarantine it with an owner and a date. `GATEHOUSE_FLAKE_BUDGET=off` SHALL
turn every failure into a report.

#### Scenario: a push that touches a twice-flaky test fails {#testing/FR-916/S1}
- **GIVEN** two retry-pass rows in the last 14 days for one test on its current blob, and a push that changes a module in its closure
- **WHEN** `prepush` runs
- **THEN** the `quarantine` step fails, naming the test, both rows, fix and quarantine

#### Scenario: an unrelated push only reports {#testing/FR-916/S2}
- **GIVEN** the same rows, recorded on another branch, and a push that touches neither the test's file nor its closure
- **WHEN** `prepush` runs
- **THEN** the step prints the test and its rows and passes

#### Scenario: a change to the file clears the count {#testing/FR-916/S3}
- **GIVEN** the same rows, and a later commit that changes the test's file
- **WHEN** `prepush` runs
- **THEN** no row counts, and the step passes

#### Scenario: precommit only reports {#testing/FR-916/S4}
- **GIVEN** a test over its flake budget whose file the commit changes
- **WHEN** `precommit` runs
- **THEN** it prints the test and its rows, and the step passes

#### Scenario: a lane-wide burst charges no test {#testing/FR-916/S5}
- **GIVEN** two lane runs in which the same five tests passed on retry together, and a push that changes one of their files
- **WHEN** `prepush` runs
- **THEN** the step reports two lane-wide bursts and passes

#### Scenario: a push that touches a worker leaving unattributed jobs fails {#testing/FR-916/S6}
- **GIVEN** two `unattributed` rows in the last 14 days for one worker on its current blob, and a push that changes that worker's file
- **WHEN** `prepush` runs
- **THEN** the `quarantine` step fails, naming the worker and `Lagrange.Owner.carry/0`

### Requirement: `testing/FR-917` — the push repeat check runs the branch's changed test files until one fails

After the seeded runs (`testing/FR-079`, `testing/FR-903`), `package_repeat`
and `product_repeat` SHALL run once more with
`--repeat-until-failure N` (default 10) over the `*_test.exs` files that the
branch adds or changes and that are not recorded steady. Each run SHALL
hold a unit of the lanes' budget.

When an iteration fails, the check SHALL rerun that file in a fresh VM with
the failing iteration's seed:

- If the fresh run fails, the check SHALL fail and name the test and the
  seed.
- If the fresh run passes, the check SHALL report the test as failing only
  on repetition in one VM, and SHALL NOT fail.

#### Scenario: a test that fails one run in ten is caught {#testing/FR-917/S1}
- **GIVEN** a changed test file whose test fails once in every ten runs, independent of VM state
- **WHEN** `package_repeat` runs
- **THEN** it fails, naming the test and the seed of the fresh run that failed

#### Scenario: an unchanged package's suite is not repeated {#testing/FR-917/S2}
- **GIVEN** a branch that changes one test file in one package and a `lib` module in a second package
- **WHEN** `package_repeat` runs its repeat-until-failure pass
- **THEN** it repeats only that one file, and no file of the second package

#### Scenario: a failure only in a repeating VM is reported {#testing/FR-917/S3}
- **GIVEN** a changed test that commits a row and fails on its second run in the same VM
- **WHEN** the repeat pass runs and the fresh rerun at that seed passes
- **THEN** the check reports the test as failing only on repetition and does not fail

### Requirement: `testing/FR-918` — each browser test's requests come from their own client address

The web test kit SHALL give each browser context it opens an
`x-forwarded-for` header holding an address no other open context holds,
from `198.18.0.0/15`. A journey's browser options SHALL be able to replace
it. The kit SHALL expose the same header for a plain PhoenixTest test and
for a conn test.

#### Scenario: two async browser tests are throttled apart {#testing/FR-918/S1}
- **GIVEN** an app throttle keyed by client address, and two async browser tests that each sign in until one below the limit
- **WHEN** both tests run at once
- **THEN** neither test is throttled

## MODIFIED Requirements

### Requirement: `testing/FR-076` — the platform kit settles a package's background jobs in one call

The platform test kit SHALL run, in one call, the jobs that the calling
test's work left on the platform package's queues, including jobs those
jobs enqueue on another of its queues. It SHALL NOT run a job scheduled
for later than the test's clock. When the call's deadline passes with
jobs still left, it SHALL fail naming the queues and the workers left.

While Oban drains from a test process, the fetch SHALL take only jobs that
carry the caller's owner in their `lagrange_owner` meta, or that carry no
owner and that the caller's open transaction wrote. That holds both when
the job's tenant is picked and when the job itself is picked. Any other
fetch SHALL run the production query unchanged. A kit that drains scheduled
jobs SHALL make available only the scheduled jobs it may fetch. A settle
that ends with committed jobs on its queues that carry no owner SHALL print
each one once, as unattributed, with its queue, worker and id, and SHALL NOT
fail for them.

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

#### Scenario: another test's committed job is neither run nor counted {#testing/FR-076/S4}
- **GIVEN** a job that another test committed with its own owner onto a platform queue, ahead of the calling test's own job under the same tenant
- **WHEN** the test calls the platform kit's settle
- **THEN** only the test's own job has run, the other job is still `available`, and the settle reports nothing left

#### Scenario: another test's scheduled job is not staged {#testing/FR-076/S5}
- **GIVEN** a scheduled stage job carrying another test's owner
- **WHEN** a test drains the engine queues with scheduled jobs included
- **THEN** that job is still `scheduled`

#### Scenario: a fetch outside a drain is the production query {#testing/FR-076/S6}
- **GIVEN** jobs with no owner meta, inserted by a test
- **WHEN** concurrent tasks call `fetch_jobs/3` directly, as the locking test does
- **THEN** they take disjoint rows as in production, and no owner filter applies

#### Scenario: an unattributed job is reported, not failed {#testing/FR-076/S7}
- **GIVEN** a committed job with no owner meta on a platform queue
- **WHEN** a test calls the platform kit's settle
- **THEN** the call returns `:ok`, prints the job's queue, worker and id as unattributed, and leaves the job `available`

### Requirement: `testing/FR-048` — no test asserts a measured duration or reaches a host outside the machine to prove a timeout or an egress rule

A test of an adapter's timeout SHALL assert the timeouts the adapter passes
to its transport and the error it returns for a transport timeout, through
a stub transport, and SHALL NOT assert elapsed wall time. A test of an
egress rule SHALL assert it against a listener on the loopback interface and
SHALL NOT reach a public host. A test that starts processes visible to
other lanes SHALL mark them uniquely for that test, so no other lane's
pattern matches them.

A test-hygiene row SHALL match a `:timer.tc` call in a test tree, outside a
test, `describe` or module tagged `:perf`, and SHALL point to a relative
cost compare and to a fake clock for a deadline. The kit SHALL declare a
`:perf` tier whose tests run outside the blocking lanes, one case at a
time. A `:perf` test that bounds a duration SHALL bound it net of a
baseline measured in the same test, the same way.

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

#### Scenario: a timed assert is refused {#testing/FR-048/S4}
- **GIVEN** an added line `{us, _} = :timer.tc(fn -> render(view) end)` in an untagged test
- **WHEN** `source_rules` runs
- **THEN** it fails on that line and names a relative cost compare

#### Scenario: a perf-tagged test may time itself {#testing/FR-048/S5}
- **GIVEN** the same line in a test tagged `:perf`
- **WHEN** `source_rules` runs
- **THEN** the row does not match, and the test runs only in the `:perf` tier lane

#### Scenario: a perf bound is net of its baseline {#testing/FR-048/S6}
- **GIVEN** a `:perf` test that bounds a round trip carrying an injected 50 ms delay
- **WHEN** it runs on a loaded machine
- **THEN** it bounds the round trip minus a baseline round trip without the delay, both timed in the test, and not the round trip against the bare delay
