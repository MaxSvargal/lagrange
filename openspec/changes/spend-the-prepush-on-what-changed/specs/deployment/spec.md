## ADDED Requirements

### Requirement: `deployment/FR-395` - a prepush starts on a host that has room and logs its load

The prepush unit, before it runs `mix prepush`, SHALL wait while the 5-minute load average is over `PREPUSH_START_LOAD` (the role's default is the host's core count), reading it every `LAGRANGE_PREPUSH_POLL` seconds and writing one `waiting: load L over T` line to the run's log a minute. It SHALL start when the load is at or under the threshold, or after `PREPUSH_START_WAIT` minutes (default 20) with a `started over load L` line. A load it cannot read SHALL start the run at once with `load unknown`. The log SHALL hold `load start L` before the first step and `load end L` after the last, read as the threshold is read.

#### Scenario: a loaded host delays the start {#deployment/FR-395/S1}
- **GIVEN** `PREPUSH_START_LOAD=16` and a load reader that returns 40, 40, then 12
- **WHEN** a prepush starts
- **THEN** its log holds a `waiting: load 40` line before `load start 12`, and no step ran before the third reading

#### Scenario: a quiet host starts at once and logs both loads {#deployment/FR-395/S2}
- **GIVEN** `PREPUSH_START_LOAD=16` and a load reader that returns 5 then 9
- **WHEN** a prepush runs to its end
- **THEN** its log holds `load start 5` before the first step and `load end 9` after the last

#### Scenario: the wait is bounded {#deployment/FR-395/S3}
- **GIVEN** `PREPUSH_START_WAIT=1` and a load reader that always returns 40
- **WHEN** a prepush starts
- **THEN** it starts after one minute with `started over load 40` in its log

#### Scenario: an unreadable load does not hold the run {#deployment/FR-395/S4}
- **GIVEN** a load reader that fails
- **WHEN** a prepush starts
- **THEN** it starts at once and its log holds `load start unknown`
