## ADDED Requirements

### Requirement: `coding-loop/FR-717` - a same-ask hold lifts when its runs no longer wait

At each tick the watch SHALL re-read every active hold that the same-ask
rule placed, counting the runs of the hold's change and ask shape that
still wait. A run SHALL count as waiting only while its state is
`waiting` and its ask has no decision; a failed, stalled, withdrawn,
converged or answered run SHALL NOT count. When fewer than 3 runs still
wait, the watch SHALL lift the hold with `lifted_by: watch`, close its
`same_ask` item and log the counts it read, with no `resume` command.

#### Scenario: a hold whose runs ended lifts at the next tick {#coding-loop/FR-717/S1}
- **GIVEN** change `151` held by the same-ask rule over three runs, of which one has failed, one has stalled and one is `waiting` with its ask decided
- **WHEN** the watch ticks
- **THEN** the hold is lifted by `watch`, the `same_ask` item is closed, and the log names 0 runs still waiting

#### Scenario: a hold with three waiting runs stays {#coding-loop/FR-717/S2}
- **GIVEN** a same-ask hold whose ask shape has three `waiting` runs with no decision
- **WHEN** the watch ticks
- **THEN** the hold stays

### Requirement: `coding-loop/FR-718` - a loop failed on the host restarts once the steward reads the host healthy

A loop that ended `failed` with a last error of class `env` (the agent
CLI or a declared tool missing, a preflight exit 75), `load` (the load
per core over `load_per_core` at the failure) or `harness` SHALL be
started again from its branch at the first steward pass whose host check
is green: the agent CLI answers its version, the 5-minute load per core
has stayed under `load_per_core` for 10 minutes, and the check host
answers. The restart SHALL count against `failed_retries`; past it the
loop SHALL be parked with one orchestrator item. A restart SHALL NOT
happen while the host check is red, and a loop failed on any other class
SHALL NOT be restarted by this rule.

#### Scenario: a missing agent CLI waits for the CLI {#coding-loop/FR-718/S1}
- **GIVEN** change `208` whose loop failed with "agent CLI not found on PATH"
- **WHEN** the steward passes with the CLI missing, and then with the CLI answering its version and a calm load
- **THEN** the first pass starts nothing and the second starts `208` from its branch, counted as retry 1

#### Scenario: an overload failure waits for a calm host {#coding-loop/FR-718/S2}
- **GIVEN** change `195` whose loop failed while the load per core was 2.4 over a `load_per_core` of 2.0
- **WHEN** the steward passes after 5 calm minutes and again after 10
- **THEN** only the second pass restarts `195`

#### Scenario: a merits failure is not restarted {#coding-loop/FR-718/S3}
- **GIVEN** a loop failed on a crash of class `change` and a green host check
- **WHEN** the steward passes
- **THEN** the loop is not restarted by this rule
