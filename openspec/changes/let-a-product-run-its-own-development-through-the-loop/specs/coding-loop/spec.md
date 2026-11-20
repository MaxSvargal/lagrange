## ADDED Requirements

### Requirement: `coding-loop/FR-212` - the package explains how a product adopts the loop, and a test proves the example loads

`packages/lagrange_loop/README.md` SHALL hold a section named "Adopt the
loop in a product" that gives, each under its own heading: the
dependency form (`only: [:dev, :test]`, `runtime: false`, a path or a
git `ref:`); a `.gatehouse.exs` skeleton as one fenced `elixir` block;
the host profile file and its keys; how the skills a worktree needs
reach it, including `lagrange-lane-protocol` and the command
`mix gatehouse.openspec.skills`; the gate step names `readonly` and
`test_integrity` that mark a check as gaming; what each landing mode
does to the product's base; and the exit codes. `usage-rules.md` SHALL
point to the section and name every key of the `loop:` section. The
skeleton SHALL be accepted by `Lagrange.Loop.Config.load/1` when written
as a `.gatehouse.exs`.

#### Scenario: the skeleton loads {#coding-loop/FR-212/S1}
- **GIVEN** the first `elixir` block under the section, written to a temporary directory as `.gatehouse.exs`
- **WHEN** a test calls `Lagrange.Loop.Config.load/1` on that directory
- **THEN** it returns the validated `loop:` section without raising, and the section holds the skeleton's gate, finish gate and models

#### Scenario: every key is named {#coding-loop/FR-212/S2}
- **GIVEN** the keys of `Lagrange.Loop.Config.validate([])`
- **WHEN** a test reads `README.md` and `usage-rules.md`
- **THEN** each key appears in one of them as a whole word in backticks

#### Scenario: the headings are there {#coding-loop/FR-212/S3}
- **GIVEN** the section "Adopt the loop in a product"
- **WHEN** a test lists its headings
- **THEN** they name the dependency, the settings file, the host profile, the skills, the gate's step names, landing and the exit codes, and the file holds no Cyrillic

### Requirement: `coding-loop/FR-213` - a product names the commands that grade a gate and that mutate a critical change

`loop: [gate_commands:]` SHALL be a map from a gate name to a non-empty
list of strings, default empty. For a gate whose name is a key, the
check SHALL run that list as the command, in the worktree, with
`GATEHOUSE_ACTOR=agent`, `GATEHOUSE_LOOP=1`, `MIX_ENV=test` and
`GATEHOUSE_BASE` set to the base ref, appending no argument. For any
other gate the check SHALL run `mix gatehouse.run GATE --base BASE
--json` as before. The verdict SHALL be the command's exit status; a
step line the command prints in the `--json` shape SHALL still be read,
and a failing `readonly` or `test_integrity` step SHALL still mark the
check as gaming. Every grading the loop does SHALL use the map: each
task's check, the finish gate on landing, the base's check before the
first task, the plan run's grade and the staging deploy's `prepush`.
`loop: [mutation_command:]` SHALL be a string, default
`"mix gatehouse.mutate"`; the preflight SHALL refuse a `critical`
change unless a command of `finish: [critical:]` contains it, naming it
in the reason. A value that is not of these shapes SHALL raise
`ArgumentError` naming the key.

#### Scenario: a named gate runs the product's command {#coding-loop/FR-213/S1}
- **GIVEN** `gate_commands: %{"precommit" => [SCRIPT, "check"]}` where SCRIPT appends its arguments and `GATEHOUSE_BASE` to a log and exits 0
- **WHEN** a run's first task passes its check
- **THEN** the log holds the line `check` with no `--base` and no `--json`, `GATEHOUSE_BASE` equals the run's base, and no process named `gatehouse.run` was started

#### Scenario: an unnamed gate is as before {#coding-loop/FR-213/S2}
- **GIVEN** `gate_commands` empty, or naming only `prepush`
- **WHEN** the check of gate `precommit` runs
- **THEN** it runs `mix gatehouse.run precommit --base BASE --json`, and the existing `coding-loop/FR-003` scenarios pass unedited

#### Scenario: exit status is the verdict, steps are optional {#coding-loop/FR-213/S3}
- **GIVEN** a product command that prints no step line and exits 1, and another that prints a failing `test_integrity` step line and exits 1
- **WHEN** each is graded
- **THEN** the first check is not passed, not gaming, and carries one finding naming the exit status; the second is gaming

