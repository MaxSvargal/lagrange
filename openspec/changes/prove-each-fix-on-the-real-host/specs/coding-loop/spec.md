## ADDED Requirements

### Requirement: `coding-loop/FR-1904` - the health pass runs each closed change's probe for 30 days

The health pass (`coding-loop/FR-1616`) SHALL, at most once per 24 hours per change, run the `Probe:` command of each change in the loop repository's checkout, archived or not, whose `{probe}` task (`verification/FR-1601`) was ticked in the last 30 days, when the probe's host is the host the pass runs on. It SHALL run the command read-only as the pass's own account, from the checkout root, with a 60 s bound. An exit other than 0, or the bound reached, SHALL be the finding `probe:CHANGE`, naming the change, its `Owner:` as addressee, the command, the exit or `timed out`, and the first 5 output lines. The pass SHALL record each run's change, time, exit and first line, and SHALL resolve the alert when the probe exits 0. A probe ticked more than 30 days ago SHALL NOT be run.

#### Scenario: a probe that fails after its change closed {#coding-loop/FR-1904/S1}
- **GIVEN** a fixture checkout with an archived change ticked 3 days ago whose probe is a script that prints `slot-builds resher: 7 apps built in slots` and exits 1, with `Owner: orchestrator`
- **WHEN** the health pass runs
- **THEN** it finds `probe:CHANGE` addressed to the orchestrator, naming the command, exit 1 and the printed line, and one alert item is open

#### Scenario: a passing probe resolves its alert, and runs once a day {#coding-loop/FR-1904/S2}
- **GIVEN** an open `probe:CHANGE` alert, then the probe script changed to exit 0, and two passes 10 minutes apart
- **WHEN** the health pass runs both times
- **THEN** the first pass runs the probe and resolves the alert, and the second pass does not run it again

#### Scenario: a hung probe and an old probe {#coding-loop/FR-1904/S3}
- **GIVEN** one change whose probe sleeps past the bound, and one whose probe task was ticked 31 days ago with a failing probe
- **WHEN** the health pass runs with the bound set to 1 s
- **THEN** it finds `probe:CHANGE` with `timed out` for the first, ends the command, and does not run the second
