## ADDED Requirements

### Requirement: `engine/FR-600` — a map item may be an async job

A map item's step SHALL be able to answer that it submitted a job. Its stage SHALL
hold the job's reference and deadline, and its status SHALL be read on its own schedule
or from a signal naming that job. The map's concurrency bound SHALL count open jobs.
The map SHALL join when every item has ended, with results in item order, whatever
order the jobs ended in. A run cancelled with jobs open SHALL cancel each open job.

#### Scenario: jobs end in any order {#engine/FR-600/S1}
- **GIVEN** a map over three items whose step submits to a fake job provider
- **WHEN** the fake completes items 2, 0 and 1, in that order
- **THEN** the run moves to the map's next step once, with results in item order 0, 1, 2

#### Scenario: open jobs count against concurrency {#engine/FR-600/S2}
- **GIVEN** a map over four items with `max_concurrency: 2`
- **WHEN** the run starts and the fake completes no job
- **THEN** the fake holds two jobs, and it holds a third only after one of them completes

#### Scenario: one item's deadline ends only that item {#engine/FR-600/S3}
- **GIVEN** an item's job past its deadline, with the fake still answering pending
- **WHEN** the next check runs
- **THEN** the status is read once more, the job is cancelled, and that item ends as `:job_timeout` while the others stay open

#### Scenario: cancelling a run cancels every open job {#engine/FR-600/S4}
- **GIVEN** a run with two open item jobs
- **WHEN** the run is cancelled
- **THEN** the fake records a cancel for each, and the run holds no reservation for them

#### Scenario: a signal ends only the item it names {#engine/FR-600/S5}
- **GIVEN** a run with two open item jobs
- **WHEN** a job signal names one of them, and the same signal arrives again
- **THEN** that item ends once, its share settles once, and the other stays open

### Requirement: `engine/FR-601` — a map's items are reserved together, and each settles its own share

When a map's item step declares an estimate, the engine SHALL estimate every item at
dispatch and SHALL reserve the sum in one atomic reservation (`metering/FR-034`). A sum
that does not fit SHALL park the run with no item started. Each item's stage SHALL hold
its own share, SHALL settle that share at its actual cost once when its job ends, and
SHALL return it in full when the item fails. A retried item SHALL reuse its share. A
share whose stage's lease lapsed SHALL be settled as `metering/FR-034` says of a
reservation.

#### Scenario: a sum that does not fit starts nothing {#engine/FR-601/S1}
- **GIVEN** a run with 30 of budget left and a map over five items estimated at 10 each
- **WHEN** the map is reached
- **THEN** the run parks at `:budget_reached`, the fake holds no job, and the reserved amount is unchanged

#### Scenario: a share settles at the actual cost {#engine/FR-601/S2}
- **GIVEN** a map over three items estimated at 10, all reserved
- **WHEN** one job ends costing 6
- **THEN** the run's reserved amount falls by 10 and its spend rises by 6, and the other two shares are unchanged

#### Scenario: a failed item returns its share {#engine/FR-601/S3}
- **WHEN** an item's job fails with its share reserved at 10
- **THEN** the run's reserved amount falls by 10 and its spend is unchanged

#### Scenario: a retry does not reserve twice {#engine/FR-601/S4}
- **GIVEN** an item step that answers `{:retry, reason}` once and then submits
- **WHEN** the item runs its two attempts
- **THEN** the run's reserved amount rose once for that item

#### Scenario: a parked map resumes whole {#engine/FR-601/S5}
- **GIVEN** a run parked at a map whose sum did not fit
- **WHEN** the gate is lifted with enough budget
- **THEN** the sum is reserved once, and the items start with the concurrency bound

### Requirement: `engine/FR-602` — a map may keep going past a failed item

A map SHALL declare what an item's failure does, and the default SHALL fail the run as
it does today. A map that declares `on_item_failure: :continue` SHALL record an item
that ended in failure, after its attempts, with its index and a reason a person can
read, and SHALL leave the run and the other items running. When every item has ended,
the map SHALL finish with the successful results and the failures, and the run SHALL
move to its next step, including when every item failed.

#### Scenario: one failure, two results {#engine/FR-602/S1}
- **GIVEN** a map over three items that declares `on_item_failure: :continue`
- **WHEN** the fake fails item 1 and completes the others
- **THEN** the run moves to the next step, whose state holds the results of items 0 and 2, and a failure naming item 1 and its reason

#### Scenario: attempts run out before an item counts as failed {#engine/FR-602/S2}
- **GIVEN** a map with `attempts: 3` and `on_item_failure: :continue`, and an item that answers `{:retry, reason}` every time
- **WHEN** the map runs
- **THEN** the item ran three attempts and is recorded as failed once

#### Scenario: the default still fails the run {#engine/FR-602/S3}
- **GIVEN** a map that declares nothing about item failure
- **WHEN** an item's job fails
- **THEN** the run fails with `:execution_failed`, and finished stages are compensated as before

#### Scenario: every item failed {#engine/FR-602/S4}
- **GIVEN** a map over two items that declares `on_item_failure: :continue`
- **WHEN** the fake fails both
- **THEN** the map finishes with no results and two failures, the run moves to the next step, and its spend is unchanged
