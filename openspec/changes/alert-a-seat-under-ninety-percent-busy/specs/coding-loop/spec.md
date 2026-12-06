## ADDED Requirements

### Requirement: `coding-loop/FR-2067` - a seat under 90% busy while work waits raises one item

When a seat's coding share (`coding-loop/FR-562`) over the last 60 minutes is under 90% and no idle minute of that
window counts under `no_work`, the loop SHALL open one inbox item keyed `seat-busy:SEAT` naming the share, the idle
slot-minutes by cause and the cause with the most. It SHALL not open a second item for the seat while one is open, and
SHALL close it at the first tick whose 60-minute share is at least 90%.

#### Scenario: gate waits under a busy target open one item {#coding-loop/FR-2067/S1}
- **GIVEN** a seat of target 4 at target for 60 minutes, with 30 idle slot-minutes under `gate_wait` and none under `no_work`
- **WHEN** the watch ticks twice
- **THEN** one item `seat-busy:SEAT` names a share of 87%, 30 minutes under `gate_wait` and `gate_wait` as the top cause

#### Scenario: no work holds the item back {#coding-loop/FR-2067/S2}
- **GIVEN** the seat of S1 with one of its idle minutes under `no_work`
- **WHEN** the watch ticks
- **THEN** no `seat-busy` item is opened

#### Scenario: the item closes at 90% {#coding-loop/FR-2067/S3}
- **GIVEN** the item of S1 and a following 60 minutes with 20 idle slot-minutes of 240
- **WHEN** the watch ticks
- **THEN** the item is closed
