# verification Specification

## Purpose
How the platform checks that its code does what its specs say and that
its tests catch real faults: contracts, examples and injected faults.

## Requirements

### Requirement: `verification/FR-044` — one precommit run reports every failure

`mix precommit` SHALL run every step of the `precommit` gate list, in
order, and SHALL report every failing step in one run. A step SHALL be
skipped only when a step it declares as its prerequisite failed, and the
report SHALL name the skipped step and that prerequisite. The run SHALL
end with a table of every step with its result and wall-clock seconds, and
SHALL exit non-zero when any step failed or was skipped.

#### Scenario: two independent failures in one run {#verification/FR-044/S1}
- **WHEN** a diff breaks both the studio-surface ceiling and the gettext extraction
- **THEN** one `mix precommit` run reports both failures and exits non-zero

#### Scenario: a failed prerequisite skips its dependents {#verification/FR-044/S2}
- **WHEN** `compile --warnings-as-errors` fails
- **THEN** every step that declares compile as a prerequisite is reported as skipped, naming compile

### Requirement: `verification/FR-045` — every gate failure names its fix

Every failure reported by a `precommit` or `openspec.check` step SHALL
carry a fix: a command that, run from the repository root, removes the
failure, or, when no command can, the file and line to edit and what to
put there. A step whose failure carries no fix SHALL fail `mix gates.check`.
`mix fix` SHALL run every fix that is a command and needs no judgment, and
SHALL NOT raise any ceiling or baseline value.

#### Scenario: a ceiling breach names its fix {#verification/FR-045/S1}
- **WHEN** a studio component grows past its ceiling row
- **THEN** the failure names the file, the measured and allowed values, and the fix

#### Scenario: a fixless step fails the gate check {#verification/FR-045/S2}
- **WHEN** a gate step is added whose failure returns no fix
- **THEN** `mix gates.check` fails and names the step

#### Scenario: mix fix never raises a ceiling {#verification/FR-045/S3}
- **WHEN** `mix fix` runs on a tree where one file exceeds its ceiling and gettext is stale
- **THEN** the gettext catalogue is extracted and the ceiling file is unchanged

### Requirement: `verification/FR-046` — the gate table in the docs is the aliases

`docs/agents/gates.md` SHALL hold a generated table of every step of the
`precommit` and `prepush` aliases and of `openspec.check`: its name,
whether it is scoped to the diff, its prerequisite and its fix. `mix
gates.check` SHALL fail when the table differs from what the aliases
produce. The `axonn_web` test prestep SHALL rebuild assets only when an
asset profile it builds is stale.

#### Scenario: an added step without a table row fails {#verification/FR-046/S1}
- **WHEN** a step is added to the `precommit` alias and the docs are not regenerated
- **THEN** `mix gates.check` fails and names the step

#### Scenario: stale admin assets do not rebuild web assets {#verification/FR-046/S2}
- **WHEN** the admin esbuild outputs are missing and the web outputs are current
- **THEN** a one-module `axonn_web` test run builds no assets

### Requirement: `verification/FR-047` — a context's brief is printed from its declarations

`mix axonn.context.brief <Context>` SHALL print, for a context declared in
`ops/contexts.exs`: its layer, rank and allowed callees; its exports; its
Ash domains and each domain's resources and their action names; every
requirement id whose spec text names one of its modules; a test command
that runs the tests under its paths; and every gate step whose scope
covers its paths, with that step's fix. Every fact SHALL be read from a
declaration, a spec or the gate list at run time; the task SHALL write no
file. An unknown context SHALL print the declared context names and exit
non-zero.

#### Scenario: a brief lists the context's resources and gates {#verification/FR-047/S1}
- **WHEN** `mix axonn.context.brief Axonn.Webhooks` runs
- **THEN** it prints the context's layer and rank, each of its resources with its actions, and the gate steps whose scope covers `apps/axonn/lib/axonn/webhooks`

#### Scenario: a new resource appears with no doc edit {#verification/FR-047/S2}
- **WHEN** a resource is added to a context's domain and nothing else changes
- **THEN** the next brief for that context lists it

#### Scenario: an unknown context lists the known ones {#verification/FR-047/S3}
- **WHEN** the task is run with a name `ops/contexts.exs` does not declare
- **THEN** it prints the declared names and exits non-zero

### Requirement: `verification/FR-048` — every documented rule names its check or says it has none

Every paragraph in `CLAUDE.md` and `docs/agents/*.md` that states a rule
SHALL end with `(check: <ref>)`, where `<ref>` is a gate step name or a
tracked test path, or with `(unenforced)`. `mix openspec.check` SHALL fail
on a rule paragraph with neither, on a `<ref>` that resolves to no step
and no file, and on more `(unenforced)` tags than
`docs/agents/unenforced-rules.ceiling` allows.

