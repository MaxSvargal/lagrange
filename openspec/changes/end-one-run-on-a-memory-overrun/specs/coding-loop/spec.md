## ADDED Requirements

### Requirement: `coding-loop/FR-12291` - a run ended by memory pressure is the machine's fault

The watch SHALL class a loop unit whose journal tail holds "Failed with result 'oom-kill'" as a platform end, also when
systemd has collected the unit and answers `Result=success`, so its restart waits the backoff and counts nothing
against the change.

#### Scenario: a collected unit {#coding-loop/FR-12291/S1}
- **GIVEN** a run unit that systemd-oomd ended and systemd collected
- **WHEN** the watch reads `Result=success` and the journal tail
- **THEN** the unit's class is `platform`

### Requirement: `coding-loop/FR-12466` - one reading of the host's memory pays for answers, then for loops

Where the watch starts units, it SHALL read once in each tick how many starts the host's memory pays for: none while
the hold of `coding-loop/FR-10147` stands, else as many as the room of the run slice fits (`testing/FR-9330`). It
SHALL start no more answers than that, and no more loops than the answers it started leave. The bounds of
`coding-loop/FR-733` and `coding-loop/FR-10184` stand beside it. A reading that is missing SHALL bound nothing.

#### Scenario: the answers come first {#coding-loop/FR-12466/S1}
- **GIVEN** two due answers, a ready change and free turns
- **WHEN** the watch ticks at 8191 MB of `MemAvailable`, or at 30000 MB with room in the slice for 0, 1, 2 or 3 starts
- **THEN** it starts no answer and no loop, or 0, 1, 2 and 2 answers, with one loop only at 3

### Requirement: `coding-loop/FR-12465` - a unit that outgrew the host's reserve is an inbox item

In each tick the watch SHALL open one inbox item for the orchestrator per live loop or answer unit of its repository
that holds more anonymous memory than the 8192 MB floor of `coding-loop/FR-10147`. The item SHALL name the unit and its MB. The
watch SHALL close it once the unit holds less or has ended. It SHALL stop no unit.

#### Scenario: a unit that outgrew the floor is one item until it shrinks {#coding-loop/FR-12465/S1}
- **GIVEN** a live answer unit of the repository, a lane and an answer unit of another repository
- **WHEN** the watch ticks while the answer holds 8192 MB and the other two 9000 MB, then 8193, 28545 and 100 MB
- **THEN** no item is open at first, one item names the unit at 8193 and at 28545 MB, and none is open at 100 MB
