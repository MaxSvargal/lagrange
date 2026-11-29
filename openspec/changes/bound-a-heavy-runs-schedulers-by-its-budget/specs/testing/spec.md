## ADDED Requirements

### Requirement: `testing/FR-1478` - a heavy run's schedulers and test lanes follow its share of the host's budget

Every gate run that a seat admits as heavy or light SHALL run on its
share of the host. This SHALL hold whether the run starts through
`lagrange-lane-gate`, `lagrange-prepush` or the heavy queue's start.

The run's seats SHALL be, in this order:
- `GATEHOUSE_SEATS` when it is set.
- Else, when the host profile gives a lane gate core budget, the budget's
  cores divided by the run's weight (heavy or light), rounded down and at
  least 1.
- Else, for a heavy run, `GATEHOUSE_HEAVY_RUNS` when it is above 1.
- Else 1.

The run's share N SHALL be the seat's CPUs divided by those seats, rounded
down and at least 2, as `testing/FR-1284` divides them.

The starter SHALL put `+S N:N` in the `ERL_AFLAGS` of the gate's own VM
and SHALL pass the seats on to it, so every child VM gets the same N. An
operator's `+S` and the off switch of `testing/FR-1284` SHALL keep working
as they do now.

The gate SHALL plan its test lanes, its cases per lane and every other
count it bases on the online schedulers from N, never from the host's
CPUs.

#### Scenario: three heavy prepushes on a 32-core host with a 40-core budget {#testing/FR-1478/S1}
- **GIVEN** a seat with 32 CPUs, a lane gate core budget of 40, heavy weight 13 and light weight 4, and no `GATEHOUSE_SEATS`
- **WHEN** `lagrange-prepush` starts a heavy prepush, and the lane gate starts a light run
- **THEN** the prepush's gate VM and each of its test VMs carry `+S 10:10` (seats 3), and the light run's carry `+S 3:3` (seats 10)

#### Scenario: no budget falls back to the heavy seats {#testing/FR-1478/S2}
- **GIVEN** a seat with 32 CPUs, no lane gate core budget, `GATEHOUSE_HEAVY_RUNS=3` and no `GATEHOUSE_SEATS`
- **WHEN** the heavy queue starts a heavy run
- **THEN** its gate VM and test VMs carry `+S 10:10`, and with `GATEHOUSE_SEATS=4` set as well they carry `+S 8:8`

#### Scenario: the test lanes are planned for the share {#testing/FR-1478/S3}
- **GIVEN** the heavy prepush of S1 and an affected step of 40 test files on an idle seat
- **WHEN** the step plans its lanes
- **THEN** its budget line names 10 CPUs, and its lanes at once times its `--max-cases` are at most the case total the budget plans for 10 schedulers, not the one for 32

### Requirement: `testing/FR-1479` - a red of timeouts alone under load over the budget reruns once and is marked load-red

A gate step can end failed, not blocked, with all of these true:
- Every failure in its output is a timeout: an `ExUnit.TimeoutError`, an
  exit with reason `:timeout`, or the step's own time limit.
- The highest load sampled during the step (`testing/FR-1349`) was over the
  host's core budget, or over the seat's CPUs when the host has no budget.
- `testing/FR-1349` did not already rerun the step.

Such a step SHALL run once more, alone, in the way `testing/FR-1349` reruns
a step: the same command, the same tree and the same choice of seat, with
no other heavy run admitted on that seat while it runs.

When the rerun passes:
- The step SHALL be reported `ENVIRONMENT (load-red)` with the load, the
  budget, the timeout count and the seconds of both runs.
- A `step_load_red` event SHALL be written.
- The step SHALL NOT fail the gate.

When the rerun fails with any failure that is not a timeout, the step SHALL
be failed with both outputs.

When the rerun fails with timeouts alone again:
- The gate SHALL fail with the verdict `load-red`, naming both loads.
- The loop SHALL NOT start a fix turn for that verdict, and SHALL NOT count
  it as the lane's red.
- The loop SHALL queue the prepush once more after the host's load is under
  its budget.

A step SHALL rerun at most once per gate run, counting both this rerun and
the one of `testing/FR-1349`. A step that has any failure other than a
timeout SHALL NOT rerun under this requirement.

#### Scenario: a timeouts-only red under load reruns green {#testing/FR-1479/S1}
- **GIVEN** a prepush on a seat with a core budget of 40 and a ceiling of 48, whose `affected` step fails with 7 failures, all `ExUnit.TimeoutError`, at a highest load of 44
- **WHEN** the step ends
- **THEN** it reruns once alone, passes, and is reported `ENVIRONMENT (load-red)` with load 44, budget 40 and 7 timeouts. A `step_load_red` event is written and the gate passes

#### Scenario: a timeouts-only red again is load-red and not charged to the diff {#testing/FR-1479/S2}
- **GIVEN** the step of S1 failing again on its rerun with timeouts alone
- **WHEN** the rerun ends
- **THEN** the gate fails with the verdict `load-red`, the loop starts no fix turn and counts no lane red, and the prepush is queued again once the load is under 40

#### Scenario: a mixed red or a calm red does not rerun {#testing/FR-1479/S3}
- **GIVEN** one step that fails with 4 timeouts and 1 assertion failure at a highest load of 44, and another that fails with timeouts alone at a highest load of 30
- **WHEN** each step ends
- **THEN** both are failed at once, no rerun starts, and neither is reported `load-red`
