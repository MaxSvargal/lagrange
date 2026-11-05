## MODIFIED Requirements

### Requirement: `testing/FR-935` — heavy runs on one machine take turns

A full run of the test lanes, a push gate, a hand-back's trial merge, a
Molecule scenario and a test's image build SHALL each hold one of the
machine's heavy-run slots (`gates/FR-001`) while it runs, across every
worktree, repository and session on the machine. A run that finds every
slot held SHALL wait in one machine-wide queue and print its place and
each holder's label, pid and directory. The queue SHALL be first come,
first served within a class; a waiter of class `landing` SHALL take the
next free slot before every waiter of class `run`, whenever it queued, and
no holder SHALL lose its slot to a waiter. A Molecule scenario, an image
build and a container test tier SHALL also hold the machine's one Docker
turn, so the Docker VM's peak is the largest of them and not their sum;
inside a run they take the Docker turn without a second slot, while the
run's lanes still run side by side. A slot and the Docker turn SHALL be
held only by the process doing the work, and the kernel SHALL free them
the moment that process dies. A queue ticket whose process is gone, or
whose pid now belongs to a process with another start time, SHALL be
dropped by the next waiter that reads it, so no crashed holder or waiter
blocks the queue and nobody removes a file by hand. A process listening
on slot 0's port with no ticket SHALL count as a holder of slot 0.

#### Scenario: a second test while one runs {#testing/FR-935/S1}
- **GIVEN** one slot
- **WHEN** a caller holds it and a second caller asks for one
- **THEN** the second waits until the first is out, and a first caller that raises still frees it

#### Scenario: a waiter says who it waits for {#testing/FR-935/S2}
- **GIVEN** one slot held by another process
- **WHEN** a heavy run asks for a slot
- **THEN** it prints its place in the queue and the holder's label, pid and directory before the holder is out

#### Scenario: a killed holder frees the lock {#testing/FR-935/S3}
- **WHEN** a holder running a fake heavy command is killed with `SIGKILL` while that command lives on
- **THEN** a waiter takes the slot at once, and nothing killed the command or removed a file for it

#### Scenario: a run's children do not wait on the run {#testing/FR-935/S4}
- **WHEN** a child of a holder asks for a whole run, and two of its children each ask for the Docker turn
- **THEN** the first runs at once without a second slot, and the two turns run one after the other

#### Scenario: a child that outlived its holder queues {#testing/FR-935/S5}
- **GIVEN** one slot
- **WHEN** a holder is dead and a process it started asks for a run while another run holds the slot
- **THEN** that process waits for the other run

#### Scenario: the heavy commands take it {#testing/FR-935/S6}
- **GIVEN** one slot
- **WHEN** `mix gatehouse.heavy`, `mix test.lanes`, `mix test.lanes --full`, `mix prepush` or `mix gatehouse.handback` runs while another run holds the slot
- **THEN** each waits, a `--dry-run` or a lane set does not, and `mix gatehouse.heavy` exits with its command's status

#### Scenario: a Molecule scenario takes a turn and a stub does not {#testing/FR-935/S7}
- **WHEN** `LagrangeHost.Molecule.run/4` runs while another process holds the Docker turn
- **THEN** with a fake `docker` on the path it calls nothing until the turn frees, and with a stub `:runner` it does not wait

#### Scenario: two slots {#testing/FR-935/S8}
- **GIVEN** two slots, one held
- **WHEN** a second and then a third caller ask for one
- **THEN** the second runs at once and the third waits until one of the two is out

#### Scenario: first come, first served {#testing/FR-935/S9}
- **GIVEN** one slot held, and waiters A then B of class `run` queued in that order
- **WHEN** the holder is out
- **THEN** A takes the slot, and B takes it only after A is out

#### Scenario: a landing goes first {#testing/FR-935/S10}
- **GIVEN** one slot held, a waiter A of class `run` queued, then a waiter L of class `landing`
- **WHEN** the holder is out
- **THEN** L takes the slot before A, and the holder ran to its end without interruption

#### Scenario: a dead waiter does not block the queue {#testing/FR-935/S11}
- **GIVEN** one slot held, a queue whose first ticket names a pid that is not alive, and a live waiter behind it
- **WHEN** the holder is out
- **THEN** the live waiter takes the slot, and the dead ticket's file no longer exists

#### Scenario: a reused pid is not a waiter {#testing/FR-935/S12}
- **GIVEN** a ticket whose pid is alive but whose recorded start time differs from that process's
- **WHEN** a waiter reads the queue
- **THEN** it drops the ticket

#### Scenario: two runs share the Docker turn {#testing/FR-935/S13}
- **GIVEN** two slots and two runs, each running a Molecule scenario through a fake `docker` that records when it starts and ends
- **WHEN** both run at once
- **THEN** both runs hold a slot at the same time, and no two `docker` intervals overlap

#### Scenario: an older gatehouse holds slot 0 {#testing/FR-935/S14}
- **GIVEN** two slots and a process listening on slot 0's port with no ticket
- **WHEN** two callers ask for a slot
- **THEN** the first takes slot 1 at once, and the second waits and names the holder of slot 0 as a process with no record

