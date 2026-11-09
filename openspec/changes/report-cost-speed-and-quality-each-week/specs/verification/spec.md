## ADDED Requirements

### Requirement: `verification/FR-1130` - lead time, first-pass rate and rework per change and per lane

`mix gatehouse.metrics` SHALL compute, for each lane landed in the
window and each change with a task landed in it: the lead time, for a
lane from its `lane_started` event or else its first commit to its
landing on the base, and for a change from the commit that approved it
to its last landing in the window; the first-pass gate rate, the share
of attempts that passed on their first run, an attempt being the runs
of one gate on one lane up to and including a passing run, both raw and
with failures followed by a `step_flake` counted as passes; and the
rework, the counts of reverts of its landings, SCR files added under
the change, loop repair rounds, returned landings and extra runs of
failed attempts.

#### Scenario: attempts, not heads {#verification/FR-1130/S1}
- **GIVEN** fixture `gate_run` events of `precommit` on lane `lane/x` in the order failed, ok, ok, failed, failed, ok, each on a different head
- **WHEN** the metrics are computed
- **THEN** the lane has 3 attempts and a raw first-pass rate of 1/3

#### Scenario: a flake does not count against the first pass {#verification/FR-1130/S2}
- **GIVEN** the events of S1 with a `step_flake` event for the first failed run's only failed step
- **WHEN** the metrics are computed
- **THEN** the raw rate is 1/3 and the adjusted rate 2/3

#### Scenario: lead time and rework {#verification/FR-1130/S3}
- **GIVEN** a fixture repository where change `c` is approved at 09:00, lane `lane/c` starts at 09:30 and lands at 11:00, a revert of that landing follows at 12:00, and one SCR file is added under `c`
- **WHEN** the metrics are computed for that day
- **THEN** the lane's lead time is 90 minutes, the change's 120 minutes, and the change's rework counts 1 revert and 1 SCR

### Requirement: `verification/FR-1131` - escaped defects are attributed to the landing that introduced them

An escaped defect SHALL be a blocking gate step that passed on a
first-parent head of the base and failed on a later head with no run of
it between, or a revert of a landing on the base. A failure followed by
a `step_flake` event, a step whose outcome is `environment`, and a test
quarantined at the failing head SHALL NOT be defects. A defect SHALL be
attributed to the one landing between the two heads, or listed as
ambiguous with every landing between them when there are several, and
counted once in the total either way.

#### Scenario: one landing between green and red {#verification/FR-1131/S1}
- **GIVEN** a fixture base history: head `A` with `prepush/test` ok, the merge of lane `x`, then head `B` with `prepush/test` failed
- **WHEN** the metrics are computed
- **THEN** one escaped defect is attributed to lane `x`'s landing

#### Scenario: two landings make it ambiguous {#verification/FR-1131/S2}
- **GIVEN** the history of S1 with the merges of lanes `x` and `y` between `A` and `B`
- **WHEN** the metrics are computed
- **THEN** the total is 1, attributed to neither lane, and the defect is listed as ambiguous naming both

#### Scenario: flakes and environments are not defects; a revert is {#verification/FR-1131/S3}
- **GIVEN** the history of S1 with a `step_flake` event for the failure at `B`, then a second history whose failure at `B` has outcome `environment`, then a third with no failed run and a revert of lane `x`'s merge
- **WHEN** the metrics are computed for each
- **THEN** the first two have no defect and the third has one attributed to lane `x`'s landing

### Requirement: `verification/FR-1132` - cost per accepted landed task, per change and per class

The metrics SHALL count a task as landed when a first-parent commit on
the base ticks it, and as accepted when it is landed, its landing is
not reverted within 14 days, and, for a change of critical blast
radius, the person accepted it in the review record. They SHALL report
tokens by kind and list-price USD per change, per task class and for
overhead, overhead being spend with no change or by the orchestrator,
and the north-star USD per accepted landed task, the window's whole
spend over its accepted landed tasks. Subagent spend SHALL count toward
the change its events name. USD over usage with an unpriced model
SHALL be shown as a lower bound with the count of unpriced events.

#### Scenario: a reverted task is spend without acceptance {#verification/FR-1132/S1}
- **GIVEN** fixture `agent_usage` events of 2 USD on task `c/1.1` and 3 USD on task `c/1.2`, both ticked on the base, and the landing of `c/1.2` reverted 3 days later
- **WHEN** the metrics are computed
- **THEN** accepted tasks are 1 and the north-star is 5.00 USD per accepted task

#### Scenario: subagents count, the orchestrator is overhead {#verification/FR-1132/S2}
- **GIVEN** the events of S1 without the revert, plus 1 USD of subagent usage naming change `c` and 4 USD of orchestrator usage naming no change
- **WHEN** the metrics are computed
- **THEN** change `c` costs 6.00 USD, overhead is 4.00 USD, and the north-star is 5.00 USD per accepted task

