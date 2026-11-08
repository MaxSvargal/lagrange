## MODIFIED Requirements

### Requirement: `testing/FR-935` — heavy runs on one machine take turns

A full run of the test lanes, a push gate, the canary run after a push, a Molecule scenario and a
test's image build SHALL run
one at a time across every worktree on the machine, the second waiting and printing who holds the
lock. Inside a run, its container scenarios and image builds SHALL take turns with each other, so
the Docker VM's peak is the largest of them and not their sum, while its lanes still run side by
side. The lock SHALL be held only by the process doing the work, and the kernel SHALL free it the
moment that process dies, with nothing left for anyone to kill or clean up.
While a heavy run holds the lock, a light run (`mix test`, `mix test.affected` without `--gate`,
a `mix test.lanes` lane set or `mix precommit`) SHALL wait before it starts and a
`mix precommit` SHALL wait before each step, printing who holds the lock, and SHALL take
nothing. A heavy run's own children SHALL NOT wait. `GATEHOUSE_HEAVY_YIELD=0` SHALL skip the wait.
A light run's wait SHALL end after `GATEHOUSE_LIGHT_WAIT` (default 10 minutes); it SHALL then
print that it waited its bound and start beside the heavy run holding the light slot of
`testing/FR-901`, and a second light run that reaches its bound while the light slot is held
SHALL wait for that slot. When the machine cap is 1 there is no light slot and the wait has no
bound. When the lock's port cannot be bound for any reason but a live holder, the bind refused
(`eacces` or `eperm` in a sandbox) or a listener on the port that writes no holder record within
5 seconds, a heavy run and a light run's wait SHALL exit 1 at once, printing the port, the reason
and `GATEHOUSE_HEAVY_PORT`, and SHALL neither run unguarded nor wait.
Heavy runs waiting for the lock SHALL be served from one machine-wide queue: every waiter of
class `landing` (`mix gatehouse.heavy --class landing`, and the lander's finish gate) before
every waiter of class `run`, and within a class in the order they queued. A waiter that leaves
the queue SHALL take its place with it. A queued waiter whose process is gone, or whose pid now
names a process with another start time, SHALL be dropped by the next reader, so no crashed
waiter blocks the queue and nobody removes a file by hand. `mix gatehouse.heavy --status
[--json]` SHALL print the holder and the waiters in service order with their class, label, pid
and directory, take nothing, and exit 0 at once.

#### Scenario: a second test while one runs {#testing/FR-935/S1}
- **WHEN** a caller holds the lock and a second caller asks for it
- **THEN** the second waits until the first is out, and a first caller that raises still frees it

#### Scenario: a waiter says who it waits for {#testing/FR-935/S2}
- **WHEN** a heavy run asks for the lock another process holds
- **THEN** it prints the holder's label, pid and directory before the holder is out

#### Scenario: a killed holder frees the lock {#testing/FR-935/S3}
- **WHEN** a holder running a fake heavy command is killed with `SIGKILL` while that command lives on
- **THEN** a waiter takes the lock at once, and nothing killed the command or removed a file for it

#### Scenario: a run's children do not wait on the run {#testing/FR-935/S4}
- **WHEN** a child of a holder asks for a whole run, and two of its children each ask for a turn
- **THEN** the first runs at once, and the two turns run one after the other

#### Scenario: a child that outlived its holder queues {#testing/FR-935/S5}
- **WHEN** a holder is dead and a process it started asks for a turn while another run holds the lock
- **THEN** that process waits for the other run

#### Scenario: the heavy commands take it {#testing/FR-935/S6}
- **WHEN** `mix gatehouse.heavy`, `mix test.lanes`, `mix test.lanes --full` or `mix prepush` runs while another run holds the lock
- **THEN** each waits, a `--dry-run` or a lane set does not, and `mix gatehouse.heavy` exits with its command's status

#### Scenario: a Molecule scenario takes a turn and a stub does not {#testing/FR-935/S7}
- **WHEN** `LagrangeHost.Molecule.run/4` runs while another run holds the lock
- **THEN** with a fake `docker` on the path it calls nothing until the lock frees, and with a stub `:runner` it does not wait

#### Scenario: a light run waits for a heavy run {#testing/FR-935/S8}
- **WHEN** a `mix test` starts while another process holds the lock
- **THEN** it runs no test until the lock frees, prints the holder's label, pid and directory, and a second light run waiting beside it does not wait on it

#### Scenario: a precommit stops between steps {#testing/FR-935/S9}
- **WHEN** a heavy run takes the lock while a `mix precommit` is inside a step
- **THEN** that step finishes, the next waits until the lock frees, and with `GATEHOUSE_HEAVY_YIELD=0` it does not wait

#### Scenario: first come, first served {#testing/FR-935/S10}
- **GIVEN** the lock held, and heavy waiters A then B of class `run` queued in that order
- **WHEN** the holder is out
- **THEN** A takes the lock, and B takes it only after A is out

#### Scenario: a landing goes first {#testing/FR-935/S11}
- **GIVEN** the lock held, a waiter A of class `run` queued, then a waiter L of class `landing`
- **WHEN** the holder is out
- **THEN** L takes the lock before A, and the holder ran to its end without interruption

#### Scenario: a dead waiter does not block the queue {#testing/FR-935/S12}
- **GIVEN** the lock held, a queue whose first entry names a pid that is not alive, and a live waiter behind it
- **WHEN** the holder is out
- **THEN** the live waiter takes the lock, and the dead entry's file no longer exists

#### Scenario: a reused pid is not a waiter {#testing/FR-935/S13}
- **GIVEN** a queue entry whose pid is alive but whose recorded start time differs from that process's
- **WHEN** a waiter reads the queue
- **THEN** it drops the entry

#### Scenario: the status takes nothing {#testing/FR-935/S14}
- **GIVEN** the lock held and two waiters queued, one `landing` and one `run`
- **WHEN** `mix gatehouse.heavy --status --json` runs
- **THEN** it exits 0 at once, lists the holder and then the `landing` waiter before the `run` waiter, and the queue is unchanged

#### Scenario: a light run waits at most its bound {#testing/FR-935/S15}
- **GIVEN** a machine cap of 4, a heavy run holding the lock and 3 slots, and `GATEHOUSE_LIGHT_WAIT` of 2 seconds
- **WHEN** a `mix test` starts
- **THEN** it runs no test for 2 seconds, then prints that it waited its bound and runs holding the fourth slot while the heavy run still holds the lock

#### Scenario: one light run at a time past its bound {#testing/FR-935/S16}
- **GIVEN** the state of S15 with the light slot held by the first light run
- **WHEN** a second `mix test` reaches its bound
- **THEN** it waits until the first light run ends or the heavy run frees the lock

#### Scenario: a refused bind fails visibly {#testing/FR-935/S17}
- **GIVEN** a seam that refuses the bind of the lock's port with `eperm`
- **WHEN** `mix gatehouse.heavy -- true` and then a `mix test` start
- **THEN** each exits 1 at once, printing the port, `eperm` and `GATEHOUSE_HEAVY_PORT`, and the command and the tests do not run

#### Scenario: a foreign listener fails visibly {#testing/FR-935/S18}
- **GIVEN** a process that is not a heavy run listening on the lock's port and writing no holder record
- **WHEN** `mix gatehouse.heavy -- true` starts
- **THEN** it exits 1 within 10 seconds, naming the port and that its listener wrote no holder record, and the command does not run

#### Scenario: a light run waits on no heavy run {#testing/FR-935/S19}
- **WHEN** a heavy run holds the machine and a test suite starts, and a `mix precommit` runs
- **THEN** the suite starts at once and every step of the precommit runs, each without waiting

#### Scenario: the count of heavy runs is configurable {#testing/FR-935/S20}
- **WHEN** `GATEHOUSE_HEAVY_RUNS` is 2 and three heavy runs ask for the lock, and again with the variable unset, 0 or not an integer and two ask
- **THEN** the first two of the three run side by side, the third waits until one is out, a child of the second holder is inside its run, and with the variable unset, 0 or not an integer the second waits for the first


### Requirement: `testing/FR-901` — the test and gate load is sized from the machine it runs on

The lane runner SHALL size its load at run time from one budget: the CPU
count scaled by its idle share (never the load average, which disk indexing
inflates), the available memory (macOS `vm_stat` free, inactive and speculative
pages; Linux `MemAvailable`, or a lower cgroup limit), the Docker VM's memory
and CPUs, and the test database's connections. Units SHALL be the smallest of
the CPU bound, the available memory less a reserve divided by the unit's
cost, and the database bound. A unit's cost SHALL be its kind's peak in the
memory baseline, or a conservative estimate when the baseline has none. The
cases SHALL be spread over the units so their total matches the CPU budget,
fewer units with more cases preferred. A unit SHALL start only while live
free memory less the reserve and the costs of units still starting covers its
cost, and always when none runs. An env var SHALL pin each input it names.
The run SHALL print the budget and its binding bound in one line.
`package_repeat`, `product_repeat`, `boundary.packages` and sobelow SHALL take
their units from the same pool.
Across every lane runner on the machine, the running test lanes SHALL NOT
outnumber the CPUs, unless `GATEHOUSE_MACHINE_SLOTS` pins another count. A
lane SHALL wait for a free machine slot before it starts, and a lane that dies
SHALL free its slot.
The machine cap SHALL be the smallest of the CPUs and the machine's total
memory less the reserve over one lane's cost, and at least 1; a lane's cost
SHALL be the largest test-lane peak in the memory baseline, or 2 GiB when it
has none. Total memory, not free memory, so every runner computes the same cap.
A lane of a tier that runs containers SHALL also hold one of the machine's
Docker slots before it starts, numbering the Docker VM's memory over one
container lane's cost (the largest container-tier peak in the baseline, or
4 GiB when it has none), at least 1; `GATEHOUSE_DOCKER_SLOTS` SHALL pin that
count. When the cap is 2 or more, the lanes of a heavy run SHALL hold at most
the cap less one, so one slot, the light slot, stays for a light run
(`testing/FR-935`). A slot whose port cannot be bound for any reason but a
live holder SHALL fail the lane at once, printing the port and the reason.

