## ADDED Requirements

### Requirement: `deployment/FR-541` - cancel ends a run, its heavy run and its seat unit

`lagrange-lane-gate REPO cancel seat N` SHALL end the run that holds seat N of
REPO, and `lagrange-lane-gate REPO cancel ID` SHALL end the running detached
run ID the same way (a queued ID stays with `deployment/FR-534`). It SHALL
append `lane-gate: seat N of REPO cancelled` to the run log, then end the
seat's holder with SIGTERM so the holder's own end stops the seat's unit,
restores the clone and removes the lock (`deployment/FR-446`), and after
`LANE_GATE_GRACE_S` stop the unit and remove the lock itself. It SHALL then
cancel, with `mix gatehouse.heavy cancel`, each unfinished heavy run whose
directory is the seat's clone, and print `lane-gate: seat N of REPO cancelled,
free`. The run's exit file SHALL read 130 and the seat SHALL take the next
claim. A seat with no holder, an unknown id or an ended run SHALL print
`lane-gate: nothing to cancel on seat N of REPO` and exit 0. A cancel SHALL
touch no other seat, no heavy run of another directory and no other repository.

#### Scenario: a cancel frees the seat, its unit and its heavy run {#deployment/FR-541/S1}
- **GIVEN** seat 1 running a precommit on a live unit, a heavy run whose directory is seat 1's clone, and seat 2 running another tree with its own heavy run
- **WHEN** `cancel seat 1` is run
- **THEN** it exits 0 printing the cancelled line, seat 1's unit is stopped, its lock is gone, its clone is at the bundle's base, its exit file reads 130, its heavy run is cancelled, seat 2's unit, lock and heavy run are untouched, and the next bundle takes seat 1

#### Scenario: a cancel by the id of a running detached run {#deployment/FR-541/S2}
- **GIVEN** a detached run R1 running on seat 2
- **WHEN** `cancel R1` is run
- **THEN** it ends as in S1 for seat 2 and `status R1` prints `cancelled`

#### Scenario: nothing to cancel exits 0 {#deployment/FR-541/S3}
- **GIVEN** seat 1 with no lock and an id that names no run
- **WHEN** `cancel seat 1` and `cancel nosuchid` are run
- **THEN** each prints the nothing line and exits 0, and no unit is stopped

#### Scenario: a holder that ignores SIGTERM is ended after the grace {#deployment/FR-541/S4}
- **GIVEN** `LANE_GATE_GRACE_S=2` and seat 1's holder trapping SIGTERM
- **WHEN** `cancel seat 1` is run
- **THEN** within 4 s the unit is stopped and the lock is removed by the cancel, and it exits 0

### Requirement: `deployment/FR-542` - a unit left loaded with no holder is cleared before a start

Before a claim starts a seat's unit, the entry SHALL read the unit's load state.
When the unit is loaded in any state (active, failed or stopping) and the seat's
lock names no live holder, it SHALL stop the unit, reset its failed state and
wait up to 10 s for it to unload. A claim SHALL NOT reach `systemd-run` with a
loaded unit of that name and no holder. A unit still loaded after the wait
SHALL refuse the claim with `lane-gate: unit UNIT of seat N is still loaded`
and exit 75, and the output SHALL never contain `Unit already loaded`.

#### Scenario: an orphaned unit does not turn the next run red {#deployment/FR-542/S1}
- **GIVEN** seat 1 with no lock and its unit still active, as after a hand stop of the holder
- **WHEN** a bundle arrives
- **THEN** the unit is stopped and reset first, the run takes seat 1 and passes, and the output has no `Unit already loaded`

#### Scenario: a failed unit is cleared too {#deployment/FR-542/S2}
- **GIVEN** seat 1 with no lock and its unit in the failed state
- **WHEN** a bundle arrives
- **THEN** the unit is reset and the run takes seat 1

#### Scenario: a live holder's unit is never cleared {#deployment/FR-542/S3}
- **GIVEN** seat 1 held by a live holder with its unit active and seat 2 free
- **WHEN** a bundle of another tree arrives
- **THEN** it takes seat 2 and seat 1's unit receives no stop

#### Scenario: a unit that will not unload refuses {#deployment/FR-542/S4}
- **GIVEN** seat 1 with no lock and a unit that stays loaded after a stop, and seat 2 held
- **WHEN** a bundle arrives
- **THEN** it exits 75 with the still-loaded line naming the unit

### Requirement: `deployment/FR-543` - a claim that frees a seat cancels its heavy run

A claim that frees a seat whose holder is gone or stale (`reclaim`,
`free_holder`, `deployment/FR-446`) SHALL cancel each unfinished heavy run of
the repository whose directory is that seat's clone and whose process is not
alive, with the note `lane-gate seat N freed`, before it starts the next run on
the seat. A heavy run of another directory, or one whose process is alive, SHALL
not be cancelled.

#### Scenario: a seat freed after a hand stop leaves no heavy run {#deployment/FR-543/S1}
- **GIVEN** seat 1's holder killed, its lock still there, and a heavy ticket for seat 1's clone with a dead process
- **WHEN** a bundle arrives and the claim frees seat 1
- **THEN** the ticket is cancelled with the note before the new run starts, and a ticket of seat 2's clone is not

#### Scenario: a live heavy run of the seat is kept {#deployment/FR-543/S2}
- **GIVEN** seat 1 freed as stale while a heavy ticket of its clone has a live process
- **WHEN** a bundle arrives
- **THEN** that ticket is not cancelled by the claim
