## ADDED Requirements

### Requirement: `coding-loop/FR-1582` - the next train gates on the flight's tree while the flight gates

While a train of a repository is in its prepush, the lander SHALL form the next train from the unheld queue on the flight's `land/` tip, run the checks of `coding-loop/FR-849` there, and start its own prepush at once on its own seat, when `coding-loop/FR-1584` admits it. That train SHALL push the base branch only as a fast-forward over the flight, only after the flight landed. When the flight ends any other way, the lander SHALL stop that train, SHALL judge no entry by its result, and its entries SHALL form again on the base branch under a new train name. A red result of that train SHALL be judged only after the flight landed. At most two trains of a repository SHALL be in their prepush at once; an express train of `coding-loop/FR-851` is not counted.

#### Scenario: the next train gates beside the flight and pushes after it {#coding-loop/FR-1582/S1}
- **GIVEN** train `t1` in its prepush with its `land/` tip pushed, and two queued entries past their settle window
- **WHEN** the lander runs
- **THEN** train `t2` forms on the tip of `t1`, its prepush starts while `t1` runs, and when `t1` lands `t2` pushes the base branch as a fast-forward over `t1`

#### Scenario: a red flight voids the next train {#coding-loop/FR-1582/S2}
- **GIVEN** `t2` gating on the tip of `t1`, and `t1` ending red
- **WHEN** `t1` is judged
- **THEN** `t2` is stopped, no red line and no hold come from it, and its entries form a new train on the base branch

#### Scenario: a red next train waits for the flight {#coding-loop/FR-1582/S3}
- **GIVEN** `t1` still in its prepush and `t2` ending red first
- **WHEN** the lander runs
- **THEN** `t2` is not judged until `t1` landed, and then its entries are bisected as `coding-loop/FR-456` says

#### Scenario: no third train starts {#coding-loop/FR-1582/S4}
- **GIVEN** `t1` and `t2` both in their prepush and a third due queue
- **WHEN** the lander runs
- **THEN** no third prepush starts and an express train still may

### Requirement: `coding-loop/FR-1583` - the two halves of a red train gate side by side

After a red train of more than one entry bisects, the lander SHALL form both halves at once on the base branch and run their prepush side by side, under `coding-loop/FR-1584`. The queue's next train SHALL form speculatively on the first half as `coding-loop/FR-1582` says. A half that finds the base branch moved by the other half SHALL be requeued as a moved base is. A half that is red alone SHALL hold its entry as `coding-loop/FR-850` says.

#### Scenario: both halves gate at once {#coding-loop/FR-1583/S1}
- **GIVEN** a red train of four entries
- **WHEN** it bisects
- **THEN** two half trains form on the base branch and both prepush runs overlap

#### Scenario: the second green half is requeued {#coding-loop/FR-1583/S2}
- **GIVEN** both halves green and the first one landed
- **WHEN** the second half would push
- **THEN** it is requeued on the new base and holds nothing

### Requirement: `coding-loop/FR-1584` - a second or third prepush starts only when the gate host has room

A prepush that would be the second or third of its repository SHALL start only when the gate host offers a seat for a heavy run (one seat stays for light runs) and free memory of `land: [gate_vms:]` (default 2) times `GATEHOUSE_VM_CEILING` plus the gate's reserve, read without running mix on the gate host. Otherwise it SHALL wait and log the reason once. A reading that fails SHALL count as no room. The first prepush of a repository SHALL read nothing. The ceiling SHALL be read and never lowered.

#### Scenario: short memory waits {#coding-loop/FR-1584/S1}
- **GIVEN** a flight in its prepush and a gate host reporting less free memory than the guard needs
- **WHEN** the next train is formed
- **THEN** its prepush does not start and one log line names the reason

#### Scenario: a failed reading is no room {#coding-loop/FR-1584/S2}
- **GIVEN** a reading of the host that exits non-zero
- **WHEN** the guard decides
- **THEN** the second prepush waits, and the first prepush of a quiet repository still starts without a reading

### Requirement: `coding-loop/FR-1585` - a red landing record carries its class

Each red landing record and its log line SHALL carry `class`: `harness` for exit 137, 124 or 75 of the gate or a refused push; `flaky` when every failed test passed when the gate reran it alone and only test steps failed; `base` when every test that failed alone is red on the base branch at that seat (a person-kept ledger, or the same test red alone at that seat on the same base in a train of other entries); otherwise `real`. `mix gatehouse.land status --reds` SHALL print the count per day, repository and class.

#### Scenario: each class from its log {#coding-loop/FR-1585/S1}
- **GIVEN** four gate logs: exit 137, a test failing under load and passing alone, a test red alone on the base too, and a test red alone only on the train
- **WHEN** the lander records them
- **THEN** their classes are `harness`, `flaky`, `base` and `real`

#### Scenario: status counts by class {#coding-loop/FR-1585/S2}
- **GIVEN** a land log with reds of two repositories on two days
- **WHEN** `mix gatehouse.land status --reds` runs
- **THEN** it prints one count per day, repository and class
