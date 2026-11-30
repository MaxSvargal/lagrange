## ADDED Requirements

### Requirement: `coding-loop/FR-884` - a turn held by the load bound says so

When `LoadAdmission.admit?/3` does not admit a run's turn, the run SHALL
record a `turn_waiting` event with `source` `load`, the load and the bound,
the first time and again each 30 min the turn stays held.

#### Scenario: the first refusal and each half hour are recorded {#coding-loop/FR-884/S1}
- **GIVEN** a scripted load reader over the bound and a scripted clock
- **WHEN** a turn is held for 65 min
- **THEN** the run holds exactly 3 `turn_waiting` events with `source` `load`

### Requirement: `coding-loop/FR-885` - the load wait has an end that needs no answer

A turn held for load longer than `load_wait` seconds (default 7200) SHALL
end its run `waiting` with reason `load`, keeping the task's diff as a
park does, and SHALL open no ask. The watch SHALL start that run again,
from its kept diff, once no `load:` hold stands.

#### Scenario: a long load wait ends the run without an ask {#coding-loop/FR-885/S1}
- **GIVEN** `load_wait` 60 and a load reader over the bound
- **WHEN** a turn waits 61 s
- **THEN** the run ends `waiting` with reason `load` and no ask item is open for it

#### Scenario: the watch restarts it when the hold lifts {#coding-loop/FR-885/S2}
- **GIVEN** the run of S1 and the load hold lifted
- **WHEN** the watch ticks
- **THEN** the run is started again from its kept diff and no person or orchestrator act is recorded

### Requirement: `coding-loop/FR-886` - a live run with no event for an hour is flagged

The watch SHALL open one `silent` notice for the orchestrator for each live
loop whose last event is older than `silent_after` seconds (default 3600),
naming the last event's kind, its age and every active hold whose target
the run's turns or slot wait on. The notice SHALL close when the run
records its next event.

#### Scenario: a silent run is flagged once {#coding-loop/FR-886/S1}
- **GIVEN** a live loop whose last event is 61 min old and an active `load:` hold
- **WHEN** the watch ticks twice
- **THEN** one open `silent` notice names the event kind, `61 min` and the `load:` hold

#### Scenario: the notice closes on the next event {#coding-loop/FR-886/S2}
- **GIVEN** the notice of S1
- **WHEN** the run records an event and the watch ticks
- **THEN** the notice is closed