#### Scenario: memory binds before the CPU {#testing/FR-901/S1}
- **WHEN** the budget is computed for 14 CPUs, 9 GB available, a 2 GB reserve and lanes that peak at 1.5 GB
- **THEN** it gives 4 lanes, says they are memory-bound, and gives each 5 of the 21 cases

#### Scenario: an env var pins the budget {#testing/FR-901/S2}
- **WHEN** the lane count is pinned to 2
- **THEN** the budget gives 2 lanes whatever the machine reports, and says they are pinned

#### Scenario: a unit waits for free memory {#testing/FR-901/S3}
- **WHEN** one unit runs and live free memory is below the reserve plus the next unit's cost
- **THEN** the next unit waits until memory frees or the running unit ends

#### Scenario: a busy CPU bounds by its idle share {#testing/FR-901/S4}
- **WHEN** the budget is computed for 14 CPUs half idle and memory to spare
- **THEN** it counts 7 idle schedulers, 10 cases, and 2 lanes

#### Scenario: two runners share one cap {#testing/FR-901/S5}
- **WHEN** two lane runners on a machine with 4 CPUs each plan 3 lanes and start together
- **THEN** at most 4 lanes run at once across both, and each waiting lane starts when one ends

#### Scenario: a killed lane frees its slot {#testing/FR-901/S6}
- **WHEN** every machine slot is held and one lane's process is killed with `SIGKILL`
- **THEN** a waiting lane starts at once

