## ADDED Requirements

### Requirement: `testing/FR-1115` - a push gate runs the steps its suites do not read beside the suites

In a push gate, the step that runs the test suites SHALL start as soon as `compile` and the steps that write the build the suites read have passed, and SHALL NOT wait for any other step. Every step that is not the suites and reads nothing they write SHALL run while the suites run. A step the suites wait for SHALL be named in that step's `Needs` cell of the gate table, and `mix gates.check` SHALL accept those edges. A step that starts a build or a script and takes no machine slot of its own SHALL hold a lane slot and a machine seat while it runs, so on a machine with one slot it runs in sequence with the lanes and the other held steps. The summary, its step order, the exit code and the pass record in `_build/prepush.passed` SHALL be those of a run where every step ran in list order. A step that fails beside the suites SHALL fail the gate and be reported with its fix after the suites finish. This amends `testing/FR-939` only for the step that runs the suites.

#### Scenario: independent steps overlap the suites {#testing/FR-1115/S1}
- **GIVEN** a gate whose suites step needs only `compile`, and two static steps that each sleep
- **WHEN** the gate runs
- **THEN** each static step starts after the suites start and before they end, and the step that waits for the suites starts after they end

#### Scenario: a declared edge keeps its order {#testing/FR-1115/S2}
- **GIVEN** the gate of S1 with the suites step also needing one static step
- **WHEN** the gate runs
- **THEN** that static step ends before the suites start, and the other static step still overlaps them

#### Scenario: one slot runs held steps in sequence {#testing/FR-1115/S3}
- **GIVEN** two steps that hold a slot and one that does not, all ready together, and one lane slot or one machine seat
- **WHEN** the gate runs
- **THEN** the two held steps do not overlap and the third overlaps the first; with four seats and four lane slots all three overlap

#### Scenario: a failing step beside the suites {#testing/FR-1115/S4}
- **GIVEN** the gate of S1 where one static step fails
- **WHEN** the gate runs
- **THEN** the suites still run to the end, the summary names the failed step with its fix, the step that waits for all static steps is skipped naming it, and the report raises