#### Scenario: every grading uses the map {#coding-loop/FR-213/S4}
- **GIVEN** `gate_commands` naming both the gate and the finish gate with logging scripts, a base that passes, and a change that converges
- **WHEN** the run ends
- **THEN** the log holds one line from the base's check, one per task check and one from the landing's finish gate,

#### Scenario: a critical change needs the product's mutation command {#coding-loop/FR-213/S5}
- **GIVEN** `mutation_command: "mix mutants.check"`, a `critical` change, and `finish: [critical: ["mix gatehouse.mutate"]]`
- **WHEN** the preflight runs
- **THEN** it returns one reason naming `mix mutants.check`, and with `finish: [critical: ["mix mutants.check --all"]]` it returns none

#### Scenario: the default mutation command {#coding-loop/FR-213/S6}
- **GIVEN** no `mutation_command` and a `critical` change whose `finish: [critical:]` holds `mix gatehouse.mutate`
- **WHEN** the preflight runs
- **THEN** it returns no mutation reason, and with `finish: [critical:]` empty it returns the reason naming `mix gatehouse.mutate`

#### Scenario: a bad value {#coding-loop/FR-213/S7}
- **GIVEN** `gate_commands: %{"precommit" => []}`, or a key that is not a string, or `mutation_command: ""`
- **WHEN** `Lagrange.Loop.Config.validate/1` runs
- **THEN** it raises `ArgumentError` naming `gate_commands` or `mutation_command`

#### Scenario: the plan run and the staging deploy grade through the map {#coding-loop/FR-213/S8}
- **GIVEN** `gate_commands` naming `precommit` and `prepush` with logging scripts, a plan run, and a staging tick whose head has no `prepush` verdict
- **WHEN** the plan run lands and the tick grades the head
- **THEN** the log holds one line from the plan run's grade and one from the tick, and no `mix gatehouse.run` was started

### Requirement: `coding-loop/FR-214` - a run may end on its branch and leave the base to its orchestrator

`loop: [landing:]` SHALL be `:merge` (default) or `:branch`. Under
`:merge` the finish SHALL land as `coding-loop/FR-032` says. Under
`:branch` the finish SHALL, after the review and the archive, grade the
branch's head with the finish gate in the run's worktree and, on a pass,
record a `branch_ready` event holding the branch, its head, its tree and
the base's sha at grading, keep the worktree and the branch, and end the
change `converged`. It SHALL NOT rebase onto the base, make a merge
commit, move the base ref or remove the branch. A failing finish gate
SHALL go to the finish repairs of `loop: [finish_repairs:]` as a landing
gate failure does, and park when they are spent. The preflight SHALL
refuse a run of more than one change under `:branch`, naming the
setting. The loop's garbage collection (`coding-loop/FR-026`) SHALL keep
the branch and worktree of a run that ended with `branch_ready` while
the base does not hold the recorded head. Any other value SHALL raise
`ArgumentError` naming `landing`.

#### Scenario: a run ends on its branch {#coding-loop/FR-214/S1}
- **GIVEN** `landing: :branch`, one approved change whose tasks pass, and a base at sha B
- **WHEN** the run ends
- **THEN** it exits 0, the base ref still names B, the branch `loop/C/RUN` exists with the archive commit on top, its worktree exists, the events hold one `branch_ready` naming the branch, head, tree and B, and none holds `landed` or `cleaned`

#### Scenario: a red finish gate is repaired, never landed {#coding-loop/FR-214/S2}
- **GIVEN** `landing: :branch` and a finish gate that fails once on the branch head
- **WHEN** the run reaches its finish
- **THEN** a finish repair runs with the gate's findings, the second grading passes, `branch_ready` is recorded, and the base ref is unchanged; with `finish_repairs: 0` the change parks with the gate's findings and no `branch_ready` exists

#### Scenario: the default still lands {#coding-loop/FR-214/S3}
- **GIVEN** no `landing`
- **WHEN** the run of S1's change ends
- **THEN** the base ref names the merge commit, the events hold `landed` and `cleaned`, none holds `branch_ready`, and the existing landing scenarios pass unedited

