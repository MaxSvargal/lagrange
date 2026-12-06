## ADDED Requirements

### Requirement: `testing/FR-2055` - a gate step is load-steady unless it declares otherwise

A gate step SHALL be load-sensitive only when it declares `load: :sensitive`; every other step SHALL be load-steady,
and an overload red of a load-steady step SHALL be reported at once as `testing/FR-1378` says for one. This replaces
`testing/FR-1378`'s default for a step that declares no `load:` and runs no check. A step that runs tests, boots a
product, or fails on a wall-clock limit of its own SHALL declare `load: :sensitive`. `gates.check` SHALL report as a
finding a step whose `command` names the `test` task or `Gatehouse.Tests` and that declares no `load:`.

#### Scenario: an undeclared static step fails at once {#testing/FR-2055/S1}
- **GIVEN** a precommit whose `text` step declares no `load:`, runs no check and fails at a highest load of 52
  against ceiling 21
- **WHEN** the step ends
- **THEN** `text` is failed with the load-steady line, and no rerun or wait starts

#### Scenario: a declared sensitive step keeps its rerun {#testing/FR-2055/S2}
- **GIVEN** the precommit of S1 whose failing step is `affected`, declaring `load: :sensitive`
- **WHEN** the step ends
- **THEN** `affected` reruns once as `testing/FR-1349` says

#### Scenario: an undeclared test step is a finding {#testing/FR-2055/S3}
- **GIVEN** a product's step list with a step whose `command` is `test --only doctest` and no `load:`
- **WHEN** `gates.check` runs
- **THEN** it reports the step by name and asks for `load: :sensitive`

### Requirement: `testing/FR-2056` - overload is judged by CPU pressure where the host reports it

Where the gate's cgroup has a readable `cpu.pressure` file, a load-sensitive step's red SHALL be an overload red when
the growth of that file's `some total` over the step's span is at least `GATEHOUSE_CPU_PRESSURE` percent (default 20)
of the span; the host's `/proc/pressure/cpu` SHALL stand in when the cgroup's file cannot be read. Without either, the
highest load against the ceiling (`testing/FR-1349`) SHALL decide. A seat SHALL take an overload rerun when its
`/proc/pressure/cpu` `some avg10` is under the same bound, and by load against its ceiling where it has no such file.
The step's result and `gate_step` event SHALL carry the stall percent and its source (`cgroup`, `host` or `load`).

#### Scenario: a red with little stall is not overload {#testing/FR-2056/S1}
- **GIVEN** a cgroup pressure file whose `some total` grows by 3 seconds over a failed sensitive step's 60 seconds,
  and a host load of 40 against ceiling 24
- **WHEN** the step ends
- **THEN** the red is reported at once as a red not caused by load, with stall 5 percent from `cgroup`

#### Scenario: a starved red reruns {#testing/FR-2056/S2}
- **GIVEN** the same step whose cgroup `some total` grows by 30 seconds over 60, and a seat with `some avg10` 12
- **WHEN** the step ends
- **THEN** the step reruns on that seat, and its event carries stall 50 percent from `cgroup`

#### Scenario: no pressure file falls back to load {#testing/FR-2056/S3}
- **GIVEN** no cgroup or host pressure file, and a failed sensitive step at a highest load of 52 against ceiling 21
- **WHEN** the step ends
- **THEN** the step is an overload red as `testing/FR-1349` says, with source `load`
