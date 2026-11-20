## ADDED Requirements

### Requirement: `testing/FR-1408` - a heavy run kept back by the load is admitted within a bound

The head of a heavy-run queue (the first queued ticket `testing/FR-1239`
would admit) that a free heavy seat would take but the load ceiling of
`testing/FR-1348` keeps back SHALL record when the ceiling first kept it
back, and SHALL keep that time until it is admitted, cancelled or no longer
the head. Once it has been kept back for `heavy: [starve_after_s:]` in
`.gatehouse.exs` (900 when unset, `nil` for no aging), the run SHALL be
aged. While a run of a queue of the machine's account is aged:

- the gate slot pool of `testing/FR-1181` SHALL hand out no new slot while
  any slot of it is held, whatever the load, naming the aged run as the
  reason; with no slot held it SHALL hand one out;
- the aged run SHALL be admitted under the ceiling as before;
- once it has been kept back for twice `starve_after_s`, it SHALL be
  admitted on the first pass that finds a free heavy seat, whatever the
  load, and its log SHALL say `admitted over the ceiling after S s: load L,
  ceiling C`. Its `--after` run, its seat and every other check of its
  admission still apply.

`mix gatehouse.heavy status` SHALL show an aged run's waiting line as
`waiting: load L over ceiling C; aged S s, light work held, admitted at the
latest in T s`. A queue SHALL publish its aged run where every process of
the account can read it without loading a project, and SHALL withdraw it
when the run is admitted or cancelled or when the queue's runner is gone.

#### Scenario: a starved head is admitted at the hard bound {#testing/FR-1408/S1}
- **GIVEN** `starve_after_s: 10`, a free heavy seat, a load that stays at 30 over a ceiling of 24, and one queued run
- **WHEN** the run has been kept back for 20 s
- **THEN** it is admitted on the next pass, and its log holds `admitted over the ceiling after 20 s: load 30, ceiling 24`

#### Scenario: the load falls while the run is aged {#testing/FR-1408/S2}
- **GIVEN** the run of S1 aged after 10 s
- **WHEN** the load reads 20 at 12 s
- **THEN** it is admitted at 12 s under the ceiling, and it is no longer published as aged

#### Scenario: light slots hold while a run is aged {#testing/FR-1408/S3}
- **GIVEN** an aged run in the queue, a load of 22 under the ceiling of 24, a gate slot pool of 3 with one slot held
- **WHEN** a precommit asks the pool for a slot
- **THEN** it takes none and its reason names the aged run; with no slot held it takes one

#### Scenario: a busy seat does not age a run {#testing/FR-1408/S4}
- **GIVEN** `starve_after_s: 10`, every heavy seat held for 30 s, the load at 30, and one queued run
- **WHEN** a seat frees at 30 s
- **THEN** the run is not aged and waits under the ceiling, its time kept back counted from 30 s

#### Scenario: status names the aged run {#testing/FR-1408/S5}
- **GIVEN** a run kept back for 1000 s with `starve_after_s: 900`, load 25 and ceiling 24
- **WHEN** `mix gatehouse.heavy status` runs
- **THEN** the run's waiting line reads `waiting: load 25 over ceiling 24; aged 1000 s, light work held, admitted at the latest in 800 s`

### Requirement: `testing/FR-1409` - admission compares the five-minute load with the ceiling

Every comparison of a load with the ceiling of `testing/FR-1348` (a queue's
admission, the gate slot pool, the precommit offload of `testing/FR-1247`,
the route of `testing/FR-1347` and the pull pass of `testing/FR-1350`) SHALL
read the five-minute load average: on Linux the second field of
`/proc/loadavg`, elsewhere the second figure of `sysctl -n vm.loadavg`.
`GATEHOUSE_LOADAVG` naming a file SHALL be read the same way, and a number
SHALL set both figures. The waiting line of `status` SHALL name the
five-minute figure that decided and the one-minute figure beside it, and
`mix gatehouse.heavy seat --json` SHALL report both. The duration history's
highest load (`testing/FR-1346`) and the overload sampling of
`testing/FR-1349` SHALL keep the one-minute figure.

