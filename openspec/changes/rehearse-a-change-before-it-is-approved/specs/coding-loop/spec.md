## ADDED Requirements

### Requirement: `coding-loop/FR-2113` - a change is rehearsed once before approval with its plan and one cheap turn

`mix lagrange.loop rehearse CHANGE --approval` SHALL run only on a change that `mix openspec.check` with it named finds ready
(`verification/FR-9125`). It SHALL write the change's dry-run plan, then run one turn of the cheapest model of the loop's model table on
the change's first startable task, in a scratch worktree of the base, with that task's prompt, a budget of its
`{tokens:}`, and the instruction to change nothing and answer `doable` or `not_doable` with one `file:line - reason`
per spec line it cannot meet. It SHALL remove the scratch worktree and write
`openspec/changes/CHANGE/approval-rehearsal.txt` holding the hash of the change's `proposal.md`, `design.md`,
`tasks.md` and `specs/`, the plan's session count, the task, the model, the tokens spent, the verdict and its
findings. With `--on HOST` it SHALL run there as `coding-loop/FR-473` does. No gate, land, finish, prepush or train
SHALL run it (`coding-loop/FR-1972`).

#### Scenario: a doable change gets its record {#coding-loop/FR-2113/S1}
- **GIVEN** a ready draft with two tasks and a fake agent that answers `doable`
- **WHEN** `mix lagrange.loop rehearse CHANGE --approval` runs
- **THEN** `approval-rehearsal.txt` holds the text hash, a session count, task `1.1`, the model, the tokens and `doable`, and no scratch worktree is left

#### Scenario: a not-doable answer is recorded with its lines {#coding-loop/FR-2113/S2}
- **GIVEN** the draft of S1 and a fake agent that answers `not_doable` with `specs/x/spec.md:12 - the module named does not exist`
- **WHEN** the rehearsal runs
- **THEN** the record holds `not_doable` and that finding, and the base tree is unchanged

#### Scenario: a change that is not ready is not rehearsed {#coding-loop/FR-2113/S3}
- **GIVEN** a draft with a scenario no task proves
- **WHEN** the rehearsal runs
- **THEN** it exits non-zero naming the readiness error, runs no turn and writes no record

### Requirement: `coding-loop/FR-2114` - approval requires a current doable rehearsal record

`mix gatehouse.openspec.approve`, with or without `--check` and `--by`, SHALL read the change's approval rehearsal
record through the reader `openspec: [approval_record:]` names, and SHALL refuse the change with
`approve.unrehearsed` when the record is missing or its hash differs from the change's current text, and with
`approve.not_doable`, naming each finding as a spec fix to make in the draft, when its verdict is `not_doable`. It
SHALL start no agent turn. With no reader set it SHALL refuse nothing on this ground.

#### Scenario: a current doable record is approved {#coding-loop/FR-2114/S1}
- **GIVEN** the record of `coding-loop/FR-2113/S1` and the change unchanged since
- **WHEN** a person approves the change
- **THEN** it is approved

#### Scenario: an edit after the rehearsal makes the record stale {#coding-loop/FR-2114/S2}
- **GIVEN** the record of S1 and one line of `tasks.md` changed since
- **WHEN** a person approves the change
- **THEN** it is refused with `approve.unrehearsed` and no agent turn runs

#### Scenario: a not-doable record names the fixes {#coding-loop/FR-2114/S3}
- **GIVEN** the record of `coding-loop/FR-2113/S2`
- **WHEN** a person approves the change
- **THEN** it is refused with `approve.not_doable` naming `specs/x/spec.md:12`, and the change stays a draft
