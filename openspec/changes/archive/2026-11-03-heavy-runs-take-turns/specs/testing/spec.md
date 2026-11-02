## RENAMED Requirements

- FROM: `### Requirement: `testing/FR-935` — disk-heavy container tests on one machine take turns`
- TO: `### Requirement: `testing/FR-935` — heavy runs on one machine take turns`

## MODIFIED Requirements

### Requirement: `testing/FR-935` — heavy runs on one machine take turns

A full run of the test lanes, a push gate, a Molecule scenario and a test's image build SHALL run
one at a time across every worktree on the machine, the second waiting and printing who holds the
lock. Inside a run, its container scenarios and image builds SHALL take turns with each other, so
the Docker VM's peak is the largest of them and not their sum, while its lanes still run side by
side. The lock SHALL be held only by the process doing the work, and the kernel SHALL free it the
moment that process dies, with nothing left for anyone to kill or clean up.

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

## ADDED Requirements

### Requirement: `testing/FR-936` — container tests run when asked and in the push gate's tier

`:integration_docker` tests SHALL NOT run from a plain `mix test` in `lagrange_host`, `ops` or
`lagrange_browser`, nor from `mix test.affected`. They SHALL run when named by `--only` or
`--include`, from `mix test.tiers`, and from `mix prepush` through `mix test.affected --gate`. A
machine with no Docker daemon SHALL print that the tier did not run.

#### Scenario: a plain run starts no container {#testing/FR-936/S1}
- **WHEN** `mix test` runs a Molecule test file in `lagrange_host` with a `docker` on the path that records each call
- **THEN** the test is excluded and `docker` is never called

#### Scenario: affected lanes hold the tier back and the gate runs it {#testing/FR-936/S2}
- **WHEN** the lanes are built for `mix test.affected` and for `--gate`
- **THEN** every affected lane excludes `integration_docker` and leaves out a file whose module carries it, and the gate adds a lane per package with `--only integration_docker`

#### Scenario: no daemon, no lane {#testing/FR-936/S3}
- **WHEN** the tier's probe answers false
- **THEN** the gate adds no Docker lane and prints that the tier did not run
