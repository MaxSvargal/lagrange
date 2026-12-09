## ADDED Requirements

### Requirement: `coding-loop/FR-2185` - a lane's finish is a declared list of steps

Each radius's entry under `loop: [finish:]`, other than `merged:`, SHALL be a list of steps, run in order before the hand-back. A step SHALL be one of:
- a string, run as a shell command in the worktree, as `coding-loop/FR-020` runs it today;
- `{:gate, NAME}`, the gatehouse step NAME run on the worktree;
- `{:turn, KIND}`, a turn of a kind registered under `coding-loop/FR-2179`, whose `next/2` gives the step's answer;
- `:scoped_mutation`, the run of `coding-loop/FR-2177`;
- `:review_report`, the report of `coding-loop/FR-1632`;
- `:review`, the reviewer's turn and its verdict routing as they are today.

A step SHALL answer `:ok`, `{:red, FINDINGS}`, `{:note, KEY, VALUE}`, `{:park, REASON}` or `{:wait, REASON}`. A note SHALL be passed to every later step of the same finish, and the finish SHALL go on. Red findings SHALL go to the repair of `coding-loop/FR-641`, and after the repair the finish SHALL resume at the step that was red. A park or a wait SHALL end the finish as `park/5` and the `finish_parked` event end it today.

The default named steps SHALL be `:scoped_mutation`, `:review_report` and `:review`, in that order. A list of strings only SHALL run those commands and then the default named steps. A list that names steps but not `:review` SHALL get `:review` appended, and config load SHALL log a warning naming the radius. Config load SHALL refuse a step it does not know, and a `{:turn, KIND}` whose kind is not registered, naming the radius and the step.

#### Scenario: a red command is repaired and the finish resumes there {#coding-loop/FR-2185/S1}
- **GIVEN** `finish: [critical: ["mix one", "mix two"]]`, where `mix two` fails once and passes after a repair turn
- **WHEN** a critical change finishes
- **THEN** `mix one` runs once, `mix two` runs twice with one repair turn between, and the default named steps run after the second `mix two` passes

#### Scenario: a note reaches a later step {#coding-loop/FR-2185/S2}
- **GIVEN** a finish whose `:review_report` step answers `{:note, :review_report, "REPORT"}`
- **WHEN** the `:review` step builds the reviewer's prompt
- **THEN** the prompt holds `REPORT`

#### Scenario: an unknown step is refused at load {#coding-loop/FR-2185/S3}
- **GIVEN** `finish: [critical: [:lint_magic]]`, or `finish: [critical: [{:turn, :nope}]]` with no kind `nope` registered
- **WHEN** the configuration loads
- **THEN** it raises naming `critical` and the step

#### Scenario: a list without the review gets it {#coding-loop/FR-2185/S4}
- **GIVEN** `finish: [critical: ["mix one", :scoped_mutation]]`
- **WHEN** the configuration loads
- **THEN** the critical list is `["mix one", :scoped_mutation, :review]`, and a warning names `critical`

### Requirement: `coding-loop/FR-2186` - the runner walks the finish and names no step

The runner SHALL run a lane's finish through one walker, `Lagrange.Loop.Finish.Steps.run/3`, and SHALL hold no code for a single step. A structural test SHALL fail when `packages/lagrange_loop/lib/lagrange/loop/runner.ex` or its split modules call `Lagrange.Loop.Finish.commands/3`, `Lagrange.Loop.Reviewer.review/3` or a named step's module. The events `finish_commands`, `scoped_mutation`, `scoped_mutation_failed`, `reviewed` and `finish_parked` SHALL keep their names and fields.

#### Scenario: the runner calls no step {#coding-loop/FR-2186/S1}
- **GIVEN** the loop's source
- **WHEN** the structural test reads `runner.ex` and its split modules
- **THEN** it finds no call to `Finish.commands/3`, `Reviewer.review/3` or a step module, and fails when one is added

#### Scenario: a recorded finish logs the same events {#coding-loop/FR-2186/S2}
- **GIVEN** a recorded finish of today's loop (one red command, one repair, one blocking review, one passing review)
- **WHEN** the same finish runs through the walker with the same agent replies
- **THEN** the event log has the same event names, in the same order, with the same fields
