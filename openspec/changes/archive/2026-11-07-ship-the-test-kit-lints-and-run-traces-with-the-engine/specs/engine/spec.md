## ADDED Requirements

### Requirement: `engine/FR-597` - the coverage task reaches the formatter

`mix lagrange.engine.test.coverage --pipeline <module>` SHALL run the test
suite with `Lagrange.Engine.Test.CoverageFormatter` and pass each named
pipeline to it through the variable the formatter reads, so the output
holds each named pipeline's unreached declarations (`engine/FR-448`).

#### Scenario: a named pipeline is reported {#engine/FR-597/S1}
- **WHEN** the task runs with `--pipeline` naming the echo pipeline over a suite that runs no echo test
- **THEN** the output names the echo pipeline with its stage `say` among the unreached

### Requirement: `engine/FR-598` - an operator prints one run's events from a terminal

`mix lagrange.engine.run.trace <run_id>` SHALL print the run's row and
every event of the run in insertion order, each event whole. With
`--list` it SHALL print the most recent runs with their id, pipeline,
state and age. It SHALL start the engine's repo and nothing else, so no
parked run resumes.

#### Scenario: a run's events in order {#engine/FR-598/S1}
- **GIVEN** a run with three events
- **WHEN** the trace runs for its id
- **THEN** it prints the run's state and the three events in insertion order with their payloads

#### Scenario: the repo alone starts {#engine/FR-598/S2}
- **GIVEN** a parked run whose job is due
- **WHEN** the trace runs
- **THEN** the job is still available afterwards and the run is still parked

### Requirement: `engine/FR-599` - a run's timeline merges the product's spans

`mix lagrange.engine.run.timeline [<run_id>]` SHALL print a waterfall of
the run, or of the latest run with no id, in milliseconds from the run's
start: a row per stage attempt, gate and job of the run, and a row per
span that each module in `config :lagrange_engine,
Lagrange.Engine.Timeline, sources:` returns from its `spans/1` callback.

#### Scenario: a product's span joins the waterfall {#engine/FR-599/S1}
- **GIVEN** a run with two stage attempts and a configured source returning one span named `render` inside the second
- **WHEN** the timeline runs for the run
- **THEN** it prints three rows, `render` starting after the second attempt's start

#### Scenario: no sources {#engine/FR-599/S2}
- **WHEN** no sources are configured
- **THEN** it prints the engine's rows alone
