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