#### Scenario: an uncited rule fails {#verification/FR-048/S1}
- **WHEN** a paragraph saying a thing must never be done is added to `docs/agents/conventions.md` with no citation or tag
- **THEN** `mix openspec.check` fails and names the file and line

#### Scenario: a dangling citation fails {#verification/FR-048/S2}
- **WHEN** a paragraph cites `(check: lint.nothing)` and no such step or file exists
- **THEN** `mix openspec.check` fails and names the citation

#### Scenario: the unenforced count only falls {#verification/FR-048/S3}
- **WHEN** an `(unenforced)` tag is added and the count exceeds the ceiling
- **THEN** `mix openspec.check` fails and names the ceiling file

### Requirement: `verification/FR-055` — a generated skill that lags its usage rules fails the gate

`precommit` SHALL run `mix usage_rules.sync --check` whenever the diff
touches a path that can change a skill `usage_rules.sync` generates: the
root `mix.exs` or `mix.lock`, a `packages/*/usage-rules.md`, a file under
`packages/*/usage-rules/`, a mix task under `packages/*/lib/mix/tasks/`,
or a file under `.claude/skills/`. `prepush` SHALL run it on every push.
The step SHALL fail when the sync would change any file, and its fix
SHALL be `mix usage_rules.sync --yes`, which `mix fix` runs.

#### Scenario: a package rule edited without a resync fails {#verification/FR-055/S1}
- **WHEN** a line is added to `packages/axonn_resource/usage-rules.md` and the skills are not resynced
- **THEN** `precommit` fails on the `usage_rules` step and names `mix usage_rules.sync --yes` as its fix

#### Scenario: an unrelated diff skips the step {#verification/FR-055/S2}
- **WHEN** the diff touches only `apps/axonn/lib/axonn/webhooks/`
- **THEN** the `usage_rules` step reports itself unaffected and does not run

#### Scenario: a hand edit to a managed skill fails {#verification/FR-055/S3}
- **WHEN** a line inside the managed section of `.claude/skills/axonn-framework/SKILL.md` is changed by hand
- **THEN** the `usage_rules` step fails

### Requirement: `verification/FR-056` — the agent docs keep their rule count and stay under their byte ceilings

`docs.rules` SHALL fail when the number of rule blocks `Ops.DocRules`
finds in `CLAUDE.md` and `docs/agents/*.md` differs from the number in
`docs/agents/rules.count`, naming both numbers. It SHALL fail when any of
those files is larger than its row in `docs/agents/bytes.ceiling`, or has
no row, naming the file, its size and its ceiling. `mix docs.rules
--write` SHALL lower a row to the file's size and SHALL never raise one.

#### Scenario: a dropped rule fails until the count changes {#verification/FR-056/S1}
- **WHEN** a rule paragraph is deleted from `docs/agents/testing.md` and `rules.count` is unchanged
- **THEN** `docs.rules` fails and prints the counted and recorded numbers

#### Scenario: a file over its ceiling fails {#verification/FR-056/S2}
- **WHEN** `docs/agents/conventions.md` grows past its row in `bytes.ceiling`
- **THEN** `docs.rules` fails and names the file, its size and its ceiling

#### Scenario: a new file needs a row {#verification/FR-056/S3}
- **WHEN** `docs/agents/new-topic.md` is added with no row in `bytes.ceiling`
- **THEN** `docs.rules` fails and names the file

#### Scenario: write only lowers {#verification/FR-056/S4}
- **WHEN** `mix docs.rules --write` runs with one file shrunk and another grown
- **THEN** the shrunk file's row falls to its size and the grown file's row is unchanged

### Requirement: `verification/FR-057` — Boundary opt-outs only fall

`ops/baselines/boundary_opt_outs.tsv` SHALL hold, per app, the count of
modules declaring `use Boundary` with `check: [in: false` or
`check: [out: false`. `precommit` SHALL fail when an app's count exceeds
its row, naming each opt-out module not present in the last committed
count, and SHALL pass when it is equal or lower. `--write` SHALL only
lower rows; a raise needs a `Ratchet-Raise:` trailer as for every other
baseline. The shell's modules SHALL have no opt-out.

#### Scenario: a new opt-out fails the gate {#verification/FR-057/S1}
- **WHEN** a module under `apps/axonn_web/lib` gains `use Boundary, check: [in: false, out: false]`
- **THEN** `precommit` fails naming the module and the baseline row

#### Scenario: a removed opt-out lowers the row {#verification/FR-057/S2}
- **WHEN** an opt-out is removed and `--write` runs
- **THEN** the app's row falls by one and no row rises

#### Scenario: the shell has none {#verification/FR-057/S3}
- **WHEN** the baseline check reads `apps/axonn_web/lib/axonn_web/shell/`
- **THEN** it finds no opt-out module there

