# mutation-testing Specification

## Purpose
Mutation runs: when they run, their scope and operators, and how survivors are reported.

## Requirements

### Requirement: `verification/FR-021` — the scope is the changed functions unless one is named

With no scope option, `mix mutate` SHALL mutate exactly the `def` and
`defp` functions whose lines differ between a base ref (`--base`, default
`main`) and the working tree, uncommitted edits included. `--module`,
`--file` and `--function Mod.fun/arity` SHALL each add every function of
the named scope, whatever the diff says, and SHALL be repeatable. A scope
with no function SHALL produce no mutant and report that nothing was in
scope.

#### Scenario: only a changed function is mutated {#verification/FR-021/S1}
- **WHEN** one function of a module is edited in the working tree and the task runs against `HEAD`
- **THEN** every mutant belongs to that function, and none to the module's other functions

#### Scenario: a named scope is mutated whole {#verification/FR-021/S2}
- **WHEN** the task runs with a function, a module or a file named
- **THEN** its mutants cover that function, every function of that module, or every function in that file, and nothing else

#### Scenario: no change, no mutant {#verification/FR-021/S3}
- **WHEN** the working tree does not differ from the base
- **THEN** the task plans no mutant

### Requirement: `verification/FR-022` — the operators

Each mutant SHALL change exactly one syntax node in one clause's guard or
body (never its argument patterns), by one
of these operators: `comparison` (`<` and `<=`, `>` and `>=`, `==` and
`!=`, `===` and `!==` swapped), `arithmetic` (`+` and `-`, `*` and `/` swapped),
`boolean` (`true`/`false`, `and`/`or`, `&&`/`||` swapped, `not` dropped),
`guard` (a clause's `when` removed), `default_return` (the clause body
replaced by `nil`), `pipe_stage` (one stage of a pipe dropped), `tag_swap`
(`:ok` and `:error` swapped as a tuple's first element), `literal` (an
integer `n` to `n + 1`, a non-empty string to `""`) and `branch` (an
`if`'s or `unless`'s arms swapped). Each mutant SHALL carry a stable id,
its file, line, module, function and arity, operator, and the code of the
node before and after.

#### Scenario: each operator mutates its construct {#verification/FR-022/S1}
- **WHEN** a module has one function per construct (a comparison, arithmetic, a boolean, a guard, an `{:ok, _}` tuple, a two-stage pipe, an integer literal and an `if`)
- **THEN** each function has a mutant of its construct's operator, and each has a `default_return` mutant

#### Scenario: a mutant names its place and its edit {#verification/FR-022/S2}
- **WHEN** a module's mutants are planned
- **THEN** each has a unique id, a line inside its function, and a before and an after that differ; the tag swap's line is the clause's line, and a pipe's two stage drops each keep the other stage

### Requirement: `verification/FR-023` — each mutant runs against the tests that load it