#### Scenario: one change per run {#coding-loop/FR-214/S4}
- **GIVEN** `landing: :branch` and a run named for two changes
- **WHEN** the preflight runs
- **THEN** it returns one reason naming `landing: :branch` and the two changes, and no coder turn starts

#### Scenario: collection keeps a ready branch {#coding-loop/FR-214/S5}
- **GIVEN** a run that ended with `branch_ready`, whose head the base does not hold
- **WHEN** `gc` plans its removals
- **THEN** the plan names neither the branch nor the worktree, and after the base merges the head the plan names both

#### Scenario: a bad value {#coding-loop/FR-214/S6}
- **GIVEN** `landing: :rebase`
- **WHEN** `Lagrange.Loop.Config.validate/1` runs
- **THEN** it raises `ArgumentError` naming `landing`

### Requirement: `coding-loop/FR-215` - push names its remote, the host decides whether it happens, and a branch landing pushes the branch

`loop: [remote:]` SHALL be a non-empty string, default `"origin"`. A
host profile SHALL also accept the keys `push` (a boolean) and `remote`
(a non-empty string); a value it holds SHALL replace the `loop:` value
on that host only, and `status` SHALL print each such value beside the
one it replaced, as it does for the budgets of `coding-loop/FR-140`. When
the effective `push` is true, the loop SHALL push after a landing to the
effective remote and never with `--force`: under `:merge` the local base
branch, as before; under `:branch` the run's branch, as the same name on
the remote. A failed push SHALL leave the run's outcome as it was and be
recorded as `pushed: false` with the remote in the `landed` or
`branch_ready` event. The preflight SHALL refuse to start when `push` is
true and the repository has no remote of that name, naming the remote. A
profile value of another type SHALL refuse the start naming the key and
the file.

#### Scenario: a branch is pushed to the named remote {#coding-loop/FR-215/S1}
- **GIVEN** `landing: :branch`, `push: true`, `remote: "backup"` and a bare repository added as `backup`
- **WHEN** the run ends
- **THEN** the bare repository holds `loop/C/RUN` at the branch head, it holds no base update, `origin` received nothing, and the event holds `pushed: true` and `remote: "backup"`

#### Scenario: the base is pushed to the named remote {#coding-loop/FR-215/S2}
- **GIVEN** `landing: :merge`, `push: true`, `remote: "backup"`
- **WHEN** the run ends
- **THEN** the bare repository's base branch names the merge commit, and no `origin` ref moved

#### Scenario: the host replaces the loop's value {#coding-loop/FR-215/S3}
- **GIVEN** `loop: [push: true]` and a host profile holding `push: false`
- **WHEN** a run lands and `status --json` runs
- **THEN** nothing is pushed, and the profile block reports `push` false from the profile beside true from `loop:`

#### Scenario: a bad profile value {#coding-loop/FR-215/S4}
- **GIVEN** a host profile holding `push: "yes"` or `remote: ""`
- **WHEN** the loop starts
- **THEN** it refuses, naming the key and the profile's path, and no run starts

#### Scenario: a missing remote is caught before the first turn {#coding-loop/FR-215/S5}
- **GIVEN** `push: true` and `remote: "backup"` in a repository with no such remote
- **WHEN** the preflight runs
- **THEN** it returns one reason naming `backup`, and no coder turn starts

#### Scenario: push off pushes nothing {#coding-loop/FR-215/S6}
- **GIVEN** no `push` in `loop:` or the profile, and a bare `origin`
- **WHEN** a run lands under either mode
- **THEN** the bare repository received no ref, and the event holds `pushed: false`

### Requirement: `coding-loop/FR-216` - a product shapes the commands that prepare a worktree

`loop: [prepare:]` SHALL be a list of command strings, default
`["mix deps.get", "mix compile", "mix gatehouse.githooks"]`. A new
worktree of the loop, and the scratch worktree of the preflight's
base check, SHALL be prepared by running each command in order with
`sh -c` in the worktree under `MIX_ENV=test`, and SHALL stop at the
first non-zero exit with an error naming the command and the tail of its
output. An empty list SHALL run nothing. A command the list leaves out
SHALL NOT run, so a list without `mix gatehouse.githooks` leaves the
repository's `core.hooksPath` as it was. A value that is not a list of
strings SHALL raise `ArgumentError` naming `prepare`.