#### Scenario: a one-minute burst does not hold the run {#testing/FR-1409/S1}
- **GIVEN** a free heavy seat, a ceiling of 24, and a load file reading `26.10 22.40 21.00 3/900 1234`
- **WHEN** a queued run's admitter passes
- **THEN** the run is admitted

#### Scenario: a one-minute dip does not admit the run {#testing/FR-1409/S2}
- **GIVEN** a free heavy seat, a ceiling of 24, and a load file reading `20.00 25.30 23.00 3/900 1234`
- **WHEN** a queued run's admitter passes
- **THEN** the run stays queued and `status` shows `waiting: load 25.3 over ceiling 24 (one minute 20)`

#### Scenario: the macOS figure {#testing/FR-1409/S3}
- **GIVEN** `sysctl -n vm.loadavg` printing `{ 26.10 22.40 21.00 }`
- **WHEN** the seat reads its load
- **THEN** it reads 22.4 for admission and 26.1 as the one-minute figure

#### Scenario: the slot pool reads the same figure {#testing/FR-1409/S4}
- **GIVEN** a load file reading `26.10 22.40 21.00 3/900 1234`, a ceiling of 24 and one slot of the pool held
- **WHEN** a precommit asks for a slot
- **THEN** it takes one

### Requirement: `testing/FR-1410` - a queued run nobody waits on leaves the queue

`mix gatehouse.heavy -- CMD`, a rung that enqueues and waits on its ticket,
and `mix gatehouse.heavy wait ID` SHALL record their own process in the
ticket as a waiter, by pid and the process's start time, for as long as they
wait, and SHALL remove it when they return. A queued ticket that has had a
waiter and has had no live waiter for `heavy: [abandon_after_s:]` in
`.gatehouse.exs` (300 when unset, `nil` to keep every ticket) SHALL be
cancelled as a queued run is cancelled (`testing/FR-1239`), with the note
`abandoned: no live waiter within S s`, S being `abandon_after_s`, at the next pass of any process over the
queue, and SHALL never be admitted. A waiter whose pid is alive with another
start time SHALL count as gone. A ticket that never had a waiter (`enqueue`
alone) SHALL stay queued. A running ticket SHALL NOT be stopped when its
waiters go. `status` SHALL show for each queued ticket its live waiters, or
how long it has had none.

#### Scenario: a killed client's ticket is cancelled {#testing/FR-1410/S1}
- **GIVEN** `abandon_after_s: 2`, a held seat, and tickets `a` and `b` queued by `mix gatehouse.heavy -- CMD`, with `a`'s client killed with `SIGKILL`
- **WHEN** 3 s pass and the seat frees
- **THEN** `a` is cancelled with `abandoned: no live waiter within 2 s`, its command never starts, and `b` is admitted

#### Scenario: a wait inside the grace keeps the place {#testing/FR-1410/S2}
- **GIVEN** `abandon_after_s: 10`, ticket `a` queued behind a holder with its client killed
- **WHEN** `mix gatehouse.heavy wait a` starts 2 s later
- **THEN** `a` keeps its place, and the wait returns `a`'s exit once it has run

#### Scenario: an enqueue alone stays {#testing/FR-1410/S3}
- **GIVEN** `abandon_after_s: 2` and ticket `c` from `mix gatehouse.heavy enqueue` behind a holder, never waited on
- **WHEN** 5 s pass
- **THEN** `c` is still queued

#### Scenario: a running ticket outlives its waiter {#testing/FR-1410/S4}
- **GIVEN** `abandon_after_s: 2` and a running ticket whose client is killed
- **WHEN** 5 s pass
- **THEN** the run is still running and ends with its own exit

#### Scenario: a reused pid is not a waiter {#testing/FR-1410/S5}
- **GIVEN** `abandon_after_s: 2` and a queued ticket whose recorded waiter pid now belongs to a process with another start time
- **WHEN** 3 s pass
- **THEN** the ticket is cancelled as in S1
