## ADDED Requirements

### Requirement: `testing/FR-1250` - a repeat failure in a file the diff does not touch is rerun at the base

When the seed repeat fails a test in a file outside the diff's changed
paths, the step SHALL rerun that file at the base sha with the failing
seed, three times unless configured, within a deadline. A failure of the
same test in any rerun SHALL attribute the failure to the base. A test
that passes every rerun, or whose rerun cannot finish, SHALL stay the
lane's, and its finding SHALL name the seed, the base sha and the reruns'
outcome. A failure in a file the diff touches SHALL NOT be rerun.

#### Scenario: a test that fails at the base too {#testing/FR-1250/S1}
- **GIVEN** a fixture repository whose base holds a test that fails under odd seeds, and a lane that changes another file of the package
- **WHEN** `package_repeat` runs on the lane and the test fails under seed 3
- **THEN** the step reruns that file at the base sha with seed 3 and attributes the failure to the base

#### Scenario: a test that passes at the base {#testing/FR-1250/S2}
- **GIVEN** a lane whose change to a module makes an untouched test of it fail under every seed
- **WHEN** `package_repeat` runs on the lane
- **THEN** the step fails naming the test, the seed, the base sha and `passed 3 of 3 at the base`

#### Scenario: a touched file and an unanswered base {#testing/FR-1250/S3}
- **GIVEN** a lane whose failing test is in a file it changed, and another lane whose base rerun exceeds a 1 second deadline
- **WHEN** `package_repeat` runs on each
- **THEN** the first fails with no rerun, and the second fails naming the deadline

### Requirement: `testing/FR-1251` - a base flake is recorded and opened, and does not fail the hand-back

A failure attributed to the base (`testing/FR-1250`) SHALL be a `flake`
event of source `base_rerun` with the test key, the seed, the base sha and
the reruns, and SHALL open one flake item per test key in the warnings
register with an owner and an end date. It SHALL NOT fail the step for that
test, and the hand-back SHALL list it under base findings. A later base
flake of the same test SHALL add an event and keep the one item.

#### Scenario: the event, the item and a green step {#testing/FR-1251/S1}
- **GIVEN** the base flake of `testing/FR-1250/S1` and an empty register
- **WHEN** the step ends
- **THEN** one `base_rerun` flake event names the test with seed 3 and the base sha, the register holds one row for its test key, and the step passes

#### Scenario: the hand-back lists it and stays green {#testing/FR-1251/S2}
- **GIVEN** a lane whose only failure is that base flake
- **WHEN** `mix gatehouse.handback` runs
- **THEN** the verdict is `ok`, and its base findings name the test, the seed, the base sha and the register row

#### Scenario: the second sighting {#testing/FR-1251/S3}
- **GIVEN** the item of S1 and a later lane whose repeat hits the same base flake
- **WHEN** that lane's step ends
- **THEN** a second `base_rerun` event is written and the register still holds one row for the test