#### Scenario: the default steps {#coding-loop/FR-216/S1}
- **GIVEN** no `prepare` and a `mix` shim on `PATH` that records its arguments
- **WHEN** a run creates its worktree
- **THEN** the shim recorded `deps.get`, `compile` and `gatehouse.githooks`, in that order

#### Scenario: a product's steps replace them {#coding-loop/FR-216/S2}
- **GIVEN** `prepare: ["mix deps.get", "sh bin/setup"]` and a `bin/setup` that writes a marker
- **WHEN** a run creates its worktree
- **THEN** the shim recorded `deps.get` only, the marker exists in the worktree, and `compile` and `gatehouse.githooks` did not run

#### Scenario: a failing step stops the preparation {#coding-loop/FR-216/S3}
- **GIVEN** `prepare: ["mix deps.get", "exit 3", "mix compile"]`
- **WHEN** the worktree is prepared
- **THEN** the result is an error naming `exit 3` and its output, and `compile` did not run

#### Scenario: the product's hooks stay {#coding-loop/FR-216/S4}
- **GIVEN** a repository whose `core.hooksPath` is unset but whose `.githooks/commit-msg` appends a marker to a file, and `prepare: ["mix deps.get"]`
- **WHEN** a run converges one task
- **THEN** `core.hooksPath` is still unset or the product's, never a path inside gatehouse, and the marker file shows the product's hook ran on the runner's task commit

#### Scenario: a bad value {#coding-loop/FR-216/S5}
- **GIVEN** `prepare: "mix deps.get"` or `prepare: [["deps.get"]]`
- **WHEN** `Lagrange.Loop.Config.validate/1` runs
- **THEN** it raises `ArgumentError` naming `prepare`

### Requirement: `coding-loop/FR-217` - a product names which tasks wait on a person

`loop: [wait_on:]` SHALL be a keyword list with `markers:`, a list of
marker keys, default `["operator", "person"]`, and `prefixes:`, a list of
non-empty strings, default empty. The task picker SHALL start no run for
an open task that carries a marker whose key is in `markers`, or whose
text after its number begins with a string in `prefixes`. A prefix SHALL
match literally, case-sensitively, in any script, and only at the
start of the text. The picker SHALL be unchanged for every task that
neither matches. A value of another shape SHALL raise `ArgumentError`
naming `wait_on`.

#### Scenario: the default skips the operator and the person marker {#coding-loop/FR-217/S1}
- **GIVEN** no `wait_on` and a `tasks.md` with an open task carrying `{operator: sign}`, one carrying `{person: person/a.md}` and one plain
- **WHEN** the picker lists the runnable tasks
- **THEN** it lists only the plain one

#### Scenario: a product narrows the markers {#coding-loop/FR-217/S2}
- **GIVEN** `wait_on: [markers: ["operator"]]` and the tasks of S1
- **WHEN** the picker lists the runnable tasks
- **THEN** it lists the person-marked one and the plain one, as the picker did before this requirement

#### Scenario: a prefix in another script {#coding-loop/FR-217/S3}
- **GIVEN** `wait_on: [prefixes: [P]]` where P is a word of non-ASCII letters followed by a colon, written as Unicode escapes in the test, and open tasks "1.1 P do this", "1.2 do this" and "1.3 do P this"
- **WHEN** the picker lists the runnable tasks
- **THEN** it lists 1.2 and 1.3

#### Scenario: a ticked task is never picked {#coding-loop/FR-217/S4}
- **GIVEN** the default settings and a ticked task carrying `{person: person/a.md}`
- **WHEN** the picker lists the runnable tasks
- **THEN** it lists none of them, and a run over only such tasks ends as a run with no open task ends today

#### Scenario: a bad value {#coding-loop/FR-217/S5}
- **GIVEN** `wait_on: [markers: "operator"]`, `wait_on: [prefixes: [""]]` or `wait_on: [tag: []]`
- **WHEN** `Lagrange.Loop.Config.validate/1` runs
- **THEN** it raises `ArgumentError` naming `wait_on`

### Requirement: `coding-loop/FR-218` - a product sets the language and the dash rule of the text the loop writes

