## ADDED Requirements

### Requirement: `observability/FR-017` - raw batches are kept by the day and expire a day at a time

The platform SHALL keep each received batch raw for the configured number of days, 7 by default, and SHALL remove an expired day of batches as a whole, without deleting rows one by one. A batch that arrives already older than the retention SHALL still be folded into the rollups and SHALL not be kept raw.

#### Scenario: an expired day goes at once {#observability/FR-017/S1}
- **GIVEN** a retention of 7 days and batches received on each of the last 9 days
- **WHEN** the expiry job runs
- **THEN** the batches of the two oldest days are gone, the other 7 days are untouched, and no `DELETE` statement ran

#### Scenario: a late batch is rolled up, not kept raw {#observability/FR-017/S2}
- **GIVEN** a retention of 7 days
- **WHEN** an agent sends a buffered batch whose points are 8 days old
- **THEN** its points are in the minute and hour rollups of their own minutes, and no raw batch of it is kept

### Requirement: `observability/FR-018` - every metric point is folded into minute and hour rollups of its source

Each metric point of a kept batch SHALL be folded into the rollup of its minute and its source, and each minute into the rollup of its hour. A source's minute rollups SHALL be kept 14 days and its hour rollups 400 days. A monotonic counter SHALL be folded as its increase since the previous point, and a decrease SHALL count as a reset whose increase is the new value. Folding the same batch twice SHALL leave the rollups as folding it once.

#### Scenario: a gauge folds into min, max, sum and count {#observability/FR-018/S1}
- **GIVEN** `system.cpu.utilization` points 0.2, 0.6 and 0.4 from one source within one minute
- **WHEN** they are folded
- **THEN** that minute's row holds min 0.2, max 0.6, sum 1.2 and count 3, and the hour's row counts them too

#### Scenario: a counter reset is not a negative increase {#observability/FR-018/S2}
- **GIVEN** counter points 100, 160 and then 20 after a restart
- **WHEN** they are folded
- **THEN** the increase is 60 plus 20, 80

#### Scenario: a repeated fold changes nothing {#observability/FR-018/S3}
- **WHEN** the fold job runs twice over the same batches
- **THEN** every minute and hour row equals its value after the first run

### Requirement: `observability/FR-019` - a series is read at the finest resolution its range allows

Reading a metric of a source over a range SHALL answer from raw batches for a range up to 6 hours, from minute rollups up to 14 days and from hour rollups beyond, SHALL return at most 2,000 points by moving to the next coarser resolution, and SHALL name the resolution it used. A range with no data SHALL answer an empty series, not an error.

#### Scenario: the range picks the resolution {#observability/FR-019/S1}
- **WHEN** one metric of one source is read for the last hour, the last 7 days and the last 90 days
- **THEN** the answers name `raw`, `minute` and `hour`, each with at most 2,000 points

#### Scenario: too many points move it coarser {#observability/FR-019/S2}
- **WHEN** a metric is read for the last 6 hours from a source sending every second
- **THEN** the answer names `minute` and holds 360 points

#### Scenario: a silent source reads empty {#observability/FR-019/S3}
- **WHEN** a metric no source has sent is read
- **THEN** the answer is an empty series naming its resolution

### Requirement: `observability/FR-020` - a state record replaces its subject and leaves one event of the change

A state record SHALL replace the current value of its subject, and SHALL append one event that names the subject with its old and new value only when the value changed. Reading a subject's history SHALL return those events. State SHALL never be kept as a sampled series.

#### Scenario: a repeated state leaves no event {#observability/FR-020/S1}
- **GIVEN** the subject `openspec.change/keep-the-live-cluster` with the value `approved`
- **WHEN** the same value is received twice and then `in-progress`
- **THEN** the current value is `in-progress` and its history holds one event, from `approved` to `in-progress`

### Requirement: `observability/FR-021` - a kept record is published once to live readers

Each kept batch SHALL be published once to its source's topic, and each state change once to the topic of its subject's kind, after the record is committed. A reader that subscribes after a record was published SHALL not receive it.

#### Scenario: a subscriber hears a batch once {#observability/FR-021/S1}
- **GIVEN** a process subscribed to source A's topic
- **WHEN** A's batch with sequence 7 is received twice
- **THEN** the process receives one message naming sequence 7
