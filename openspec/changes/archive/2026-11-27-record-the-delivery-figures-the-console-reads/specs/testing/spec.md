## ADDED Requirements

### Requirement: `testing/FR-1386` - every step of a gate run is one event, with the time it waited

A gate run SHALL append one `gate_step` event for every step of its plan, whether or not the step ran. A step that did not run SHALL write its status (`cached`, `unaffected`, `earlier` or `environment`) and `seconds` 0. A step that ran SHALL also write `queued_ms`, the milliseconds from the moment it could start, when the run began and every step it waits on had ended, to the moment it started.

#### Scenario: a cached step is counted per step {#testing/FR-1386/S1}
- **GIVEN** a gate of three steps where `format` is cached and `credo` and `compile` run
- **WHEN** the gate runs
- **THEN** three `gate_step` events are appended, `format` with status `cached` and seconds 0

#### Scenario: a step that waits for a slot records the wait {#testing/FR-1386/S2}
- **GIVEN** a gate with one slot and two independent steps of 2 s each
- **WHEN** the gate runs
- **THEN** the step that started second holds a `queued_ms` of at least 1900 and the first one under 200

### Requirement: `testing/FR-1387` - a gate run records the environment it ran in

Each `gate_run` event SHALL hold `env`, a hash over the Elixir, Erlang/OTP and Node versions the run used, the dependency lock files of the checkout, and the digest of the container image when the run was in one. Two runs in the same environment SHALL write the same `env`.

#### Scenario: a changed toolchain changes the fingerprint {#testing/FR-1387/S1}
- **GIVEN** two runs of one gate on one tree, the second with a different OTP version
- **WHEN** both runs end
- **THEN** their `gate_run` events hold different `env` values, and a third run like the first holds the first one's value
