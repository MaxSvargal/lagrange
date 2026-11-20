## ADDED Requirements

### Requirement: `verification/FR-1368` - a person task an approved contract already meets is ticked by rule

`mix gatehouse.openspec.tick_met CHANGE...` SHALL name, for each named
change, every open task that carries exactly one
`{person: person/<file>}` marker and a `{no-behavior: <reason>}` marker
with a non-empty reason, whose person file has one of these shapes, and
whose shape is met:

- an action file whose manifest `Command:` is one
  `mix gatehouse.openspec.approve` invocation with no other command and
  no shell operator; met when every change it names is `approved` or
  `in-progress`, holds no proposed contract left to move, and the
  approval's `check:` run (with `reapprove:` for an in-progress change)
  approves every named change;
- a patch file whose every target is the change's own `contract.yaml` or
  proposed contract; met when `git apply --reverse --check` passes on it
  and the approval's `check:` run approves the change.

Every other open task with a `{person:}` marker SHALL be left open and
named with the first reason it does not qualify. The command SHALL write
nothing without `--commit`. With `--commit` it SHALL tick the met tasks
and write one commit per change in the task commit shape of
`coding-loop/FR-145`, its trailers `Change:`, a `Task:` per ticked task,
`Ticked-By: rule` and `Tick-Rule: verification/FR-1368`.
`mix gatehouse.openspec.task_commit --trailer` SHALL refuse `Ticked-By:`
and `Tick-Rule:`.

#### Scenario: a met approval task is ticked {#verification/FR-1368/S1}
- **GIVEN** an `approved` change C with `contract.yaml` and no proposed contract, and task 3.1 `{person: person/001-approve.md} Approve C {no-behavior: an approval}` whose manifest reads `Command: mix gatehouse.openspec.approve C --commit`
- **WHEN** `mix gatehouse.openspec.tick_met C --commit` runs
- **THEN** 3.1 is ticked, and one new commit carries `Change: C`, `Task: 3.1`, `Ticked-By: rule` and `Tick-Rule: verification/FR-1368`

#### Scenario: a draft's approval task stays open {#verification/FR-1368/S2}
- **GIVEN** the task and person file of S1 in a change C whose status is `draft`
- **WHEN** the command runs with `--commit`
- **THEN** 3.1 stays open, the output names it with "C is draft", and no commit is written

#### Scenario: a second command or a second marker disqualifies {#verification/FR-1368/S3}
- **GIVEN** an `approved` change with task 3.2 whose manifest reads `Command: mix gatehouse.openspec.approve C && mix host.converge`, and task 3.3 carrying the marker of S1 and a second `{person:}` marker
- **WHEN** the command runs with `--commit`
- **THEN** neither task is ticked, each is named with its reason, and no commit is written

#### Scenario: an applied contract patch is ticked {#verification/FR-1368/S4}
- **GIVEN** an `approved` change C whose task 4.1 `{person: person/001-contract.yaml.patch} ... {no-behavior: a contract edit}` names a patch to C's `contract.yaml` that is already applied, and task 4.2 naming a patch to `.gatehouse.exs` that is already applied
- **WHEN** the command runs with `--commit`
- **THEN** 4.1 is ticked in a commit with the rule's trailers, and 4.2 stays open, named as a patch outside the change's contract
