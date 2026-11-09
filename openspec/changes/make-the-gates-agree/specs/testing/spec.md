## ADDED Requirements

### Requirement: `testing/FR-938` — a lock has one writer, and a printed fix names it

Each lockfile a gate checks SHALL have one writer command, and a step whose fix changes that lock SHALL print that writer, never a hand edit or another tool's update. The prebuilt dependency lock's writer SHALL accept the packages to update, so an advisory fix is one command that leaves the lock's own check passing.

#### Scenario: an advisory in the prebuilt lock {#testing/FR-938/S1}
- **GIVEN** an advisory an in-range update fixes, held only by `docker/sandbox-prewarm/mix.lock`
- **WHEN** the dependency audit reports it
- **THEN** its fix line is `mix lagrange_gen.prewarm.lock --write --update <package>`, and running that line leaves both the audit and `prewarm_lock` passing

#### Scenario: the maintenance update {#testing/FR-938/S2}
- **GIVEN** a repository with a prebuilt template
- **WHEN** `mix lagrange.maintain` runs its `deps.update` step
- **THEN** the prebuilt lock is rewritten by its writer in the same commit, and `prewarm_lock` passes on that commit

### Requirement: `testing/FR-939` — a push gate's static checks do not wait on each other

In a push gate, a step that runs no test suite SHALL need no step but `compile`, so one run reports every static failure; only test stages SHALL wait on the static steps. The gate list check SHALL fail a list that declares an edge between two static steps.

#### Scenario: two static failures in one run {#testing/FR-939/S1}
- **GIVEN** a tree where the dependency audit and `prewarm_lock` both fail
- **WHEN** `mix prepush` runs
- **THEN** the summary names both failures with their fixes, neither reads skipped, and no test stage that waits on the static steps starts (the suites step waits only on the build writers, `testing/FR-1115`)

#### Scenario: a declared edge {#testing/FR-939/S2}
- **WHEN** a gate list declares a static step that needs another static step
- **THEN** `mix gates.check` fails naming both steps

### Requirement: `testing/FR-940` — the push hook reads a recorded pass

`mix prepush` SHALL record a pass for the commit it ran on when every step passed on a clean tree. The pre-push hook SHALL accept a push to `main` whose pushed head holds that record, and SHALL otherwise refuse it naming `mix prepush`, in both cases without starting a test step.

#### Scenario: a recorded head {#testing/FR-940/S1}
- **GIVEN** `mix prepush` passed on a clean tree at commit C
- **WHEN** C is pushed to `main`
- **THEN** the hook starts no test step and the push proceeds

#### Scenario: a head with no record {#testing/FR-940/S2}
- **GIVEN** the last recorded pass is on C's parent
- **WHEN** C is pushed to `main`
- **THEN** the hook refuses, names `mix prepush` and C, and starts no test step

#### Scenario: a dirty tree {#testing/FR-940/S3}
- **WHEN** `mix prepush` passes while a tracked file differs from the commit
- **THEN** no pass is recorded for the commit, and prepush says so at the end

### Requirement: `testing/FR-941` — the dependency audit reads every lock

The dependency audit SHALL read every git-tracked `mix.lock` in the repository, a prebuilt template's included, and SHALL name the lock with each finding.

#### Scenario: an advisory only in a template lock {#testing/FR-941/S1}
- **GIVEN** an advisory held by `docker/sandbox-prewarm/mix.lock` and by no other lock
- **WHEN** `deps.audit` runs
- **THEN** it fails naming that lock, the package and the lock's writer

#### Scenario: one advisory in three locks {#testing/FR-941/S2}
- **GIVEN** the same advisory in the root lock, an app's lock and the prebuilt lock
- **WHEN** `deps.audit` runs
- **THEN** one run names all three locks, each with its own writer

### Requirement: `testing/FR-1007` — a hand edit to a generated file fails the gate

Each generated file a project registers SHALL name one writer command. When a diff touches a registered file, a gate step SHALL run the writer on a scratch copy of the tree and SHALL fail when the writer's output differs from the committed file, naming the file and the writer as the fix.