#### Scenario: critical work waits for the person {#verification/FR-1132/S3}
- **GIVEN** a change of blast radius `critical` with one ticked task and no person acceptance in its review record, then the same with acceptance
- **WHEN** the metrics are computed for each
- **THEN** the task is not accepted in the first and accepted in the second

#### Scenario: unpriced usage is a lower bound {#verification/FR-1132/S4}
- **GIVEN** the events of S1 without the revert and one more event on `c/1.1` with null USD
- **WHEN** the report prints
- **THEN** the cost of `c/1.1` reads `>= 2.00 (1 unpriced)`

### Requirement: `verification/FR-1133` - waits, agent reliability and review quality are reported

The metrics SHALL report, per thing waited on, the count, median and
p90 of `wait` events, and the number of open person items with the age
of the oldest; per lane and per actor, the hand-back failures, resumes,
nudges, questions asked under a never-ask brief and stalls; and for
review, the share of findings confirmed among those confirmed or
dismissed, and the misses: lanes whose review had no blocking finding
and whose next gate run or landing failed, plus escaped defects
attributed to a reviewed landing.

#### Scenario: waits by kind {#verification/FR-1133/S1}
- **GIVEN** fixture `wait` events on `heavy_run` of 0, 0, 10 and 50 seconds and on `person` of 7 minutes, and one `person_item` opened 3 days ago and not closed
- **WHEN** the metrics are computed
- **THEN** `heavy_run` has count 4 and median 5 seconds, `person` has count 1, and one person item is open aged 3 days

#### Scenario: reliability per lane {#verification/FR-1133/S2}
- **GIVEN** fixture `agent_reliability` events for lane `x`: one hand-back failure, two resumes, one question with `never_ask` true and one without
- **WHEN** the metrics are computed
- **THEN** lane `x` shows 1 hand-back failure, 2 resumes and 1 question under a never-ask brief

#### Scenario: review confirmed share and misses {#verification/FR-1133/S3}
- **GIVEN** fixture dispositions of 3 confirmed and 1 dismissed findings, and a lane whose review had no blocking finding followed by a failed landing run
- **WHEN** the metrics are computed
- **THEN** the confirmed share is 0.75 and the misses are 1

### Requirement: `verification/FR-1134` - one weekly report with a north-star, guardrails and ratcheted targets

`mix gatehouse.metrics` SHALL print, for the last full ISO week unless
told otherwise, the north-star (USD per accepted landed task, median
and p90 lane lead time), the guardrails (escaped defects per 10
landings, flakes per 100 test runs), each figure's values for the four
weeks ending with it, each figure's target from the targets file with
`ok` or `MISSED`, the tables of `verification/FR-1130` to `FR-1133`,
and a data-quality line counting events, the shares with a known lane
and an inferred actor, imported, excluded and skipped test events,
unparsed sessions and unpriced usage. A figure over fewer than 5
landings SHALL print its count and no ratio. `--write` SHALL only move
a target to a stricter value the four weeks met, and `--raise` SHALL
loosen one only with a named change, recorded in the file. The command
SHALL exit 0 whatever the figures, SHALL accept `--repo` more than once
to report several checkouts, and SHALL append a `metrics_week` event
holding the computed figures.

#### Scenario: a missed target does not fail {#verification/FR-1134/S1}
- **GIVEN** a fixture repository whose week has 10 landings and 2 escaped defects, and a target of 1.0 escaped defects per 10 landings
- **WHEN** `mix gatehouse.metrics` runs
- **THEN** it prints the guardrail as 2.0 with `MISSED` and exits 0

#### Scenario: targets only tighten without a change {#verification/FR-1134/S2}
- **GIVEN** a target of 60 minutes median lead time and four weeks at 50, 45, 55 and 40
- **WHEN** `--write` runs, then `--raise lead_time_median 70` runs without `--change`, then with `--change some-change`
- **THEN** the target becomes 55, the first raise is refused naming the missing change, and the second sets 70 with `some-change` in the owner column

#### Scenario: a thin week and the data line {#verification/FR-1134/S3}
- **GIVEN** a fixture week with 3 landings and 100 events: 10 marked test, 4 excluded, and 20 of the other 86 with actor inferred
- **WHEN** the report prints
- **THEN** the north-star shows `3 landings` and no ratio, and the data line reads 86 events, 10 test rows skipped, 4 excluded and 23% actor inferred

#### Scenario: several repositories {#verification/FR-1134/S4}
- **GIVEN** two fixture checkouts with 6 and 4 landings in the week
- **WHEN** the command runs with `--repo` naming each
- **THEN** it prints one column per checkout and a total of 10 landings, and each checkout's events file gains one `metrics_week` event
