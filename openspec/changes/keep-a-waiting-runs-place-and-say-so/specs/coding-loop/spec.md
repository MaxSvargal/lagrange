## ADDED Requirements

### Requirement: `coding-loop/FR-12302` - a gate's wait for a check seat is recorded

When a gate of a loop finds no free check seat and waits, the runner SHALL record one `seat_wait` event of the loop with the reason of the refusal, the place in the queue where the lane gate gave one, and the task. When a seat takes the gate, when it runs on its own host or when it ends without one, the runner SHALL record one `seat_taken` event with the seconds waited, the last reason, and the seat, `local` or none. A gate that did not wait SHALL record neither.

#### Scenario: a wait has its two events {#coding-loop/FR-12302/S1}
- **GIVEN** a loop whose gate is refused at place 3 and later takes seat 4
- **WHEN** the gate ends
- **THEN** the loop holds one `seat_wait` event with place 3 and the refusal, then one `seat_taken` event with the seconds, that reason and seat 4

#### Scenario: a wait without a seat is closed {#coding-loop/FR-12302/S2}
- **GIVEN** three gates: one waits until its command gives up, one waits and then runs on its own host, one takes a seat at once
- **WHEN** they end
- **THEN** the first wait ends with no seat, the second with `local`, and the third gate recorded no wait

### Requirement: `coding-loop/FR-12303` - a loop that waits for a check seat is named as waiting

While the newest of a live loop's `seat_wait`, `seat_taken` and `gate_run` events is a `seat_wait` of the last two hours, the loop SHALL be named as waiting for a check seat, with the minutes, its place when the wait began and the reason, wherever the loop would otherwise be named as silent, without output or as a cause of an idle host. It SHALL open no `silent` and no `no_output` item, and one `seat_wait` item for the orchestrator SHALL stand in place of the `silent` one until the wait ends. A run that waits for the host's load, for a turn or for the second run of a load-red gate, SHALL record a `turn_waiting` event of source `load`. The loops whose last event is such a wait, older than the silence bound, while a `load:` hold stands SHALL share one `load_wait` item for the orchestrator that names the runs and the host's figures, revised as they change, and SHALL open no `silent` item.

#### Scenario: the inbox names the wait {#coding-loop/FR-12303/S1}
- **GIVEN** a live loop whose last event is a `seat_wait` at place 3
- **WHEN** the watch ticks 61 minutes later, and again after a `seat_taken`
- **THEN** the first tick opens one `seat_wait` item that names 61 minutes, place 3 and the reason, and no `silent` item; the second leaves neither

#### Scenario: a waiting loop is no loop without output {#coding-loop/FR-12303/S2}
- **GIVEN** a window without a task commit in which one loop waited for a seat
- **WHEN** the watch looks for output, with that loop alone and then beside a loop that does not wait
- **THEN** the first look opens no `no_output` item, and the item of the second counts the other loop and names the wait

#### Scenario: an idle host names the wait {#coding-loop/FR-12303/S3}
- **GIVEN** an idle host with a live loop that waits for a check seat
- **WHEN** the health pass reads the waiting work
- **THEN** its finding names the loop's wait and the reason

#### Scenario: the vitals name the wait {#coding-loop/FR-12303/S4}
- **GIVEN** a loop past its median that waits for a check seat
- **WHEN** the vitals record it
- **THEN** its entry says that it waits for a check seat

#### Scenario: the runs that wait for the host's room share one item {#coding-loop/FR-12303/S5}
- **GIVEN** two live loops whose last event is a wait for the host's load, 62 minutes old, and a `load:` hold that reads `load 44 over 32 cores`
- **WHEN** the watch ticks, ticks again after one of them recorded a turn, and again once the hold is lifted
- **THEN** the first tick opens one `load_wait` item that names both runs and the figures, the second leaves it naming the other run alone, and the third closes it and names that run as silent

### Requirement: `coding-loop/FR-12304` - a bound counts work, not the wait for a seat

The time a loop's gates waited for a check seat SHALL not count to the wall bound of a delivery, and SHALL not end a run as one without a record. One wait SHALL count for at most two hours. A delivery SHALL end at twice its wall bound whatever it waited for.

#### Scenario: the seconds of the waits {#coding-loop/FR-12304/S1}
- **GIVEN** a loop with a closed wait, an open wait and a wait that began before the span
- **WHEN** the seconds waited in a span are read
- **THEN** each wait counts from its `seat_wait` to its `seat_taken` or to the end of the span, inside the span only

#### Scenario: a waiting run is not ended {#coding-loop/FR-12304/S2}
- **GIVEN** a live run past its turn bound without a record or an agent process, whose gate waits for a check seat
- **WHEN** the watch ticks
- **THEN** the run is left alone

#### Scenario: a delivery's waits are not its work {#coding-loop/FR-12304/S3}
- **GIVEN** a delivery whose gate waited 90 minutes for a seat
- **WHEN** the watch ticks past 180 minutes, and past 180 minutes of work
- **THEN** the first tick ends nothing and the second ends the delivery, naming the wall bound

### Requirement: `coding-loop/FR-12305` - a live fix run ends once main lost what it repairs

Before each coder turn of a fix run of a train review (`coding-loop/FR-12247`), the runner SHALL look for the line each of its findings names, as the reviewed commit holds it, in the base. When none of these lines stands in any file of the base, the runner SHALL keep the run's tree, close the run with one `settled` event of class `stale` and action `close` that names the places, and end the loop as stopped by the runner. A fix run that landed a task, or that has a finding without a line, SHALL go on.

#### Scenario: main lost what a live fix run repairs {#coding-loop/FR-12305/S1}
- **GIVEN** a fix run of two findings, and a landing on main that replaces both lines during its first turn
- **WHEN** its next task begins
- **THEN** no further turn starts, the run has one `settled` event of class `stale`, and the loop ended as stopped by the runner for that reason

#### Scenario: a fix run with something left goes on {#coding-loop/FR-12305/S2}
- **GIVEN** fix runs whose main still holds one of the lines, holds it in another file, never had a line named, or took a task of the run itself
- **WHEN** the runner asks whether they are stale
- **THEN** none is