For each mutated file, the task SHALL select the test files whose closure
holds that file (`testing/FR-001`), and SHALL run them once unmutated
before any mutant. A file whose unmutated run fails SHALL have its mutants
reported as not run, with the failing run named. Each mutant SHALL then
run those test files with the mutant loaded in place of the original, in
its own test process, under a timeout (default: ten times the unmutated
run's wall time, at least 30 seconds). Mutants SHALL run side by side, up
to a job count (`--jobs`). Each mutant's outcome SHALL be one of:
`killed` (a test failed, naming the first failing test's file, line and
name), `timeout` (stopped at the timeout), `survived` (every test passed),
`uncovered` (no test file loads the file, so nothing ran) or `invalid`
(the mutant does not compile).

#### Scenario: a tested comparison's mutant is killed {#verification/FR-023/S1}
- **WHEN** a function `age >= 18` is tested at 18 and at 17, and its comparison is flipped to `>`
- **THEN** the mutant is `killed`, its tests are the one test file that loads the module, and the killing test is named by file, line and name

#### Scenario: a mutant that never finishes is stopped {#verification/FR-023/S2}
- **WHEN** a mutant turns a countdown's `n - 1` into `n + 1`, and the timeout is five seconds
- **THEN** that mutant is `timeout`, and the run finishes

#### Scenario: a module no test loads runs nothing {#verification/FR-023/S3}
- **WHEN** no test file's closure holds the mutated file
- **THEN** every mutant of that file is `uncovered`, with no test file selected

### Requirement: `verification/FR-024` — survivors are reported where they are

The task SHALL print every `survived` and `uncovered` mutant on one line
naming `file:line`, the operator, the code before and after, and
`Module.function/arity`, followed by the counts of each outcome. The
same line SHALL be what a record or a new task quotes.

#### Scenario: an untested branch's mutant survives and is located {#verification/FR-024/S1}
- **WHEN** `if n > 100` is tested only with a small number and its comparison is mutated
- **THEN** the mutant `survived`, names no killing test, is among the survivors, and its line names the file and line, `comparison` and `Demo.Limits.label/1`

### Requirement: `verification/FR-025` — a killed mutant is recorded under its task

`mix mutate --record <change>/<task>` SHALL write, under task `<task>` of
`openspec/changes/<change>/tasks.md`, the two-line record that
the record gate of the project running `mix mutate` reads (Axonn's
`mix mutants.check`): `Fault-injection: <file> -- <the mutant>` and
`Caught-by: <test file>:<line> -- <test name>`, taken from a `killed`
mutant of the run (the first by file and line, or the one `--mutant <id>`
names). A task that already has a record SHALL have it replaced, and no
other line of the file SHALL change. A `survived`, `uncovered`, `invalid`
or `timeout` mutant SHALL NOT be written as caught, and an unknown task
SHALL leave the file unchanged; both SHALL say why.

#### Scenario: the record passes the record gate {#verification/FR-025/S1}
- **WHEN** a ticked task with no record is recorded from a killed mutant
- **THEN** that record gate's parser finds nothing wrong with that task, and the record names the mutated file and the killing test's file and line

#### Scenario: recording again replaces {#verification/FR-025/S2}
- **WHEN** the same task is recorded twice
- **THEN** it holds one `Fault-injection:` and one `Caught-by:` line, and every other task is unchanged

#### Scenario: a survivor is never recorded as caught {#verification/FR-025/S3}
- **WHEN** a record is asked from a survivor, or for a task the file does not hold
- **THEN** the file is unchanged and the task says why

### Requirement: `verification/FR-026` — a survivor is accepted with a reason or becomes a task

`mix mutate --accept <mutant-id> --reason <text> --record <change>/<task>`
SHALL write, under that task, `Survivor-accepted: <file>:<line> -- <the
mutant> -- <reason>`. An empty or blank reason SHALL write nothing. The
line SHALL NOT count as a fault-injection record and SHALL NOT change what
the record gate (Axonn's `mix mutants.check`) reports. `mix mutate --to-task <change> --mutant <id>`
SHALL append an open task to that change's `tasks.md`, under a
`Survivors` section created if absent, naming the survivor's line.

#### Scenario: acceptance needs a reason {#verification/FR-026/S1}
- **WHEN** a survivor is accepted under a task, first with a blank reason and then with one
- **THEN** the blank one writes nothing; the second writes one line naming the file and line, the operator and the reason, and the record gate's findings are unchanged

#### Scenario: a survivor becomes an open task {#verification/FR-026/S2}
- **WHEN** a survivor is turned into a task
- **THEN** the file gains one open task naming the survivor's file, line and operator, and the record gate finds nothing wrong with it

### Requirement: `verification/FR-027` — a mutation score report on demand

`mix mutate --report [path]` SHALL write a JSON file (default
`_build/mutation/report.json`) holding, for each mutated module, the count
of each outcome and its score: `killed` plus `timeout`, over `killed`,
`timeout`, `survived` and `uncovered`; `invalid` is not scored. Without
`--report` no report file SHALL be written. No gate SHALL read the report.

#### Scenario: the report scores each module {#verification/FR-027/S1}
- **WHEN** a file's functions are mutated with a report asked for
- **THEN** the report's row for the module holds each outcome's count as the run found it and the score computed from them

#### Scenario: no report unless asked {#verification/FR-027/S2}
- **WHEN** the task runs without `--report`, then with `--report` and no path
- **THEN** the first writes no report, and the second writes the default file

### Requirement: `verification/FR-028` — the source tree is never written

A run SHALL NOT write, rename or delete any tracked or untracked source
file, including when it is interrupted. Mutated source SHALL exist only
in the run's temporary directory, and the working tree's `git status`
SHALL be the same before and after a run.

#### Scenario: a run leaves the tree as it was {#verification/FR-028/S1}
- **WHEN** a run kills at least one mutant of a file
- **THEN** the file's bytes and `git status --porcelain` are the same as before the run
