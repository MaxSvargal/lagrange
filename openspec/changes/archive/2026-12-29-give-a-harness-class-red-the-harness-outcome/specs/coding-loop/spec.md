## MODIFIED Requirements

### Requirement: `coding-loop/FR-527` - the watch reports each day's gate time by outcome and the turns that made no edit

Each `gate_run` event SHALL carry one outcome: `green` for exit 0,
`capped` for exit 75, `harness` for environment kind `harness` or for a run
whose class by `coding-loop/FR-1925` is `harness`,
`red_person` when every blocking finding is person-owned, and `red_agent`
otherwise. Once per UTC day the watch SHALL record one `gate_spend` event
for the day before, per repository, holding per outcome the count of gate
runs and their summed wall time, the count of coder turns with their wall
time, and the count of those turns that made no edit with their wall time.
`mix lagrange.loop status` SHALL print the newest `gate_spend` as one line
that gives each outcome's hours and the share of gate time that was not
green, and the share of turns that made no edit. A `gate_run` with no
outcome SHALL count by its exit: 0 as `green`, 75 as `capped`, any other
as `red_agent`.

#### Scenario: one day's figures {#coding-loop/FR-527/S1}
- **GIVEN** the day before holds `gate_run` events of 2 h `green`, 3 h `red_agent`, 1 h `red_person` and 1 h `capped`, and 4 turns of which 3 made no edit
- **WHEN** the watch's daily pass runs
- **THEN** one `gate_spend` event for that day holds those hours per outcome and turns 4, no edit 3, and `status` prints `71%` of gate time not green and `75%` of turns with no edit

#### Scenario: once per day {#coding-loop/FR-527/S2}
- **WHEN** the watch ticks twice on the same UTC day
- **THEN** one `gate_spend` event exists for the day before

#### Scenario: events from before this change {#coding-loop/FR-527/S3}
- **GIVEN** `gate_run` events with no outcome, exits 0, 1 and 75
- **WHEN** the daily pass runs
- **THEN** they count as `green`, `red_agent` and `capped`

#### Scenario: a harness-class red is a harness outcome {#coding-loop/FR-527/S4}
- **GIVEN** a gate run that exited 124 on wall time, whose check has no environment kind and whose class by `coding-loop/FR-1925` is `harness`
- **WHEN** its outcome is read
- **THEN** it is `harness`, and `status` and `metrics --gate-time` give it the same hours under `harness`

## ADDED Requirements

### Requirement: `coding-loop/FR-2256` - a deps fetch failure is its own cause

A gate run whose log shows a deps fetch that could not find the pinned commit ("reference is not a tree" or "not our ref") SHALL carry the cause `deps_fetch` and the class `harness` in the `coding-loop/FR-1925` report, and SHALL NOT be reported with an unknown cause.

#### Scenario: the pinned commit is missing on the fetch route {#coding-loop/FR-2256/S1}
- **GIVEN** a gate run whose `mix deps.get` failed with "fatal: reference is not a tree: 39113bdf38"
- **WHEN** the gate time report reads the run
- **THEN** its cause is `deps_fetch` and its class is `harness`
