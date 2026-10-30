## ADDED Requirements

### Requirement: `testing/FR-910` — a test can hold a private copy of a library's named table

A library module that keeps state in a named ETS table SHALL reach the table
through `Lagrange.Owner`, which outside `:test` returns the named table
itself. A test that asks the kit for a private copy of a named table, by tag
or by call, SHALL get an empty table with the original's type, key position
and concurrency options. Every process that runs as that test SHALL read and
write the copy, and every other process SHALL keep the named table. The copy
SHALL end with the test.

#### Scenario: two async tests each see only their own pacing rows {#testing/FR-910/S1}
- **GIVEN** two async tests that each take a private copy of the pacing table
- **WHEN** each test records a different hostname and then reads the table
- **THEN** each test sees only its own hostname, and the named table holds neither

#### Scenario: a process the test started writes the copy {#testing/FR-910/S2}
- **GIVEN** a test with a private copy of a named table
- **WHEN** a process started under the test writes a row through the library
- **THEN** the test reads that row from its copy, and the named table is unchanged

#### Scenario: outside test the named table is used {#testing/FR-910/S3}
- **WHEN** the library resolves its table in a release built for `:prod`
- **THEN** it gets the named table, and no owner lookup runs

### Requirement: `testing/FR-911` — an async test never resets node-wide state

A test-hygiene row SHALL match, in a test module that runs async, a call to
`:ets.delete_all_objects/1`, `:persistent_term.put/2` or
`:persistent_term.erase/1`, or to any function that a package's surface
baseline marks `test-only` and names `reset`. Each match SHALL point to the
private table copy of `testing/FR-910` or to `LagrangeTestKit.Config.with_config/2`.
A serial module with a `# Sync:` reason (`testing/FR-081`) SHALL NOT match.

#### Scenario: a reset in an async module is refused {#testing/FR-911/S1}
- **GIVEN** an added line in an `async: true` test module that calls `Pacing.reset()`
- **WHEN** `source_rules` runs
- **THEN** it fails on that line and names the private table copy

#### Scenario: a reset in a serial module is allowed {#testing/FR-911/S2}
- **GIVEN** an `async: false` module with a `# Sync: node_global` reason that calls `:ets.delete_all_objects/1`
- **WHEN** `source_rules` runs
- **THEN** the row does not match that call

### Requirement: `testing/FR-912` — the kit scopes a query to the rows the calling test wrote

The test kit SHALL provide `written_here/0`. It returns a SQL predicate that
is true of a row written by the calling test's own open transaction, and
false of a row that another test committed. The kit SHALL also provide a
count of a table's rows filtered by a condition and that predicate.

#### Scenario: a committed row from another test is not counted {#testing/FR-912/S1}
- **GIVEN** a committing test that inserted and committed one run, and a sandboxed test that inserts two runs
- **WHEN** the sandboxed test counts runs through the kit
- **THEN** the count is 2

### Requirement: `testing/FR-913` — a test never counts rows without scoping them

A test-hygiene row SHALL match an aggregate in a test tree that does not
mention `written_here`. That covers a repo `aggregate` call, an `Ash.count`
call and a SQL `count(*)`. Each match SHALL point to the kit's scoped count
(`testing/FR-912`), or to a filter on a tenant or record that the test
created.

#### Scenario: an unscoped count is refused {#testing/FR-913/S1}
- **GIVEN** an added line `assert Repo.aggregate(Run, :count) == 1` in a test
- **WHEN** `source_rules` runs
- **THEN** it fails on that line and names the kit's scoped count

#### Scenario: a scoped count is allowed {#testing/FR-913/S2}
- **GIVEN** an added line that counts with a `written_here()` condition
- **WHEN** `source_rules` runs
- **THEN** the row does not match that line

### Requirement: `testing/FR-914` — a settle runs and counts only the calling test's jobs

When a test calls the platform kit's settle or the engine kit's drain, the
call SHALL run only jobs that carry the caller's owner in their meta, or
that carry no owner and that the caller's open transaction wrote. Jobs left
behind by another test SHALL be neither run nor counted. The same scope SHALL
apply to the count of jobs left that a failed settle reports.

#### Scenario: another test's committed job is not run {#testing/FR-914/S1}
- **GIVEN** a job that another test committed onto a platform queue, and a test that enqueues one job of its own
- **WHEN** the test calls the platform kit's settle
- **THEN** only the test's own job has run, and the settle reports no jobs left

#### Scenario: the engine kit's drain is scoped too {#testing/FR-914/S2}
- **GIVEN** a stage job carrying another test's owner on the `stages` queue
- **WHEN** a test drains the engine queues
- **THEN** that job is still available

### Requirement: `testing/FR-915` — a process a test starts runs under the test's supervision

A test-hygiene row SHALL match a call in a test tree to `GenServer.start`,
`GenServer.start_link`, `Agent.start`, `Agent.start_link`, `Task.start`,
`Supervisor.start_link` or `DynamicSupervisor.start_link`. Each match SHALL
point to `start_supervised!/1`.

