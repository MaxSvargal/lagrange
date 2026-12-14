## ADDED Requirements

### Requirement: `coding-loop/FR-10024` - only a commit of a change's task work carries it

The reader of `coding-loop/FR-10011` SHALL count a commit on `origin/main` as carrying CHANGE only when it changes a
path outside `openspec/`, names CHANGE in a `Change:` trailer and names in a `Task:` trailer a task of CHANGE that
`main`'s `tasks.md` leaves open, unless that `tasks.md` names it in a `Progress: SHA` line. A commit naming CHANGE in a
`Change:` trailer with no `Task:` trailer (a format pass, a roadmap edit, a mention) SHALL carry nothing, whether or
not a task of CHANGE is ticked. A lane merge carries CHANGE through the task commits it brings onto `main`.

#### Scenario: a format pass and a roadmap edit naming the change carry nothing {#coding-loop/FR-10024/S1}
- **GIVEN** `main` holds a commit changing `lib/a.ex` and one changing `docs/roadmap.md`, each with `Change: fix-it` and no `Task:` trailer, and no task of `fix-it` is ticked
- **WHEN** the reader runs for `fix-it`
- **THEN** it names nothing and the command goes on

### Requirement: `coding-loop/FR-10025` - a main repair that edited nothing is never refused as gaming

The generated repair change of `coding-loop/FR-2231` SHALL hold `.openspec.yaml`, `proposal.md` and `tasks.md` and no
`contract.yaml`: its `skip_specs: true` stands for the contract (`coding-loop/FR-807`), and a `contract.yaml` the
runner writes is a path a product's `readonly` guard holds, which the session's guards would read as the agent's edit.
The runner SHALL refuse a turn for gaming only when the turn edited (`coding-loop/FR-526`); a red `readonly` or
`test_integrity` guard on a turn that edited nothing SHALL be judged as any other red.

#### Scenario: the repair change holds no contract {#coding-loop/FR-10025/S1}
- **GIVEN** a repair request for the red sha `fee1234567890`
- **WHEN** the files of its generated change are built
- **THEN** they are `.openspec.yaml`, `proposal.md` and `tasks.md`, and the metadata sets `skip_specs: true`

#### Scenario: a turn with no edit and a red readonly guard is not refused {#coding-loop/FR-10025/S2}
- **GIVEN** a loop whose guards answer a red `readonly` marked gaming, and a turn that writes nothing
- **WHEN** the runner judges the turn
- **THEN** the loop does not end `refused` and no verdict names the reason `gaming`
