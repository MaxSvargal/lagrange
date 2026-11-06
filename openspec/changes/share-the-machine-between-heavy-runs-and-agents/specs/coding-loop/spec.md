## ADDED Requirements

### Requirement: `coding-loop/FR-149` - an agent starts only while the machine has room for it

`mix gatehouse.admit [--lane PATH]` SHALL read the one-minute load
average, the schedulers, the available memory, the free disk of
`testing/FR-1057` and the live agent leases on the machine, and SHALL
exit 0 and print `admit: ok` with each reading and its limit when all of
these hold: the load over the schedulers is at most the load bound
(`GATEHOUSE_ADMIT_LOAD`, default 1.0); the available memory less the
reserve of `Gatehouse.Budget` is at least one agent's cost
(`GATEHOUSE_AGENT_COST_MB`, default 3072); the free disk is above the
`handback` floor; and the live leases number fewer than the agent cap,
the smaller of the schedulers and the total memory less the reserve over
one agent's cost. Otherwise it SHALL exit 75, record nothing, and print
one line that begins `wait:` and names each bound that failed with its
reading and its limit. With `--lane PATH` and exit 0 it SHALL record a
lease for that worktree, with the repository, the pid of the caller and
the time, in a machine-wide directory every repository and session reads.
A second admit for a path that holds a live lease SHALL exit 0 and record
no second lease. A lease SHALL end on `mix gatehouse.admit --release
PATH`, when the worktree no longer exists, or when it is older than
`GATEHOUSE_LEASE_HOURS` (default 6); an ended lease SHALL NOT count, and
the next call SHALL remove its file. `mix gatehouse.admit --status` SHALL
list the live leases and the readings and exit 0.

#### Scenario: room for one more {#coding-loop/FR-149/S1}
- **GIVEN** readings of load 8.0 on 14 schedulers, 20 GiB available, 100 GiB free, and 3 live leases
- **WHEN** `mix gatehouse.admit --lane /w/a` runs
- **THEN** it exits 0, prints `admit: ok`, and the lease directory holds a lease for `/w/a`

#### Scenario: the load is over its bound {#coding-loop/FR-149/S2}
- **GIVEN** readings of load 43.3 on 14 schedulers and otherwise those of S1
- **WHEN** `mix gatehouse.admit --lane /w/b` runs
- **THEN** it exits 75, prints a `wait:` line naming the load, 43.3 and the bound 14.0, and records no lease

#### Scenario: memory and leases {#coding-loop/FR-149/S3}
- **GIVEN** readings of load 2.0 on 14 schedulers, 2 GiB available over the reserve, and as many live leases as the cap
- **WHEN** `mix gatehouse.admit` runs
- **THEN** it exits 75 and its line names both the memory and the leases with their readings and limits

#### Scenario: two orchestrators see one count {#coding-loop/FR-149/S4}
- **GIVEN** a cap of 4, two leases recorded from repository A and one from repository B
- **WHEN** `mix gatehouse.admit --lane /w/c` runs in repository B, and then again for `/w/d`
- **THEN** the first exits 0 and the second exits 75 naming 4 live leases

#### Scenario: a lease ends {#coding-loop/FR-149/S5}
- **GIVEN** a cap of 1 and one lease for a worktree that no longer exists
- **WHEN** `mix gatehouse.admit --lane /w/e` runs
- **THEN** it exits 0, and the old lease's file no longer exists

#### Scenario: the same lane twice {#coding-loop/FR-149/S6}
- **GIVEN** a live lease for `/w/a`
- **WHEN** `mix gatehouse.admit --lane /w/a` runs with readings under every bound
- **THEN** it exits 0 and the directory holds one lease for `/w/a`

### Requirement: `coding-loop/FR-150` - lane mode starts one admitted agent per batch the runner would form

`mix gatehouse.openspec.batches CHANGE...` SHALL print the batches that
the write-set and cap parts of `coding-loop/FR-051` form over the open
tasks of the named changes, in run order: one line per batch with its
change, its task ids and its write set, and with `--json` one JSON object
per batch. The write set of a task and the batch rule SHALL be computed by
one function in `gatehouse_openspec` that the runner's batching also
calls. The orchestrator skill's lane reference SHALL direct the
orchestrator to start one agent per batch that command prints, never one
agent per task, to run `mix gatehouse.admit --lane PATH` before each
start, to start nothing on exit 75 until a lane ends or a later call
exits 0, and to run `mix gatehouse.admit --release PATH` when a lane
hands back.

#### Scenario: overlapping tasks share an agent {#coding-loop/FR-150/S1}
- **GIVEN** a change whose tasks 1.1, 1.2 and 1.3 all name `packages/gatehouse/lib/gatehouse/heavy_run.ex`, and `batch_tasks: 6`
- **WHEN** `mix gatehouse.openspec.batches CHANGE` runs
- **THEN** it prints one batch holding 1.1, 1.2 and 1.3

#### Scenario: disjoint tasks do not {#coding-loop/FR-150/S2}
- **GIVEN** task 1.1 naming only `packages/gatehouse/lib/gatehouse/heavy_run.ex` and task 1.2 naming only `packages/lagrange_host/lib/lagrange_host/molecule.ex`
- **WHEN** the command runs
- **THEN** it prints two batches

#### Scenario: the cap {#coding-loop/FR-150/S3}
- **GIVEN** `batch_tasks: 2` and three tasks naming the same file
- **WHEN** the command runs
- **THEN** it prints a batch of 1.1 and 1.2 and a batch of 1.3

#### Scenario: one rule for the runner and the lanes {#coding-loop/FR-150/S4}
- **GIVEN** a fixture change with six tasks of mixed write sets
- **WHEN** the command runs with `--json` and the runner's dry run plans the same change
- **THEN** both list the same batches with the same task ids

#### Scenario: the skill admits before it starts {#coding-loop/FR-150/S5}
- **GIVEN** the shipped `lagrange-orchestrator/references/lanes.md`
- **WHEN** a test reads its start steps
- **THEN** they name `mix gatehouse.openspec.batches`, `mix gatehouse.admit --lane`, the wait on 75 and `mix gatehouse.admit --release`
