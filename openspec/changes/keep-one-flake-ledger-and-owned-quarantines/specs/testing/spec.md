## ADDED Requirements

### Requirement: `testing/FR-1083` - every observed flake is one event

A flake SHALL be a `flake` event (`verification/FR-1127`) keyed by the
test, with its source: the recorder, for a failure under a closure key
with a recorded pass; the seed-repeat; the load harness; the
quarantine lane. A gate step that fails, then passes in the next run of
that gate on the same tree, SHALL be a `step_flake` event. Recording
SHALL NOT change an outcome.

A test key SHALL be `<app>/<path>:<name hash>`, at most 80 bytes with
no whitespace. When that form is longer or holds whitespace, the path
SHALL be replaced by `~` and the first 12 hex of SHA-256 over it; when
the app name still makes the key too long or holds whitespace, the app
name SHALL be replaced the same way. Every reader that prints a test
SHALL resolve either form to the test's file and name.

#### Scenario: a flip under one key {#testing/FR-1083/S1}
- **GIVEN** a fixture test that passes and is recorded, then fails with no file changed
- **WHEN** the second run ends
- **THEN** one `recorder` flake names it and the run still fails; had a dependency changed, none is written

#### Scenario: the seed-repeat {#testing/FR-1083/S2}
- **GIVEN** a fixture test that fails under odd seeds
- **WHEN** the seed-repeat runs it under four seeds
- **THEN** one `seed_repeat` flake names it with 2 of 4 seeds failed, and the step fails

#### Scenario: a step flake needs the same tree {#testing/FR-1083/S3}
- **GIVEN** a fixture gate step that fails while an untracked flag file exists
- **WHEN** it runs with the flag, then without it
- **THEN** one `step_flake` names the gate and step; with a tracked file changed between the runs, none

#### Scenario: a long key keeps its event {#testing/FR-1083/S4}
- **GIVEN** a fixture test whose plain key is over 80 bytes, in an app directory whose name holds a space
- **WHEN** it passes and is recorded, then fails with no file changed
- **THEN** one `recorder` flake is written with a key of at most 80 bytes and no whitespace, and `mix gatehouse.flake.rate` prints its name

#### Scenario: a failure under load {#testing/FR-1083/S5}
- **GIVEN** a fixture test that fails when a 50 ms computation takes longer than 60 ms
- **WHEN** `mix gatehouse.flake` runs it with `--repeat 5 --load 4` and at least one run fails
- **THEN** one `load` flake names its test key with the runs and the failed runs, and the exit status is the one `testing/FR-1047/S1` gives; a run of a steady test writes none

### Requirement: `testing/FR-1084` - a quarantine has an open owner and its evidence

The quarantine check SHALL refuse a tag whose owner is an archived
change, as it refuses an expired tag. It SHALL record each new tag once
as a `quarantined` event with owner and expiry, and warn without
refusing when the test has no `flake` event. `mix gatehouse.quarantine`
SHALL name a test releasable after 10 passing quarantine-lane runs in a
row.

#### Scenario: owner and evidence {#testing/FR-1084/S1}
- **GIVEN** one tag owned by an archived change and one owned by `max` with no flake event
- **WHEN** the check runs twice
- **THEN** the first tag is refused naming the archived owner; the second is recorded once, warned on each run, and passes

#### Scenario: releasable {#testing/FR-1084/S2}
- **GIVEN** a quarantined test with 10 passing runs after its last failure
- **WHEN** `mix gatehouse.quarantine` runs
- **THEN** it is named releasable; with 9 it is not

### Requirement: `testing/FR-1085` - flaky tests become register warnings and do not stop unrelated landings

The recorder SHALL count each test's runs per week. A test SHALL be
flaky with 2 or more flake events in 28 days, or a rate of 1% or more
over at least 20 runs, unless `.gatehouse.exs` sets other values. `mix
gatehouse.flake.rate` SHALL print each flaky test, the `warnings` step
SHALL report it as a `flake` warning, and `--register` SHALL add its
register row. A landing SHALL quarantine, not refuse, a failing test
with a flake event dated before the lane's first commit, owned by the
landing's change; any other failing test SHALL block.

#### Scenario: threshold and window {#testing/FR-1085/S1}
- **GIVEN** 2 flakes of `a` over 40 runs and 1 of `b` over 500 runs in 28 days, and one of `b` 40 days ago
- **WHEN** `mix gatehouse.flake.rate` runs
- **THEN** `a` is flaky and `b` is not

#### Scenario: a register warning {#testing/FR-1085/S2}
- **GIVEN** the events of S1 and an empty register
- **WHEN** the `warnings` step runs, then `--register --owner c`, then the step again
- **THEN** `a` is first unregistered, then matched by a row owned by `c` ending within 60 days

#### Scenario: only an earlier flake lets a landing pass {#testing/FR-1085/S3}
- **GIVEN** two fixture lanes whose landing runs fail one test each, the first test with a flake event before its lane's first commit
- **WHEN** both land
- **THEN** the first lands with a commit quarantining its test and the second is refused naming its test
