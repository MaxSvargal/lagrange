## ADDED Requirements

### Requirement: `observability/FR-039` - the gate runner reports each run while it runs

A gate run SHALL keep one record of itself under the checkout's `gatehouse/gate-runs/` from its start to its end, with its gate, repository, change or lane and start, and SHALL remove it when it ends, whatever its outcome. A loop host's state reporter SHALL send each record younger than a day as `gate.run/<id>` with status `running`, and SHALL close the subject once the record is gone.

#### Scenario: a running gate is a running subject {#observability/FR-039/S1}
- **GIVEN** a loop checkout where a precommit run started 2 minutes ago and still runs
- **WHEN** the state reporter reports
- **THEN** a `gate.run` subject reads `running` with gate `precommit` and its start, and after the run ends the next report closes it

#### Scenario: a failed run removes its record {#observability/FR-039/S2}
- **GIVEN** a gate run whose compile step fails
- **WHEN** the run ends
- **THEN** no record of it is left under `gatehouse/gate-runs/`

### Requirement: `observability/FR-040` - every subagent is reported as a run, with or without a loop

The loop runner SHALL keep one subagent record per subagent its session starts, from the `tool_use` that starts it to its `tool_result`, so the loop's state reporter sends it as `agent.run`. The subagent hook SHALL also append an `agent_run` event at a subagent's start and stop, and the ingest SHALL derive from a source's forwarded `agent_run` events one `agent.run/<source>/<id>` state per subagent, `running` from its start and closed at its stop or a day after its start.

#### Scenario: two subagents of one loop turn are two runs {#observability/FR-040/S1}
- **GIVEN** a recorded loop turn stream that starts two subagents and ends one
- **WHEN** the runner reads it
- **THEN** one subagent record is left, for the subagent that has not ended

#### Scenario: an orchestrator's subagent is derived from its events {#observability/FR-040/S2}
- **GIVEN** a batch from a source with no loop holding an `agent_run` start for `a1` and, a minute later, its stop
- **WHEN** the ingest keeps the batch
- **THEN** `agent.run/<source>/a1` was `running` and is now closed

### Requirement: `observability/FR-041` - every deploy is reported as a run with its outcome

`mix host.deploy` SHALL append a `deploy_run` event at its start and one at its end, with the target, the release sha and, at the end, the outcome `ok` or `failed`, whether the deploy succeeded or not. The ingest SHALL derive from them one `deploy.run/<source>/<target>` state: `running` from the start, then the outcome with its end time.

#### Scenario: a deploy is running, then done {#observability/FR-041/S1}
- **GIVEN** a batch with a `deploy_run` start for target `staging`
- **WHEN** a later batch holds its end with outcome `ok`
- **THEN** `deploy.run/<source>/staging` read `running` and now reads `ok` with its end time

#### Scenario: a failed deploy records its end {#observability/FR-041/S2}
- **GIVEN** `mix host.deploy` whose converge fails
- **WHEN** the task exits
- **THEN** the checkout's events hold a `deploy_run` end with outcome `failed`

### Requirement: `observability/FR-042` - a land entry closes with its outcome

When a land queue entry leaves the queue, the loop's state reporter SHALL close its `land.entry` subject with the outcome the land queue recorded for it: `landed`, `failed` or `waiting`, the step and the finding. An entry gone with no recorded outcome SHALL close as `closed`.

#### Scenario: a failed landing keeps its step {#observability/FR-042/S1}
- **GIVEN** a land entry that failed at step `proof` with a finding
- **WHEN** the state reporter reports after it left the queue
- **THEN** its subject closes with status `failed`, step `proof` and the finding
