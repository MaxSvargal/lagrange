## ADDED Requirements

### Requirement: `verification/FR-12283` - a task plans no module of a declared family by hand

`Gatehouse.OpenSpec.TaskFamilies` SHALL give a finding that names the change, the task and the family for each open task that names a module matching a pattern of `openspec: [task_families:]`, a list of a name and a pattern in which `*` stands for one character or more. It SHALL give none for a module that `lib/` defines where HEAD left the base, for a task that carries `{WORD: FAMILY, REASON}` with that family and a reason, for a ticked task, for a task the base already holds in the same state, and for a change of level `process`. `openspec: [task_family_exit:]` SHALL set WORD, `by hand` by default. A marker inside backticks SHALL NOT count. An empty list SHALL give no finding. When the base cannot be read, the check SHALL say so and block nothing.

#### Scenario: a module of a family planned by hand {#verification/FR-12283/S1}
- **GIVEN** the family `screens` with the pattern `*Live`, and no `Shop.Web.CartLive` in `lib/`
- **WHEN** a branch adds the open task 1.2, which names `Shop.Web.CartLive`
- **THEN** the finding names the change, task 1.2, the module, the family and the marker

#### Scenario: a way out with a reason {#verification/FR-12283/S2}
- **WHEN** the task carries the marker with the family and a reason
- **THEN** there is no finding, and there is one when the reason is empty, the family is another or the marker is in backticks

#### Scenario: what is not judged {#verification/FR-12283/S3}
- **WHEN** the task is ticked, names a module the base defines, stands in a change of level `process`, or is held by the base in the same state
- **THEN** there is no finding

#### Scenario: no family {#verification/FR-12283/S4}
- **WHEN** `task_families:` is empty
- **THEN** the check runs among the OpenSpec checks and gives no finding