### Requirement: `verification/FR-020` — mutation testing runs only when asked

`mix mutate` SHALL run only when a person or an agent invokes it. No
`precommit`, `prepush`, `verify`, `test.lanes` or `test.affected` step, no
git hook and no CI workflow SHALL invoke it, directly or through a
function it calls. Its results SHALL NOT fail any gate.

#### Scenario: no gate runs the task {#verification/FR-020/S1}
- **WHEN** the repository's gate aliases, the functions they call, its git hooks and its CI workflows are read
- **THEN** a `mutate` alias exists and none of them invokes `mix mutate`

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
`mix mutants.check` reads: `Fault-injection: <file> -- <the mutant>` and
`Caught-by: <test file>:<line> -- <test name>`, taken from a `killed`
mutant of the run (the first by file and line, or the one `--mutant <id>`
names). A task that already has a record SHALL have it replaced, and no
other line of the file SHALL change. A `survived`, `uncovered`, `invalid`
or `timeout` mutant SHALL NOT be written as caught, and an unknown task
SHALL leave the file unchanged; both SHALL say why.

#### Scenario: the record passes the record gate {#verification/FR-025/S1}
- **WHEN** a ticked task with no record is recorded from a killed mutant
- **THEN** `mix mutants.check`'s parser finds nothing wrong with that task, and the record names the mutated file and the killing test's file and line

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
`mix mutants.check` reports. `mix mutate --to-task <change> --mutant <id>`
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

### Requirement: `verification/FR-041` — a file under the cap needs no row

A per-file ceiling SHALL declare an absolute cap for each measured field.
A file whose every measure is at or under the cap SHALL pass with no row
and SHALL NOT have one. A file over a cap SHALL have a row, and SHALL pass
only when each measure is at or under its row. `--write` SHALL lower every
row to the measured value, SHALL delete every row the cap makes needless,
and SHALL NOT raise any value.

#### Scenario: a small file passes without a row {#verification/FR-041/S1}
- **WHEN** a new studio component under every cap is added with no ceiling row
- **THEN** `mix design.lint` passes

#### Scenario: a needless row is deleted by --write {#verification/FR-041/S2}
- **WHEN** a ceiling row exists for a file under every cap and `mix design.lint --write` runs
- **THEN** the row is gone and no other row's value rose

#### Scenario: a large file over its row fails {#verification/FR-041/S3}
- **WHEN** a file over the line cap grows past its row
- **THEN** `mix design.lint` fails and names the file, the row and the measured value

### Requirement: `verification/FR-042` — a raise carries a reason a check reads

A commit that raises a value in any `*.ceiling` file or `ops/baselines/*.tsv`
SHALL carry, for each raised row, either a `Ratchet-Raise: <path> <key> --
<reason>` trailer or an annotation on the row naming an open OpenSpec
change. The `commit-msg` hook SHALL refuse a commit without one, and
`mix openspec.check` SHALL report every raise on the branch since its
merge-base with `main` that has neither.

#### Scenario: an unexplained raise is refused {#verification/FR-042/S1}
- **WHEN** a commit raises one studio-surface row and its message has no trailer
- **THEN** the `commit-msg` hook refuses it and names the row

#### Scenario: a trailer admits the raise {#verification/FR-042/S2}
- **WHEN** the same commit carries `Ratchet-Raise: apps/axonn_web/studio-surface.ceiling <path> -- <reason>`
- **THEN** the hook admits it

#### Scenario: lowering needs nothing {#verification/FR-042/S3}
- **WHEN** a commit only lowers or deletes rows
- **THEN** the hook admits it with no trailer

### Requirement: `verification/FR-043` — a baseline fails only on growth

The domain-graph check SHALL pass when every measured edge count is at or
under its baseline, SHALL print the `--write` command when any count is
under, and SHALL fail only when a count is over its baseline or an edge is
not in it. It SHALL run as a precommit step scoped to `apps/*/lib` and
`packages/*/lib`.

#### Scenario: a removed dependency passes {#verification/FR-043/S1}
- **WHEN** a diff removes the only reference from one context to another
- **THEN** the domain-graph check passes and prints the command that lowers the baseline

#### Scenario: a new dependency fails {#verification/FR-043/S2}
- **WHEN** a diff adds a reference between two contexts that the baseline does not list
- **THEN** the domain-graph check fails at precommit and names the edge

### Requirement: `verification/FR-049` — a gettext catalogue changes only when a message does

The web app's gettext extraction SHALL write file references without line
numbers and SHALL sort messages by msgid. Moving code within a file that
holds a translated string SHALL NOT change any catalogue. The repository
SHALL NOT hold a catalogue for the source locale (`en`); `en` SHALL remain
a locale a user can choose, and a string in it SHALL render as its msgid.