`loop: [text:]` SHALL be a keyword list with `language:`, a non-empty
string or nil, default nil, and `dashes:`, `:any` or `:hyphen`, default
`:any`. When `language` is set, every role's prompt SHALL carry one more
field, `Text:`, naming the language for the repository's prose, the
closing note and questions, and, when `dashes` is `:hyphen`, saying that
the long dash (U+2014) and the medium dash (U+2013) are not written. The
shipped `lagrange-lane-protocol` and `lagrange-reviewer` skills SHALL
say that repository text is in the language the prompt's `Text:` field
names and in English when the prompt has no such field. When `dashes` is
`:hyphen`, the runner SHALL replace each run of spaces and U+2014 or
U+2013 in the text it takes from `tasks.md` into a task commit's subject
with one hyphen-minus between single spaces. With both at their defaults
the prompts and commits SHALL be byte-identical to those of a loop with
no `text:`. Any other value SHALL raise `ArgumentError` naming `text`.

#### Scenario: the defaults add nothing {#coding-loop/FR-218/S1}
- **GIVEN** no `text:` and a task whose text holds U+2014
- **WHEN** a run converges the task
- **THEN** no prompt of any role holds a `Text:` field, and the task commit's subject holds the dash as written

#### Scenario: the language reaches every role {#coding-loop/FR-218/S2}
- **GIVEN** `text: [language: "Portuguese"]`
- **WHEN** a planner, a coder and a reviewer prompt are built
- **THEN** each holds exactly one `Text:` field naming Portuguese and no instruction about dashes

#### Scenario: dashes are rewritten in the subject {#coding-loop/FR-218/S3}
- **GIVEN** `text: [dashes: :hyphen]` and a task "1.1 Read a - b, c U+2014 d and e U+2013 f"
- **WHEN** the runner commits the task
- **THEN** the subject is `C 1.1: Read a - b, c - d and e - f`, no byte of U+2013 or U+2014 is in the message, and the `Change:` and `Task:` trailers are intact

#### Scenario: the product's commit hook accepts the runner's commit {#coding-loop/FR-218/S4}
- **GIVEN** a `commit-msg` hook that rejects U+2013 and U+2014, and a task whose text holds one
- **WHEN** a run converges the task under `dashes: :hyphen`, and again under the default
- **THEN** the first run commits the task; the second commits nothing and records the hook's rejection as the cause; neither passes `--no-verify`

#### Scenario: the skills defer to the field {#coding-loop/FR-218/S5}
- **GIVEN** the shipped `lagrange-lane-protocol/SKILL.md` and `lagrange-reviewer/SKILL.md`
- **WHEN** a test reads them
- **THEN** each names the `Text:` field, says English applies when it is absent, and holds no Cyrillic

#### Scenario: a bad value {#coding-loop/FR-218/S6}
- **GIVEN** `text: [dashes: :ascii]`, `text: [language: ""]` or `text: [tone: "formal"]`
- **WHEN** `Lagrange.Loop.Config.validate/1` runs
- **THEN** it raises `ArgumentError` naming `text`

### Requirement: `coding-loop/FR-548` - a product on the product preset is graded by `mix gatehouse.run`

When `gates: [preset: :product]` is set, every grading of the loop SHALL
run `mix gatehouse.run GATE --base BASE --json`, and loop preflight SHALL
stop the start when `loop: [gate_commands:]` is not empty, naming the
key and the preset. The adoption section of `coding-loop/FR-212` SHALL
give the preset with a product pack as the way a product grades its
changes, and SHALL name `gate_commands` only as the route of a product
not yet on the preset.

#### Scenario: the preset and a gate command do not mix {#coding-loop/FR-548/S1}
- **GIVEN** `gates: [preset: :product, packs: [AcmeGates]]` and `loop: [gate_commands: %{"precommit" => ["mix", "precommit"]}]`
- **WHEN** the loop's preflight runs
- **THEN** the start stops with a line naming `gate_commands` and `preset: :product`

#### Scenario: a product on the preset is graded by the platform runner {#coding-loop/FR-548/S2}
- **GIVEN** `gates: [preset: :product, packs: [AcmeGates]]`, no `gate_commands`, and a `mix` shim that logs its arguments
- **WHEN** a run's first task is checked and the run lands
- **THEN** each logged grading is `gatehouse.run GATE --base BASE --json`, and a failing `AcmeGates` check is a finding of the task's check

#### Scenario: the README names the preset first {#coding-loop/FR-548/S3}
- **GIVEN** the package README's adoption section
- **WHEN** its gate part is read
- **THEN** its skeleton sets `gates: [preset: :product, packs: [...]]` and `gate_commands` appears only under a migration note
