## ADDED Requirements

### Requirement: `testing/FR-1317` - a gate run waiting for a gate slot before compiling is served in arrival order

A gate run that finds every gate slot of `testing/FR-1181` held SHALL take a ticket before its first bind, a file named for its arrival time and OS pid in a directory beside the slot records of its pool. It SHALL bind a free port only while no older ticket of a live process could bind that same port. A ticket SHALL be removed when its run holds a slot, runs on the loop host (`testing/FR-1247`) or stops. A ticket whose process is gone SHALL be removed by the next waiter that reads it. When the directory cannot be written, the run SHALL print one line naming the directory and SHALL retry unordered. A run inside a holder or a heavy run SHALL take no ticket, as it takes no slot.

#### Scenario: arrival order {#testing/FR-1317/S1}
- **GIVEN** `GATEHOUSE_GATE_SLOTS=1`, the slot held, and gate runs A, B and C that began to wait in that order, C retrying every 10 ms and A every 500 ms
- **WHEN** the slot frees three times
- **THEN** A, B and C take it in that order

#### Scenario: a dead waiter leaves the line {#testing/FR-1317/S2}
- **GIVEN** the slot of S1 held, waiters A then B, and A killed with SIGKILL while it waits
- **WHEN** the slot frees
- **THEN** B takes it within 2 s and A's ticket is gone

#### Scenario: a heavy waiter does not block a port it cannot use {#testing/FR-1317/S3}
- **GIVEN** `GATEHOUSE_GATE_SLOTS=2`, both ports held, a heavy waiter H (which may use one port), then a gate waiter G
- **WHEN** the port that H may not use frees
- **THEN** G takes it, and H goes on waiting

#### Scenario: the directory cannot be written {#testing/FR-1317/S4}
- **GIVEN** the slot of S1 held, and `XDG_STATE_HOME` pointing at a read-only directory
- **WHEN** a gate run waits and the slot frees
- **THEN** the run prints one line naming the directory, takes the slot, and runs

#### Scenario: offload leaves the line {#testing/FR-1317/S5}
- **GIVEN** the slot of S1 held, a waiter A with a loop host offer that fires after 1 s, and a later waiter B
- **WHEN** A runs on the loop host, and the slot frees
- **THEN** A's ticket is gone and B takes the slot