#### Scenario: memory binds the machine cap {#testing/FR-901/S7}
- **GIVEN** 14 CPUs, 36 GiB of total memory, a 4 GiB reserve and a baseline whose largest test lane peaks at 4 GiB
- **WHEN** two lane runners each plan 6 lanes and start together
- **THEN** the cap is 8, at most 8 lanes run at once across both, and each runner prints that the cap is memory-bound

#### Scenario: container lanes share the Docker VM {#testing/FR-901/S8}
- **GIVEN** a Docker VM of 8 GiB, a baseline whose largest container lane peaks at 4 GiB, and two runners each planning 2 container lanes
- **WHEN** they start together
- **THEN** at most 2 container lanes run at once across both, while their other lanes start as machine slots allow

#### Scenario: a heavy run leaves the light slot {#testing/FR-901/S9}
- **GIVEN** a machine cap of 4 and a heavy run that plans 4 lanes
- **WHEN** it starts
- **THEN** 3 of its lanes run at once, and one slot stays free while it runs

#### Scenario: a slot port that cannot be bound {#testing/FR-901/S10}
- **GIVEN** a seam that refuses the bind of every machine slot port with `eacces`
- **WHEN** a lane runner starts a lane
- **THEN** it exits non-zero at once, naming the port and `eacces`, and runs no test
