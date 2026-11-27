## ADDED Requirements

### Requirement: `testing/FR-1538` - a gate VM reads the process table at most once a second

In a gate VM, `Gatehouse.StepCpu`, the `Gatehouse.Gates.Yield` sweeper and
every test lane's `Gatehouse.Tests.Watch` SHALL take the processes they
sample from one shared reading of the process table. That reading SHALL be
taken at most once a second, only while at least one of them is live, and
SHALL give each process's parent, CPU milliseconds, RSS and niceness. A
lane whose process tree passes its RSS cap in a reading SHALL be killed
before the next reading is taken (`testing/FR-904`). A step's CPU seconds
SHALL be counted from the shared readings as `testing/FR-1388` says.

#### Scenario: three samplers and four lanes share one reading a second {#testing/FR-1538/S1}
- **GIVEN** a gate VM whose table reader counts its calls, with `StepCpu` counting one step, the `Yield` sweeper live, and four lanes each running `sleep 5` under `Watch.cmd`
- **WHEN** the lanes end
- **THEN** the reader was called at most 7 times over those 5 seconds, and no `ps` process was started

#### Scenario: a lane past its cap is still killed {#testing/FR-1538/S2}
- **GIVEN** the gate VM of S1 and a lane whose command allocates past an RSS cap of 64 MB
- **WHEN** the lane runs
- **THEN** the lane ends with status 137 and `:killed` within 3 seconds of the allocation, and the other lanes run on

#### Scenario: a step's CPU seconds are counted from the shared reading {#testing/FR-1538/S3}
- **GIVEN** the gate VM of S1 and a step whose port runs a command that uses about 2 s of CPU
- **WHEN** the step ends
- **THEN** its `cpu_s` is between 1.6 and 2.6, and the reader was not called more often than once a second during the step
