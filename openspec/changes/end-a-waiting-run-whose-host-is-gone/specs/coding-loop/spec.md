## ADDED Requirements

### Requirement: `coding-loop/FR-12424` - the watch ends a waiting run whose host and kept work are gone

At each tick the watch SHALL end `abandoned` each run that has waited for
more than 7 days, whose loop's worktree parent directory does not exist on
this host and whose kept work is not in the repository, with the reason
`its host is gone: PATH is not here and neither is its kept work`; it SHALL
close the run's ask and settle its loop as `coding-loop/FR-2237` does. A run
of another checkout SHALL end so when that checkout is not on this host and
recorded no event for 7 days. A directory the watch may not read counts as
present. A run whose kept work is here SHALL keep waiting for its answer.

#### Scenario: a week-old run of a gone host ends at a tick {#coding-loop/FR-12424/S1}
- **GIVEN** a waiting run whose loop's worktree lay under a directory this host lacks and whose kept ref is not in the repository
- **WHEN** the watch ticks 6 days and then 8 days after the run began
- **THEN** the run still waits after the first tick, and after the second it is `abandoned` with a reason naming the path, its ask is closed, and its loop is `abandoned` and holds no key

#### Scenario: kept work that is here keeps the run {#coding-loop/FR-12424/S2}
- **GIVEN** the waiting run of S1 whose kept ref is in the repository
- **WHEN** the watch looks for gone hosts 30 days later
- **THEN** the run still waits

#### Scenario: a checkout this host lacks {#coding-loop/FR-12424/S3}
- **GIVEN** a run that has waited 9 days in a checkout this host lacks, which recorded an event today
- **WHEN** the watch looks for gone hosts now and again 8 days later
- **THEN** the run waits after the first look and is ended, its ask closed, after the second
