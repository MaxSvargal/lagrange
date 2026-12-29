## ADDED Requirements

### Requirement: `testing/FR-1605` - an item whose files have no recorded time is not merged

When the queue is built, an item of which every test file has no recorded time (`Gatehouse.Tests.Prediction.fill/4` gave it a count times the per-test fallback) SHALL NOT be merged with another item (`testing/FR-1331`), whatever its predicted time, and SHALL stay as the cut made it. An item with at least one recorded file SHALL merge as `testing/FR-1331` says. The step report SHALL print the number of unrecorded items left unmerged when it is not zero.

#### Scenario: unrecorded items stay apart {#testing/FR-1605/S1}
- **GIVEN** directory D with nine items of 6 s whose files all have no record, and a floor of 60 s
- **WHEN** the queue is built
- **THEN** D yields nine items, each with its own files, and the report prints `9 unrecorded items left unmerged`

#### Scenario: recorded items still merge {#testing/FR-1605/S2}
- **GIVEN** directory D with three items of 6 s whose files all have a record, and a floor of 60 s
- **WHEN** the queue is built
- **THEN** D yields one item holding the three items' files, and the report prints no unrecorded line

#### Scenario: one recorded file makes an item mergeable {#testing/FR-1605/S3}
- **GIVEN** directory D with two items of 6 s, one whose files all lack a record and one with a single recorded file among unrecorded ones, and a floor of 60 s
- **WHEN** the queue is built
- **THEN** the first stays alone and the second is the only candidate, so D yields two items

### Requirement: `testing/FR-1606` - the per-test fallback time is a product setting

The time a test counts when the store holds no recorded test time SHALL be the `fallback_test_ms:` key of the project's `tests:` settings, an integer of at least 1, 100 when it is not set. `Gatehouse.Tests.Prediction.per_test/2` SHALL end in that value both when the directory has no recorded test and when the store has none. A value that is not a positive integer SHALL be refused when the settings are read.

#### Scenario: the setting replaces the constant {#testing/FR-1606/S1}
- **GIVEN** a store with no recorded test, `fallback_test_ms: 1500` and a file of four tests with no record
- **WHEN** its time is predicted
- **THEN** the file counts 6000 ms

#### Scenario: the default is today's value {#testing/FR-1606/S2}
- **GIVEN** a project that sets no `fallback_test_ms:`
- **WHEN** the settings are read and the same file is predicted
- **THEN** the setting is 100 and the file counts 400 ms

#### Scenario: a recorded median still wins {#testing/FR-1606/S3}
- **GIVEN** a store with recorded tests whose median is 40 ms and `fallback_test_ms: 1500`
- **WHEN** an unrecorded file of three tests is predicted
- **THEN** it counts 120 ms

#### Scenario: a bad value is refused {#testing/FR-1606/S4}
- **GIVEN** `fallback_test_ms: 0` and `fallback_test_ms: 1.5` in the project's `.gatehouse.exs`
- **WHEN** the settings are read
- **THEN** each raises a settings error naming the key
