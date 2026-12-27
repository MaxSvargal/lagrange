## ADDED Requirements

### Requirement: `verification/FR-10635` - a gate step over the VM's ceiling is red and the gate goes on

When the VM of a gate passes the ceiling of `verification/FR-1179` while steps run, the watchdog SHALL kill the running
step whose processes hold the most memory, with every process that shares its group leader, and SHALL NOT halt the VM.
The step SHALL end `failed`, with the VM's total, the ceiling, the step's own memory and the memory by kind in its
message, and the steps after it SHALL run. With no step running, the VM SHALL halt as `verification/FR-1179` says.

#### Scenario: a greedy step is red and the next step runs {#verification/FR-10635/S1}
- **GIVEN** a gate of two steps under a ceiling 300 MB over the VM's total, the first growing without end over 64 processes that each stay under the step's heap cap
- **WHEN** the gate runs
- **THEN** the first step is `failed` with a message naming `GATEHOUSE_VM_CEILING`, the second is `ok`, and the VM ends with status 0

### Requirement: `verification/FR-10636` - Credo runs in its own VM on a bounded number of schedulers

A `credo` step SHALL run in a child VM on at most 8 schedulers, and no more than the gate's VM has, over the whole tree
and over selected files alike, whether it is declared as `:credo` or as a Mix step. The child SHALL run the watchdog of
`verification/FR-1179` with the ceiling the gate's VM has.

#### Scenario: both declarations run in the bounded child {#verification/FR-10636/S1}
- **GIVEN** a gate VM of 12 schedulers and the steps `:credo` and `{:credo, {:mix, ["credo", "--strict"]}, []}`
- **WHEN** each runs with no selected files, and the first with `lib/a.ex` selected
- **THEN** each starts `mix` with `+S 8:8` in `ERL_AFLAGS`, the watchdog's start before `credo --strict`
