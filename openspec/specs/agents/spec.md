# agents Specification

## Purpose
What a product declares about its agents' work that the engine reads: today,
which of a flow's artifacts are handed to a person and how each file is
named (`Lagrange.Deliverables`).

## Requirements

### Requirement: `agents/FR-489` — a product declares which of a flow's artifacts are deliverables, and how each is named

A product SHALL be able to declare, for each of its flows, deliverables:
produced artifact types, each with a file name pattern over the run's
inputs, the map item's index and key, the variant, and the type's
extension. When a run produces an artifact of a deliverable type, its
file name SHALL be recorded, made unique within the run by a numeric
suffix. A deliverable type the flow never produces SHALL fail compilation
of the product's declaration. A name SHALL contain no path separator and no control character,
and is cut to 120 bytes before its extension.

#### Scenario: names come from the inputs {#agents/FR-489/S1}
- **WHEN** a flow declares `video` with the pattern `{product}-{format}` and a run with product "Чайник" produces videos for formats `wb` and `ozon`
- **THEN** the deliverables are named `Чайник-wb.mp4` and `Чайник-ozon.mp4`

#### Scenario: a clash gets a suffix {#agents/FR-489/S2}
- **WHEN** two map items produce the same file name
- **THEN** the second is named with `-2` before its extension

### Requirement: `agents/FR-547` — a fork the product cannot link is a history fork, and says why

When a fork carries a run's open question and the product's `on_fork/3` refuses to link its rows, the fork SHALL still be made as a history fork with no run, and the refusal's reason SHALL be logged.

#### Scenario: the product refuses to link a fork {#agents/FR-547/S1}

- **GIVEN** a run parked at a gate, whose lifecycle's `on_fork/3` returns an error
- **WHEN** the thread is forked at that run
- **THEN** the fork returns `{:ok, %{thread: thread, run: nil}}`, the new thread holds no run, and the log names the run and the reason

### Requirement: `agents/FR-1951` - workspace changes only justify continuation for a writing role

The engine SHALL infer that a successful harness invocation ran out of room from workspace status only when the stage role may write that workspace. The engine SHALL continue to interpret explicit harness turn limits under the current continuation rules.

#### Scenario: a read-only role sees pre-existing changes {#agents/FR-1951/S1}

- **WHEN** a non-writing role returns a failed result with a successful harness status and the workspace is already dirty
- **THEN** the engine settles the stage on that actual result without spending a continuation or modifying the existing files

#### Scenario: a writer may continue its work {#agents/FR-1951/S2}

- **WHEN** a writing role finishes with a successful harness status and workspace changes under the existing out-of-room contract
- **THEN** the engine can continue according to the configured budget and probes

#### Scenario: the harness explicitly reports a turn limit {#agents/FR-1951/S3}

- **WHEN** a stage harness explicitly reports that it reached the maximum turns
- **THEN** the current continuation semantics remain available for that role

### Requirement: `agents/FR-1950` - a stage is not continued while its app is down

The engine SHALL NOT continue a stage while the configured continuation
probe reports the run's application down, and SHALL space continuations
by a delay that doubles from the configured first delay up to the
configured cap.

#### Scenario: the probe reports the app down {#agents/FR-1950/S1}
- **WHEN** a stage ends out of room with continuations left and the configured probe returns true for its run
- **THEN** the stage settles on its result and its continuation count does not grow

#### Scenario: continuations back off {#agents/FR-1950/S2}
- **WHEN** a stage is continued three times with a first delay of 10 ms and a cap of 25 ms
- **THEN** the delays before the continuations are 10, 20 and 25 ms

#### Scenario: no probe configured {#agents/FR-1950/S3}
- **WHEN** no probe is configured and a stage ends out of room with continuations left
- **THEN** it is continued at once, as before
