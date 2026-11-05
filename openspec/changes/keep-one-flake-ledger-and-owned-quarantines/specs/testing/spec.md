## ADDED Requirements

### Requirement: `testing/FR-1083` - every observed flake is one event

A flake SHALL be recorded as a `flake` event in the events file of
`verification/FR-1127`, keyed by the test's app, file and a hash of its
name, with its source: the test recorder, when a test fails in a file
whose closure key has a recorded pass; the seed-repeat, when a test's
outcome follows the seed; the load harness, when it reproduces a
failure; and the quarantine lane, when a quarantined test fails. A gate
step that fails and then passes in the next run of the same gate on
the same tree, with nothing changed, SHALL be recorded as a
`step_flake` event. Recording SHALL NOT change any run's outcome.

#### Scenario: a failure on a key with a pass is a flake {#testing/FR-1083/S1}
- **GIVEN** a fixture app whose test passes and is recorded, then fails with no file changed because it reads a flag file the test sets
- **WHEN** the second run ends
- **THEN** one `flake` event from `recorder` names the test, and the run's exit status is the failing one

#### Scenario: a changed dependency is not a flake {#testing/FR-1083/S2}
- **GIVEN** the fixture of S1 with a module the test depends on changed between the two runs
- **WHEN** the second run fails
- **THEN** no `flake` event is written

#### Scenario: the seed-repeat records what it names {#testing/FR-1083/S3}
- **GIVEN** a fixture app with a test that fails under odd seeds
- **WHEN** the seed-repeat runs it under four seeds
- **THEN** one `flake` event from `seed_repeat` names the test with 2 seeds failed of 4, and the step fails as today

#### Scenario: a step that fails then passes on the same tree {#testing/FR-1083/S4}
- **GIVEN** a fixture gate whose step fails while a flag file exists, run once with the flag and once after the flag is removed outside the tree
- **WHEN** the second run passes
- **THEN** one `step_flake` event names the gate and step; and when a tracked file changes between the two runs instead, none is written

### Requirement: `testing/FR-1084` - a quarantine has an open owner, an expiry and its evidence

The quarantine check SHALL refuse a tag whose owner names an archived
change, as it refuses an expired one. For each tag it has not recorded,
it SHALL append a `quarantined` event holding the test, the owner and
the expiry, 14 days after the tag's date. It SHALL warn, and not
refuse, when the tagged test has no `flake` event. The quarantine lane
SHALL record each quarantined test's outcome, and `mix
gatehouse.quarantine` SHALL list each tag with its owner, expiry, flake
count and passes in a row, naming it releasable after 10 passes in a
row.

#### Scenario: an archived owner expires the tag {#testing/FR-1084/S1}
- **GIVEN** a fixture tree with a tag dated today whose owner is a change in `openspec/changes/archive/`
- **WHEN** the quarantine check runs
- **THEN** it refuses the tag, naming the owner as archived and the fix

#### Scenario: a tag is recorded once and warned without evidence {#testing/FR-1084/S2}
- **GIVEN** a fixture tree with one tag, owner `max`, and no `flake` event for its test
- **WHEN** the check runs twice
- **THEN** one `quarantined` event with expiry 14 days after the tag's date is written, each run prints a warning naming the test, and both runs pass

#### Scenario: a steady quarantined test is releasable {#testing/FR-1084/S3}
- **GIVEN** a quarantined fixture test with 10 passing `quarantine_run` events after its last failure
- **WHEN** `mix gatehouse.quarantine` runs
- **THEN** it names the test `releasable`; with 9 it does not

### Requirement: `testing/FR-1085` - flake rate per test feeds the warnings register

The test recorder SHALL count each test's runs per week. `mix
gatehouse.flake.rate` SHALL print, for each test with a `flake` event
in the window, 28 days unless `--days` says otherwise, its flakes, runs
and rate, and mark it flaky when it has at least the configured number
of flake events or at least the configured rate over at least the
configured runs. The `warnings` gate step SHALL report each flaky test
as a `flake` warning keyed by the test, and `--register` SHALL append a
register row for each flaky test with none. A landing run SHALL NOT be
refused for a failing test that has a `flake` event dated before the
lane's first commit; it SHALL quarantine that test with the landing's
change as owner and run the step again. Any other failing test SHALL
block as before.

#### Scenario: rate and threshold {#testing/FR-1085/S1}
- **GIVEN** fixture events with 2 flakes of test `a` over 40 runs and 1 flake of test `b` over 500 runs within 28 days, and one flake of `b` 40 days ago, under the defaults
- **WHEN** `mix gatehouse.flake.rate` runs
- **THEN** it prints `a` with rate 0.05 marked flaky and `b` with 1 flake over 500 runs not flaky

#### Scenario: a flaky test is a warning that needs a row {#testing/FR-1085/S2}
- **GIVEN** the events of S1 and an empty warnings register
- **WHEN** the `warnings` step runs, then `mix gatehouse.flake.rate --register --owner keep-one-flake-ledger-and-owned-quarantines` runs, then the step runs again
- **THEN** the first run reports `a` as an unregistered `flake` warning and the second reports it with its new row, whose `until:` is at most 60 days ahead

#### Scenario: an old flake does not stop a landing {#testing/FR-1085/S3}
- **GIVEN** a fixture lane whose landing run fails one test that has a `flake` event dated before the lane's first commit, and a second fixture lane failing a test with no earlier `flake` event
- **WHEN** both land
- **THEN** the first lands with a commit quarantining the test, owner the landing's change, and a `quarantined` event; the second is refused naming the failing test