#### Scenario: moving a line changes no catalogue {#verification/FR-049/S1}
- **WHEN** a `gettext` call is moved ten lines down within its file and `mix gettext.extract --merge` runs
- **THEN** no file under `priv/gettext` changes

#### Scenario: two new msgids extract independently {#verification/FR-049/S2}
- **WHEN** two branches each add one different msgid and each runs the extraction
- **THEN** `git merge-file` over their `default.pot` produces no conflict

#### Scenario: the source locale renders its msgid {#verification/FR-049/S3}
- **WHEN** a user whose locale is `en` loads a page
- **THEN** every translated string renders as its msgid and no catalogue under `priv/gettext/en` exists

### Requirement: `verification/FR-050` — a ceiling or baseline merges by row key

Every `*.ceiling` file and every `ops/baselines/*.tsv` SHALL be merged by
the `bookkeeping` merge driver (`ops/scripts/bookkeeping_merge.exs`) as a
map from row key to value. A row changed on
one side only SHALL take that side's value; a row added on one side SHALL
be kept; a row removed on one side and unchanged on the other SHALL be
removed. A row changed on both sides SHALL take the value the file's rule
prescribes: the lower value for a ceiling's numeric fields, and for a
baseline, a conflict. Comment lines changed on both sides SHALL keep both
sides' lines. The merged file SHALL keep the current branch's row order,
sorted by key when both sides are, and SHALL contain no conflict marker
unless a row could not be settled, in which
case that row alone SHALL carry the standard markers and the driver SHALL
exit non-zero.

#### Scenario: two raises of different rows merge cleanly {#verification/FR-050/S1}
- **WHEN** one side raises the row for file A and the other the row for file B in `studio-surface.ceiling`
- **THEN** the merge succeeds and the result holds both raised rows

#### Scenario: both sides change one ceiling row {#verification/FR-050/S2}
- **WHEN** both sides change the same ceiling row to different values
- **THEN** the merge succeeds with the lower value of each field

#### Scenario: both sides change one baseline row {#verification/FR-050/S3}
- **WHEN** both sides change the same `domain_graph.tsv` row to different values
- **THEN** the driver exits non-zero and only that row carries conflict markers

### Requirement: `verification/FR-051` — every clone merges bookkeeping the same way

`.gitattributes` SHALL assign the `bookkeeping` merge driver to every file
`verification/FR-050` names, and `mix setup` SHALL register the driver in
the clone's git config. A file matching those patterns without the
attribute SHALL fail `mix openspec.check`.

#### Scenario: setup registers the driver {#verification/FR-051/S1}
- **WHEN** `mix setup` runs in a fresh worktree
- **THEN** `git config merge.bookkeeping.driver` names `ops/scripts/bookkeeping_merge.exs`

#### Scenario: an unattributed ceiling fails the check {#verification/FR-051/S2}
- **WHEN** a new `*.ceiling` file is added under a path `.gitattributes` does not cover
- **THEN** `mix openspec.check` fails and names the file and the `.gitattributes` line to add

### Requirement: `verification/FR-058` — a platform proposal names its consumers

Every change whose `.openspec.yaml` has `status: draft` SHALL declare a
`level:` of `platform`, `product`, `structure` or `process`. A change at
`level: platform` SHALL have a `## Consumers` section in its
`proposal.md`. The section either lists at least two consumers, the first
naming a path that exists relative to the repository root, and holds a
`Cost:` line and an `Escape hatch:` line; or it reads `one (incubating)`
and neither the proposal nor `tasks.md` names a `packages/<name>/lib`
path. The check reads each change's `proposal.md` beside its
`.openspec.yaml`. `Axonn.OpenspecCheck.Consumers.check/1`
SHALL raise naming every change that fails, and `mix openspec.check`
SHALL run it.

#### Scenario: a draft platform proposal without consumers fails {#verification/FR-058/S1}
- **WHEN** the check reads a draft at `level: platform` whose proposal has no `## Consumers` section, a draft with no `level:`, and a draft at `level: product`
- **THEN** it raises, naming the first two and not the third

#### Scenario: consumers must be two, real and costed {#verification/FR-058/S2}
- **WHEN** the check reads three platform drafts: one naming one consumer, one whose first consumer's path does not exist, and one naming two consumers (the first an existing file) with `Cost:` and `Escape hatch:` lines
- **THEN** it raises naming the first two and not the third

#### Scenario: an incubating proposal stays out of the packages, and approved changes are not read {#verification/FR-058/S3}
- **WHEN** the check reads a platform draft whose section reads `one (incubating)`, an approved change with no `level:`, and a second incubating draft whose `tasks.md` names `packages/axonn_engine/lib/axonn/engine/x.ex`
- **THEN** it raises naming only the third