#### Scenario: a hand-edited prebuilt lock {#testing/FR-1007/S1}
- **GIVEN** `docker/sandbox-prewarm/mix.lock` edited by hand so it differs from `mix lagrange_gen.prewarm.lock --write`
- **WHEN** the gate runs
- **THEN** it fails naming the lock and `mix lagrange_gen.prewarm.lock --write`

#### Scenario: a file its writer wrote {#testing/FR-1007/S2}
- **GIVEN** a registered file the writer rewrote and nothing else touched
- **WHEN** the gate runs
- **THEN** the step passes

#### Scenario: an untouched file {#testing/FR-1007/S3}
- **WHEN** a diff touches no registered file
- **THEN** the step runs no writer and reports nothing to check


### Requirement: `testing/FR-1021` — precommit gives a package's tests the verdict prepush gives them

Each check over a framework package's test tree SHALL have one verdict, blocking or reported, held in one table that the `package_tests` step and the suite testing those checks both read. The `package_tests` step in `mix precommit` SHALL run every check in that table over the packages a diff touches. A test subject key that two tests hold and the package's overlap baseline does not list SHALL be blocking, because a subject key grades correctness and `testing/FR-059` keeps framework subjects failing. A ceiling overflow SHALL stay reported.

#### Scenario: a subject key held three times {#testing/FR-1021/S1}
- **GIVEN** three tests in one package test file holding the subject key `deployment/FR-202/S2`
- **WHEN** `mix precommit` runs on a diff that touches that file
- **THEN** `package_tests` fails naming the key and the three tests

#### Scenario: a builder word {#testing/FR-1021/S2}
- **GIVEN** a package test holding a word the vocabulary check forbids
- **WHEN** `mix precommit` runs on a diff that touches it
- **THEN** `package_tests` fails naming the file, the line and the word

#### Scenario: a check outside the table {#testing/FR-1021/S3}
- **GIVEN** a package-test check that the suite asserts and the table does not hold
- **WHEN** the suite that tests the checks runs
- **THEN** it fails naming the check

#### Scenario: a ceiling overflow {#testing/FR-1021/S4}
- **GIVEN** a package whose test lines are over its `lines` row
- **WHEN** `mix precommit` runs on a diff that touches it
- **THEN** `package_tests` reports the overflow and does not fail

### Requirement: `testing/FR-1022` — the surface check reads each product at a recorded commit

The `package_surface` step SHALL read a product's callers from a checkout of that product at a commit the repository records, and SHALL NOT read a directory another step leaves behind. Its verdict SHALL name each product and the commit it read. Moving a product's recorded commit SHALL change one line. When a recorded commit cannot be fetched, the step SHALL end `skipped` for that product's rows, naming the product and the commit, and SHALL still check the rows the tree alone decides.

#### Scenario: the canary's copy changed {#testing/FR-1022/S1}
- **GIVEN** `tmp/canary/axonn` at a commit other than Axonn's recorded one
- **WHEN** `package_surface` runs twice on one tree, with the canary run between the two
- **THEN** both verdicts are the same and both name Axonn's recorded commit

#### Scenario: a product calls a dead row {#testing/FR-1022/S2}
- **GIVEN** `surface.baseline` marks `LagrangeTestKit.Clock.freeze/1` dead and the recorded Axonn commit calls it
- **WHEN** `package_surface` runs
- **THEN** it fails naming the function, Axonn and the commit

#### Scenario: moving a product's commit {#testing/FR-1022/S3}
- **WHEN** the bump command runs for Axonn
- **THEN** only Axonn's recorded commit changes, and it names the head of Axonn's `main`

#### Scenario: a commit that cannot be fetched {#testing/FR-1022/S4}
- **GIVEN** no network and no cached checkout of Axonn's recorded commit
- **WHEN** `package_surface` runs
- **THEN** Axonn's rows end `skipped` naming Axonn and the commit, and the package rows are still checked
