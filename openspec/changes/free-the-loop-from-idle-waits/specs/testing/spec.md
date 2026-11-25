## ADDED Requirements

### Requirement: `testing/FR-1448` - a run gives up its seat while a step of it runs on another seat

While a part of a gate run runs on another seat (an overload rerun on a check host), the run SHALL hold none of this machine's heavy seats. After that part the run SHALL take its seats again in arrival order, so a run admitted meanwhile keeps its seat and goes first. Outside a seat the run holds, the part SHALL run unchanged.

#### Scenario: the seat is free during the remote part {#testing/FR-1448/S1}
- **GIVEN** a gate run holding this machine's heavy seat
- **WHEN** one of its steps runs on another seat
- **THEN** the seat is free while the step runs, and the run holds it again after

#### Scenario: a run admitted meanwhile goes first {#testing/FR-1448/S2}
- **GIVEN** the run of S1 away on another seat
- **WHEN** another run takes the free seat and the step ends
- **THEN** the other run keeps the seat, and the first run takes it back once it is freed

### Requirement: `testing/FR-1449` - gate runs and queued runs take a freed seat in the order they began to wait

A gate run waiting for its heavy seat and a run of the heavy-run queue SHALL take a freed seat in the order they began to wait, whichever retries first. A run kept back by that order SHALL name, in its waiting line, the run that began to wait before it.

#### Scenario: the queue head that waited first goes first {#testing/FR-1449/S1}
- **GIVEN** a queued run A waiting for a busy seat, then a gate run P waiting for it
- **WHEN** the seat is freed
- **THEN** A takes it before P

#### Scenario: a gate run that waited first goes first {#testing/FR-1449/S2}
- **GIVEN** a gate run P waiting for a busy seat, then a queued run A, the queue retrying more often than P
- **WHEN** the seat is freed
- **THEN** P takes it before A

### Requirement: `testing/FR-1450` - a check host always gets the commit, and its refusal is no failed rerun

The bundle a gate sends to a check host SHALL carry the commit whether or not the host's mirror already holds it: when the commit is an ancestor of the mirror's base, the bundle SHALL hold the commit's ref over its parents. A seat that refuses an overload rerun before running the step SHALL NOT count as the rerun: the gate SHALL print the refusal and rerun the step on another seat under its ceiling, this machine included, and with none left the first red SHALL stand with each refusal named.

#### Scenario: a commit the mirror holds is sent {#testing/FR-1450/S1}
- **GIVEN** a lane whose `HEAD` the check host's mirror already holds, and one a commit ahead of it
- **WHEN** the gate makes the bundle for `HEAD`
- **THEN** in both cases a clone of the mirror fetches `HEAD` from the bundle

#### Scenario: a refused rerun runs on another seat {#testing/FR-1450/S2}
- **GIVEN** a step that failed over its ceiling, and a check host that refuses the rerun with "all seats are busy"
- **WHEN** this machine's load falls under its ceiling
- **THEN** the gate prints the refusal and reruns the step on this machine; with no seat under its ceiling the first red stands and the refusal is named
