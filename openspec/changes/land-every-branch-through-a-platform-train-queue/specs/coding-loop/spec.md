## ADDED Requirements

### Requirement: `coding-loop/FR-1671` - the health pass alerts on a stopped or stuck train queue

The health pass (`coding-loop/FR-1616`) SHALL read `trainq.txt` of the units directory (`deployment/FR-1625`) and find `trainq:unit` when the unit is not `active`; `trainq:idle:REPO` when a repository has queued entries, no flight, next or half train, no culprit search, and its oldest entry is over 30 minutes old, naming a pause when there is one; and `trainq:red:REPO:NAME` for each `RED NAME` or `HOTFIX-RED NAME` line over 60 minutes and under 24 hours old that no later line of its repository follows up. A `RED` SHALL count as followed up when a later line names NAME other than its own `HELD-RED`, or names the branch that `HELD-RED` held; a `HOTFIX-RED` when a later `HOTFIX`, `HOTFIX-GREEN` or `LANDED` line follows. No `trainq.txt` SHALL give no finding. Each finding SHALL be an alert item of `coding-loop/FR-1617`.

#### Scenario: a queue unit that is not active {#coding-loop/FR-1671/S1}
- **GIVEN** a `trainq.txt` whose unit line reads `inactive`
- **WHEN** the health pass runs
- **THEN** it finds `trainq:unit`; an `active` unit, a missing file and no units directory give none

#### Scenario: entries waiting with no train {#coding-loop/FR-1671/S2}
- **GIVEN** two Lagrange entries queued 40 minutes with no train, and a RESHER entry queued 50 minutes behind a flight
- **WHEN** the health pass runs
- **THEN** it finds `trainq:idle:lagrange` only; entries 20 minutes old or under a culprit search give none, and a paused repository's finding names its pause file

#### Scenario: a red with no follow-up {#coding-loop/FR-1671/S3}
- **GIVEN** a `RED` 90 minutes old whose `HELD-RED` branch no later Lagrange line names (only a RESHER line), and a `HOTFIX-RED` 75 minutes old with no later proof
- **WHEN** the health pass runs
- **THEN** it finds `trainq:red:lagrange:NAME` for both, the first with the RED line as evidence, the second with the fix-forward item in its act

#### Scenario: followed-up, young and old reds {#coding-loop/FR-1671/S4}
- **GIVEN** a `RED` whose held branch is queued again later, a `RED` followed by its `BISECT`, a `HOTFIX-RED` followed by a `HOTFIX-GREEN`, a `RED` 30 minutes old and a `RED` 2000 minutes old
- **WHEN** the health pass runs
- **THEN** it finds nothing