#### Scenario: an unsupervised start is refused {#testing/FR-915/S1}
- **GIVEN** an added line `{:ok, pid} = GenServer.start_link(Worker, [], name: Worker)` in a test
- **WHEN** `source_rules` runs
- **THEN** it fails on that line and names `start_supervised!/1`

### Requirement: `testing/FR-916` — a test never times its own work against a wall-clock budget

A test-hygiene row SHALL match a call to `:timer.tc` or to
`System.os_time` in a test tree. Each match SHALL point to a relative cost
compare, such as a query or reduction count, or to a quiet tier. The row
SHALL extend `testing/FR-048`, whose monotonic-deadline form the `polls` row
already catches.

#### Scenario: a timed assert is refused {#testing/FR-916/S1}
- **GIVEN** an added line `{us, _} = :timer.tc(fn -> render(view) end)` in a test
- **WHEN** `source_rules` runs
- **THEN** it fails on that line and names a relative cost compare

### Requirement: `testing/FR-917` — every pass on retry is recorded in a ledger every worktree shares

When the lane runner retries a failed test and the retry passes, it SHALL
append one row per test to `gatehouse/flakes.tsv` under the checkout's
common git directory. Each row SHALL hold the time, the test, its file, the
lane, the seed and the HEAD commit. A write that fails SHALL be printed and
SHALL NOT change the lane's result.

#### Scenario: a retry pass is recorded {#testing/FR-917/S1}
- **GIVEN** a lane in which one test fails and then passes when retried alone
- **WHEN** the lane finishes
- **THEN** the lane passes, and the ledger holds one row naming that test, its file, the lane, the seed and the commit

#### Scenario: two worktrees share the ledger {#testing/FR-917/S2}
- **GIVEN** two worktrees of one checkout, each with a lane whose test passes on retry
- **WHEN** both lanes finish
- **THEN** the one ledger holds both rows

### Requirement: `testing/FR-918` — a test over its flake budget fails the push until it is fixed or quarantined

The `quarantine` step (`mix gatehouse.quarantine --check`) SHALL read the flake ledger. It SHALL count each
test's rows from the last 14 days whose commit is not older than the last
commit that changed the test's file. When a test that is not quarantined
(`testing/FR-050`) has two or more such rows, the step SHALL fail in
`prepush` and report in `precommit`. The message SHALL name the test, its
rows, and the two ways out: fix it, or quarantine it with an owner and a
date. `GATEHOUSE_FLAKE_BUDGET=off` SHALL turn the failure into a report.

#### Scenario: a twice-flaky test fails the push {#testing/FR-918/S1}
- **GIVEN** a ledger with two retry-pass rows for one test in the last 14 days, after its file last changed
- **WHEN** `prepush` runs
- **THEN** the `quarantine` step fails, naming the test, both rows, fix and quarantine

#### Scenario: a change to the file clears the count {#testing/FR-918/S2}
- **GIVEN** the same two rows, and a later commit that changes the test's file
- **WHEN** `prepush` runs
- **THEN** the `quarantine` step passes

#### Scenario: precommit only reports {#testing/FR-918/S3}
- **GIVEN** a test over its flake budget
- **WHEN** `precommit` runs
- **THEN** it prints the test and its rows, and the step passes

### Requirement: `testing/FR-919` — the push repeat check runs the branch's tests until one fails

After the seeded runs (`testing/FR-079`, `testing/FR-903`), `package_repeat`
and `product_repeat` SHALL run the test files the branch adds or changes once
more with `--repeat-until-failure`. The count SHALL default to 10. Each run
SHALL hold a unit of the lanes' budget. A failure SHALL be reported with its
iteration and seed, and SHALL be told apart as seed-dependent or
load-sensitive the same way as in `testing/FR-079`.

#### Scenario: a test that fails one run in ten is caught {#testing/FR-919/S1}
- **GIVEN** a changed test file whose test fails once in every ten runs
- **WHEN** `package_repeat` runs
- **THEN** it reports that test with the iteration and seed that failed

### Requirement: `testing/FR-920` — a full run splits its lanes by recorded duration

A full lane run (`--full`) SHALL split each lane's files with the same
duration-balanced split that the affected run uses. A file with no recorded
duration SHALL count as the median. It SHALL NOT use ExUnit's
`--partitions` hashing.

#### Scenario: the slow files spread over the lanes {#testing/FR-920/S1}
- **GIVEN** recorded durations of 60 s, 50 s and twenty files of 1 s, and two lanes
- **WHEN** the full run plans its lanes
- **THEN** the 60 s and 50 s files land in different lanes, and the lanes' totals differ by at most the longest small file

### Requirement: `testing/FR-921` — a contract lane skips graders whose closure already passed

Lagrange's contract lanes SHALL skip a grader file when the store already
records a pass for its closure, in the same way the tier lanes skip their
files. A grader whose closure cannot be computed SHALL run.

#### Scenario: an untouched grader is not rerun {#testing/FR-921/S1}
- **GIVEN** a grader that passed, and a change that touches no module in its closure
- **WHEN** the gate plans its contract lanes
- **THEN** that grader is in no lane, and the run prints that it was recorded passing
