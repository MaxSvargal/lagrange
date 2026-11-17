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

`mix gatehouse.brief <Context>` SHALL print, for a context declared in
the contexts file that the `brief:` section of `.gatehouse.exs` names: its
layer, rank and allowed callees; its exports; its Ash domains and each
domain's resources and their action names; every requirement id whose spec
text names one of its modules; a test command that runs the tests under its
paths; and every gate step whose scope covers its paths, with that step's
fix. Every fact SHALL be read from a declaration, a spec or the gate list at
run time; the task SHALL write no file. An unknown context SHALL print the
declared context names and exit non-zero. With `--json` it SHALL print the
same facts as one JSON object.

#### Scenario: a brief lists the context's resources and gates {#verification/FR-047/S1}
- **WHEN** `mix gatehouse.brief Hosting` runs in axonn
- **THEN** it prints the context's layer and rank, each of its resources with its actions, and the gate steps whose scope covers `apps/axonn/lib/axonn/hosting`

#### Scenario: a new resource appears with no doc edit {#verification/FR-047/S2}
- **WHEN** a resource is added to a context's domain and nothing else changes
- **THEN** the next brief for that context lists it

#### Scenario: an unknown context lists the known ones {#verification/FR-047/S3}
- **WHEN** the task is run with a name the contexts file does not declare
- **THEN** it prints the declared names and exits non-zero

#### Scenario: the brief prints as JSON {#verification/FR-047/S4}
- **WHEN** `mix gatehouse.brief Media --json` runs in Reelsberry
- **THEN** it prints one JSON object with the context's layer, exports, domains, requirements, test command and gates

### Requirement: `verification/FR-048` — every documented rule names its check or says it has none

Every paragraph in `CLAUDE.md` and `docs/agents/*.md` that states a rule
SHALL end with `(check: <ref>)`, where `<ref>` is a gate step name or a
tracked test path, or with `(unenforced)`. `mix openspec.check` SHALL fail
on a rule paragraph with neither and on a `<ref>` that resolves to no step
and no file. It SHALL report, without failing, more `(unenforced)` tags
than `docs/agents/unenforced-rules.ceiling` allows.

#### Scenario: an uncited rule fails {#verification/FR-048/S1}
- **WHEN** a paragraph saying a thing must never be done is added to `docs/agents/conventions.md` with no citation or tag
- **THEN** `mix openspec.check` fails and names the file and line

#### Scenario: a dangling citation fails {#verification/FR-048/S2}
- **WHEN** a paragraph cites `(check: lint.nothing)` and no such step or file exists
- **THEN** `mix openspec.check` fails and names the citation

#### Scenario: the unenforced count only falls {#verification/FR-048/S3}
- **WHEN** an `(unenforced)` tag is added and the count exceeds the ceiling
- **THEN** `mix openspec.check` prints a note naming the ceiling file and passes

### Requirement: `verification/FR-055` — a generated skill that lags its usage rules fails the gate

`precommit` SHALL run `mix usage_rules.sync --check` whenever the diff
touches a path that can change a skill `usage_rules.sync` generates: the
root `mix.exs` or `mix.lock`, a `packages/*/usage-rules.md`, a file under
`packages/*/usage-rules/`, a mix task under `packages/*/lib/mix/tasks/`,
or a file under `.claude/skills/`. `prepush` SHALL run it on every push.
The step SHALL fail when the sync would change any file, and its fix
SHALL be `mix usage_rules.sync --yes`, which `mix fix` runs.

#### Scenario: a package rule edited without a resync fails {#verification/FR-055/S1}
- **WHEN** a line is added to `packages/lagrange_resource/usage-rules.md` and the skills are not resynced
- **THEN** `precommit` fails on the `usage_rules` step and names `mix usage_rules.sync --yes` as its fix

#### Scenario: an unrelated diff skips the step {#verification/FR-055/S2}
- **WHEN** the diff touches only `apps/axonn/lib/axonn/webhooks/`
- **THEN** the `usage_rules` step reports itself unaffected and does not run

#### Scenario: a hand edit to a managed skill fails {#verification/FR-055/S3}
- **WHEN** a line inside the managed section of `.claude/skills/lagrange-framework/SKILL.md` is changed by hand
- **THEN** the `usage_rules` step fails

### Requirement: `verification/FR-056` — the agent docs report their rule count and byte size

`docs.rules` SHALL report, without failing, a number of rule blocks
`Gatehouse.DocRules` finds in the docs `.gatehouse.exs` names under
`docs:` (for Axonn, `CLAUDE.md` and `docs/agents/*.md`) that differs from
the number in `docs/agents/rules.count`, naming both numbers. It SHALL
report, without failing, any of those files larger than its row in
`docs/agents/bytes.ceiling` or with no row, naming the file, its size and
its row. `mix docs.rules --write` SHALL lower a row to the file's size.

#### Scenario: a dropped rule is reported {#verification/FR-056/S1}
- **WHEN** a rule paragraph is deleted from `docs/agents/testing.md` and `rules.count` is unchanged
- **THEN** `docs.rules` prints the counted and recorded numbers and passes

#### Scenario: a file over its ceiling is reported {#verification/FR-056/S2}
- **WHEN** `docs/agents/conventions.md` grows past its row in `bytes.ceiling`
- **THEN** `docs.rules` passes and prints the file, its size and its row

#### Scenario: a new file is reported {#verification/FR-056/S3}
- **WHEN** `docs/agents/new-topic.md` is added with no row in `bytes.ceiling`
- **THEN** `docs.rules` passes and prints the file

#### Scenario: write only lowers {#verification/FR-056/S4}
- **WHEN** `mix docs.rules --write` runs with one file shrunk and another grown
- **THEN** the shrunk file's row falls to its size and the grown file's row is unchanged

### Requirement: `verification/FR-057` — Boundary opt-outs past their row are reported

`ops/baselines/boundary_opt_outs.tsv` SHALL hold, per app, the count of
modules declaring `use Boundary` with `check: [in: false` or
`check: [out: false`. `precommit` SHALL print, without failing, an app's
count above its row, naming each opt-out module not present in the last
committed count. `--write` SHALL lower rows. The shell's modules SHALL have
no opt-out.

#### Scenario: a new opt-out is reported {#verification/FR-057/S1}
- **WHEN** a module under `apps/axonn_web/lib` gains `use Boundary, check: [in: false, out: false]`
- **THEN** `precommit` prints the module and the baseline row as a finding and passes

#### Scenario: a removed opt-out lowers the row {#verification/FR-057/S2}
- **WHEN** an opt-out is removed and `--write` runs
- **THEN** the app's row falls by one and no row rises

#### Scenario: the shell has none {#verification/FR-057/S3}
- **WHEN** the baseline check reads `packages/lagrange_web_kit/lib/lagrange_web/shell/`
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

### Requirement: `verification/FR-041` — a file under the cap needs no row

The design gate of a project with a design system (Axonn's `mix design.lint`)
SHALL read a per-file ceiling. That ceiling SHALL declare an absolute cap for each measured field.
A file whose every measure is at or under the cap SHALL pass with no row
and SHALL NOT have one. A file over a cap SHALL have a row; a measure over
its row SHALL be reported (`testing/FR-059`) and SHALL NOT fail the gate.
`--write` SHALL lower every row to the measured value and SHALL delete every
row the cap makes needless.

#### Scenario: a small file passes without a row {#verification/FR-041/S1}
- **WHEN** a new studio component under every cap is added with no ceiling row
- **THEN** the design gate passes

#### Scenario: a needless row is deleted by --write {#verification/FR-041/S2}
- **WHEN** a ceiling row exists for a file under every cap and the design gate runs with `--write`
- **THEN** the row is gone and no other row's value rose

#### Scenario: a large file over its row fails {#verification/FR-041/S3}
- **WHEN** a file over the line cap grows past its row
- **THEN** the design gate prints the file, the row and the measured value as a finding and does not fail on it

### Requirement: `verification/FR-043` — a baseline reports growth

The domain-graph check SHALL print the `--write` command when any count is
under its baseline, SHALL print each count over its baseline or edge not in
it as a reported finding without failing, and SHALL fail on an edge a rule
forbids. It SHALL run as a precommit step scoped to `apps/*/lib` and
`packages/*/lib`.

#### Scenario: a removed dependency passes {#verification/FR-043/S1}
- **WHEN** a diff removes the only reference from one context to another
- **THEN** the domain-graph check passes and prints the command that lowers the baseline

#### Scenario: a new dependency is reported {#verification/FR-043/S2}
- **WHEN** a diff adds a reference between two contexts that the baseline does not list
- **THEN** the domain-graph check names the edge as a reported finding and passes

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

Every `*.ceiling` file, every `ops/baselines/*.tsv` and
`openspec/specs/obligations.lock` SHALL be merged by the `bookkeeping`
merge driver (`ops/scripts/bookkeeping_merge.exs`) as a map from row key to
value. A row changed on
one side only SHALL take that side's value; a row added on one side SHALL
be kept; a row removed on one side and unchanged on the other SHALL be
removed. A row changed on both sides SHALL take the value the file's rule
prescribes:

- for a count (every row of a `:scalar` ceiling, and every row of a `test.ceiling` except `wall`): each numeric field as ours + theirs − base, where base is 0 when the base lacks the row, floored at 0;
- for any other ceiling numeric field: the lower value;
- for a baseline or a lock row: a conflict.

A lock row's key SHALL be its requirement or scenario id. Comment lines
changed on both sides SHALL keep both
sides' lines. The merged file SHALL keep the current branch's row order,
sorted by key when both sides are, and SHALL contain no conflict marker
unless a row could not be settled, in which
case that row alone SHALL carry the standard markers and the driver SHALL
exit non-zero.

#### Scenario: two raises of different rows merge cleanly {#verification/FR-050/S1}
- **WHEN** one side raises the row for file A and the other the row for file B in `studio-surface.ceiling`
- **THEN** the merge succeeds and the result holds both raised rows

#### Scenario: both sides change one ceiling row {#verification/FR-050/S2}
- **WHEN** both sides change the same `studio-surface.ceiling` row to different values
- **THEN** the merge succeeds with the lower value of each field

#### Scenario: both sides change one baseline row {#verification/FR-050/S3}
- **WHEN** both sides change the same `compile_connected.tsv` row to different values
- **THEN** the driver exits non-zero and only that row carries conflict markers

#### Scenario: both sides change one count {#verification/FR-050/S4}
- **WHEN** `test.ceiling` has `hand_written 583` at the base, ours lowers it to `582` and theirs raises it to `584`
- **THEN** the merge succeeds with `hand_written 583`, and a `wall` row changed on both sides takes the lower value

#### Scenario: neighbouring lock rows merge cleanly {#verification/FR-050/S5}
- **WHEN** one side adds `billing/FR-010` with its scenario rows and the other changes the digest of `billing/FR-011` in `obligations.lock`
- **THEN** the merge succeeds holding both, and a digest changed on both sides conflicts alone naming `mix gatehouse.openspec.lock --write`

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
naming a path that exists relative to the repository root or to a
directory `openspec: [consumer_roots:]` names, and holds a `Cost:` line
and an `Escape hatch:` line; or it reads `one (incubating)` and neither
the proposal nor `tasks.md` names a `packages/<name>/lib` path. A
relative consumer root SHALL resolve against the main checkout of the
repository, so a linked worktree resolves it as the main checkout does
wherever the worktree sits. A path whose consumer root is not on disk
SHALL be reported as `not checked: <root>` and SHALL neither pass nor
fail. The check reads each change's `proposal.md` beside its
`.openspec.yaml`. `Gatehouse.OpenSpec.Consumers` SHALL find every change
that fails, and `mix gatehouse.openspec.check` SHALL run it.

#### Scenario: a draft platform proposal without consumers fails {#verification/FR-058/S1}
- **WHEN** the check reads a draft at `level: platform` whose proposal has no `## Consumers` section, a draft with no `level:`, and a draft at `level: product`
- **THEN** it fails, naming the first two and not the third

#### Scenario: consumers must be two, real and costed {#verification/FR-058/S2}
- **WHEN** the check reads three platform drafts: one naming one consumer, one whose first consumer's path does not exist, and one naming two consumers (the first an existing file) with `Cost:` and `Escape hatch:` lines
- **THEN** it fails naming the first two and not the third

#### Scenario: an incubating proposal stays out of the packages, and approved changes are not read {#verification/FR-058/S3}
- **WHEN** the check reads a platform draft whose section reads `one (incubating)`, an approved change with no `level:`, and a second incubating draft whose `tasks.md` names `packages/lagrange_engine/lib/lagrange/engine/x.ex`
- **THEN** it fails naming only the third

#### Scenario: a consumer root that is not checked out {#verification/FR-058/S4}
- **GIVEN** `consumer_roots: ["../shop"]` and no `../shop` directory
- **WHEN** the check reads a platform draft whose first consumer names `apps/shop/lib/shop.ex`, with `Cost:` and `Escape hatch:` lines
- **THEN** it does not fail, and reports `not checked: ../shop` naming the path

### Requirement: `verification/FR-001` — an example lives in a companion module and runs as a test named by its subject key

A declaration's examples SHALL live in a companion module that names the
declaration it is for and is compiled only for tests. Each example SHALL
run as one ordinary test, named and tagged by its subject key: the
declaration's id and the example's name. A companion that names no real
declaration SHALL refuse to compile, naming what it could not find.

#### Scenario: an example runs as a test named by its subject key {#verification/FR-001/S1}
- **WHEN** a companion for an action declares an example
- **THEN** the companion holds one test whose name and `subject` tag are that subject key, and running it exercises the action and passes

#### Scenario: a companion for nothing refuses to compile {#verification/FR-001/S2}
- **WHEN** a companion names an action its resource does not define
- **THEN** the companion refuses to compile, and the message names the action and the resource

### Requirement: `verification/FR-002` — every declared path has an example

A companion SHALL refuse to compile while its declaration has a path no
example exercises. The paths are the declaration's declared outcomes; for
a branch step, each arm and the fallback; for a step with a compensation,
the compensation; and, for an action of a tenant-isolated resource, an
actor of another tenant. The refusal SHALL name each path that has no
example.

#### Scenario: a declared outcome with no example {#verification/FR-002/S1}
- **WHEN** an action declares the outcomes `ok` and `invalid amount`, and its companion has an example only for `ok`
- **THEN** the companion refuses to compile, naming the `invalid amount` outcome

#### Scenario: a branch arm and a compensation with no example {#verification/FR-002/S2}
- **WHEN** a flow's branch step has two arms and its companion exercises one, and a compensable step's companion never exercises its compensation
- **THEN** each companion refuses to compile, naming the missing arm and the compensation respectively

#### Scenario: a tenant-isolated action with no other-tenant example {#verification/FR-002/S3}
- **WHEN** an action of a tenant-isolated resource has examples for every outcome, none runs as an actor of another tenant, and none is a member's `:ok` example an other-tenant example can be derived from
- **THEN** the companion refuses to compile, naming the other-tenant actor

### Requirement: `verification/FR-003` — a declaration with outcomes and no companion is reported

A declaration that declares outcomes and has no companion SHALL be
reported by subject when the suite ends. It SHALL NOT fail a test run,
because a companion missing from a scoped run may exist elsewhere; the
diff-scoped lint is what fails a new declaration without examples.

#### Scenario: an uncovered declaration is listed {#verification/FR-003/S1}
- **WHEN** two actions declare outcomes and only one has a companion
- **THEN** the coverage report lists the other action's subject, and not the covered one

### Requirement: `verification/FR-004` — a violated postcondition fails the test

In test, an `ensures` that does not hold, a step `invariant` that does
not hold after the step, and a step `requires` that does not hold before
it SHALL fail the test that caused it. The failure SHALL name the
subject and the check.

#### Scenario: an example whose action breaks its ensures fails {#verification/FR-004/S1}
- **WHEN** an example runs an action whose result breaks the action's `ensures`
- **THEN** the example's test fails, with a message naming the check and the subject key

### Requirement: `verification/FR-005` — a violated contract in production is recorded and changes nothing

In production, an `ensures`, `invariant` or step `requires` that does not
hold SHALL NOT change the result, the error or the next step of the work
that broke it. It SHALL emit one telemetry event and record one
violation, which names the subject, the check, the tenant when there is
one, and the run when there is one. Operators SHALL be able to read the
violation, and tenants SHALL NOT. Inside a run, the violation SHALL also
be a wall on that run.

#### Scenario: an action breaks its ensures in production {#verification/FR-005/S1}
- **WHEN** an action whose result breaks its `ensures` runs with verification recording
- **THEN** the caller receives the action's own result, unchanged; one violation event carries the subject and the check; and a violation is recorded for that subject

#### Scenario: a flow step breaks its invariant in production {#verification/FR-005/S2}
- **WHEN** a flow step's result breaks the step's `invariant` while verification is recording
- **THEN** the run goes on to its next step and completes, and the run carries a wall of kind `verification` naming the step

### Requirement: `verification/FR-006` — a check that proves nothing is refused

The tautology lint SHALL refuse an `ensures` whose check calls the
subject it checks, and an example whose expected value is computed by
calling its subject. Each refusal SHALL name the check or the example,
and the call.

#### Scenario: an ensures that calls its own action {#verification/FR-006/S1}
- **WHEN** an action's `ensures` names a function that runs that same action
- **THEN** the lint reports the check and the call

#### Scenario: an expected value computed by the subject {#verification/FR-006/S2}
- **WHEN** an example's `expect` calls the action it is an example of
- **THEN** the lint reports the example and the call

### Requirement: `verification/FR-007` — the platform builds the state an example declares

An example SHALL declare its state, and the platform SHALL build it: a
fresh tenant and its scope; an actor of the declared kind; each `given`
record with the parents its relationships require, in that tenant; the
port fakes scripted for that example only; and the clock pinned to the
example's `at` instant. A `setup` escape in the companion SHALL run after
the built state and SHALL be counted.

#### Scenario: a given record is built with its parents in the example's tenant {#verification/FR-007/S1}
- **WHEN** an example declares a custom domain registration by its attributes alone
- **THEN** the built state holds that registration, persisted with those attributes, under an environment and a project that exist, all in the example's tenant

#### Scenario: an example pins the clock {#verification/FR-007/S2}
- **WHEN** an example of a step declares `at` an instant
- **THEN** the step reads that instant as now

#### Scenario: a scripted fake answers only its own example {#verification/FR-007/S3}
- **WHEN** one example scripts the DNS resolver to answer a TXT record and the next example of the same step scripts nothing
- **THEN** the first example's step reads the record, and the second reads no record

### Requirement: `verification/FR-008` — a property draws only inputs the subject accepts

A property SHALL draw the subject's inputs from a generator filtered by
the subject's `requires`, so the subject's body never runs on an input
its precondition rejects. A generator that yields no accepted input SHALL
fail the property, not pass it.

#### Scenario: a property over generated inputs respects requires {#verification/FR-008/S1}
- **WHEN** a property runs a step that requires a positive `n` over generated integers
- **THEN** the step's body runs at least once, and only ever on a positive `n`

### Requirement: `verification/FR-009` — a new or changed declaration has examples or says why not

Before a commit, every new or changed action, flow step or tool SHALL
have at least one example, or declare an `untested` reason. Each reason
SHALL be counted, and the count SHALL NOT exceed the app's ceiling. A
ceiling may fall freely and rises only by an edit someone commits.

#### Scenario: an untested reason passes and is counted {#verification/FR-009/S1}
- **WHEN** a changed action has no examples and declares an `untested` reason
- **THEN** the lint passes that action and counts its reason

#### Scenario: no examples and no reason fails {#verification/FR-009/S2}
- **WHEN** a changed action has no examples and no `untested` reason
- **THEN** the lint fails, naming the action's subject

### Requirement: `verification/FR-010` — two test modules never share a subject key

Every test SHALL have at most one subject key: a declaration id and
example name, or a requirement id and scenario. Tests of one module MAY
share a key; they are that key's cases. Two test modules holding the
same key SHALL fail the trunk gate, naming the key and both modules' tests.
A test with no key SHALL be counted, not failed.

#### Scenario: two tests with one key fail {#verification/FR-010/S1}
- **WHEN** two test modules each tag a test with the same scenario
- **THEN** the overlap check reports that key with both tests

#### Scenario: a test with no key is counted {#verification/FR-010/S2}
- **WHEN** a test module carries no subject key
- **THEN** the overlap check counts it as unkeyed and reports no duplicate for it

### Requirement: `verification/FR-011` — the setup escape is counted

The examples report SHALL count, per run, the examples that use the
`setup` escape, the `untested` reasons, and the examples.

#### Scenario: a setup escape is counted {#verification/FR-011/S1}
- **WHEN** a companion has two examples and one uses `setup`
- **THEN** the report counts two examples and one setup escape, and the example with `setup` runs its setup after the built state

### Requirement: `verification/FR-012` — a built record is unique where it must be and nil where it is unset

The built state SHALL give each identity attribute an example leaves
unset (a hostname, a token, a slug) a value no other example holds, and
each optional attribute an example leaves unset `nil`. A resource SHALL
be able to name a state once, as attribute values, and an example SHALL
build a record from that name. A name the resource does not declare SHALL
fail the companion's compile.

#### Scenario: an unset optional attribute is nil {#verification/FR-012/S1}
- **WHEN** an example builds a registration from a named state that sets neither `released_at` nor `verified_at`, and reads it back
- **THEN** both are `nil`, whatever the seed

#### Scenario: two examples of one state hold different identities {#verification/FR-012/S2}
- **WHEN** two examples build the same named state, which sets no hostname
- **THEN** each record's hostname is one the other does not hold

#### Scenario: a misspelt state fails the compile {#verification/FR-012/S3}
- **WHEN** an example builds a state its resource does not declare
- **THEN** the companion fails to compile, naming the example, the state and the declared states

### Requirement: `verification/FR-013` — access refusals are derived from the declarations

Every action of a verified resource SHALL get, from the companion's first
`:ok` example, a derived example for another tenant's actor when the
resource is tenant-isolated (`:forbidden`, or an empty read), for a
missing row on an update or destroy, and for each `forbid_if` policy the
row or the input can meet. A missing row on a tenant-isolated resource
SHALL be answered as another tenant's row is, so the answer tells nobody
whether a row exists. A derived example SHALL carry its own subject key,
and a written example of the same name SHALL replace it.

#### Scenario: another tenant is refused by a derived example {#verification/FR-013/S1}
- **WHEN** a companion of a tenant-isolated update action writes only its `:ok` example
- **THEN** the run holds a derived `another_tenant` example under its own subject key, and it expects `:forbidden`

#### Scenario: a policy letting another tenant through fails it {#verification/FR-013/S2}
- **WHEN** the update policy authorizes every actor
- **THEN** the derived `another_tenant` example fails, naming its subject key

### Requirement: `verification/FR-014` — transition refusals are derived from the transition table

A verified resource SHALL be able to declare the states an action may
start from (`transition`), beside any state machine it uses. Each update
or destroy action SHALL get one derived example per state it may not start
from, expecting the action's guard refusal on that attribute.

#### Scenario: an illegal start state is refused by a derived example {#verification/FR-014/S1}
- **WHEN** an action declares it may start only from `:pending` and its companion writes only its `:ok` example
- **THEN** the run holds one derived example per other state, each expecting `{:invalid, :status}`

#### Scenario: a dropped guard fails it {#verification/FR-014/S2}
- **WHEN** the action's status guard is removed
- **THEN** the derived example for an illegal start state fails

### Requirement: `verification/FR-015` — examples that differ only in data are rows of one table

A companion SHALL be able to declare examples as rows, each a name, the
fields it changes and its outcome, over fields the rows share. A row's
`given` SHALL merge with the shared `given` by name. Each row SHALL run as
its own example, at its own line.

#### Scenario: a wrong row fails naming that row {#verification/FR-015/S1}
- **WHEN** one row of a table declares an outcome its subject does not return
- **THEN** only that row's test fails, named by its subject key and pointing at its line

### Requirement: `verification/FR-016` — every verified action carries a property derived from its declared outcomes

Each action of a verified resource that declares its outcomes SHALL get,
with no hand-written code, a property under its own subject key: any input
drawn from what the action accepts, on a row drawn from the resource's
declarations for an update or destroy, as a member of a fresh tenant,
yields one of the declared outcomes, and an `:ok` one keeps the action's
`ensures`.

#### Scenario: a verified action carries a derived property {#verification/FR-016/S1}
- **WHEN** a companion of a verified update action that declares `[:ok, :forbidden]` writes only its `:ok` example
- **THEN** it holds a property under the `any_input` subject key, and the property passes

#### Scenario: an undeclared outcome fails it {#verification/FR-016/S2}
- **WHEN** the action gains a validation whose refusal it does not declare
- **THEN** the derived property fails, naming its subject key, the outcome returned and the declared ones

### Requirement: `verification/FR-017` — draws come from the resource's declarations

A resource's rows and an action's inputs SHALL be drawn from its
attributes' types and constraints on `Ash.Generator`, never blank where
the attribute refuses blank, with identity values made unique when a row
is stored. An action's draws SHALL include the values its written examples
use.

#### Scenario: a drawn row keeps its types and constraints {#verification/FR-017/S1}
- **WHEN** rows are drawn for a resource with a required string and an atom constrained to `one_of`
- **THEN** every string is non-blank and every atom is one of the declared values

### Requirement: `verification/FR-018` — a resource's writes in any order keep its declared transitions

A sequence property SHALL run a drawn list of commands on the system and
on a model side by side, comparing each step's result with the model's and
checking an invariant after every step. A verified resource SHALL derive
one: its update and destroy actions without arguments as commands, the
transition table and policies as the model, and the stored row's state as
the invariant. A step flow's waits SHALL be expressible on the same runner.

#### Scenario: the registration's sequence holds {#verification/FR-018/S1}
- **WHEN** `DomainRegistration`'s sequence property runs
- **THEN** every drawn order of its writes returns the model's outcome at each step and leaves the stored status the model's

### Requirement: `verification/FR-019` — property runs follow one profile, and a failure prints a ready example

A property with no `max_runs:` of its own SHALL run the profile's count,
set by the product's `config :stream_data, max_runs:`: low for every push
gate, high on the nightly lane (`mix test.properties`). A `max_runs:`
literal with no comment on its line or the line above SHALL count against
a ceiling, and a count beyond it SHALL fail
`lagrange.engine.lint.max_runs`. A failing derived property SHALL print
the seed, the command that replays it and the shrunk draw as an `example`
block ready to paste into the companion.

#### Scenario: a new bare literal is counted {#verification/FR-019/S1}
- **WHEN** a test source holds one `max_runs:` literal with no comment and one under a reason comment
- **THEN** the lint counts only the first

#### Scenario: a printed example fails the same way {#verification/FR-019/S2}
- **WHEN** a derived property fails and its printed example is pasted into a companion
- **THEN** the companion compiles and that example fails with the same outcome

### Requirement: `verification/FR-029` — each generic renderer has one derived suite

`LagrangeWeb.Surface.Test` SHALL keep a registry of the generic renderers
that draw declarations: gate asks, run progress, role words, terminal
causes, refusals, action forms and walls. Each entry SHALL name a derived
suite, or SHALL give a reason why it has none. `completeness/1` SHALL
name every renderer with neither.

A derived suite SHALL generate its tests from the declarations its
renderer draws. Each test SHALL be keyed
`surface:<renderer>:<declaration>/<check>`. No derived test SHALL carry
the `:playwright` tag or start a browser.

#### Scenario: an uncovered renderer is named {#verification/FR-029/S1}
- **WHEN** the registry is read, then read again with an extra renderer that has no suite and no reason
- **THEN** every kind appears, every entry has a suite or a reason, and `completeness/1` passes the first and names the extra renderer in the second

#### Scenario: derived tests are keyed and browserless {#verification/FR-029/S2}
- **WHEN** the tests of every derived suite are read
- **THEN** each subject key starts `surface:`, none is tagged `:playwright`, and the gate suite holds renders, fields, refusals and answers tests for the AskPipeline review gate

### Requirement: `verification/FR-030` — every declared ask draws what it declares

For every declared gate ask, and for every ask the kit's generator draws,
the rendered gate SHALL contain:
- one field per input, with its label and its default;
- one option per choice option;
- one button per action, in declared order.

This SHALL hold when a `render` override draws the ask. A renderer that
leaves out an input, an option or an action SHALL fail the `fields`
check. The failure SHALL name the gate and the missing item.

#### Scenario: declared and generated asks draw their parts {#verification/FR-030/S1}
- **WHEN** each declared ask is checked, and asks are generated over inputs, choices and actions
- **THEN** each one renders, and its fields, options and buttons match its inputs, options and actions

#### Scenario: a dropped action is named {#verification/FR-030/S2}
- **WHEN** the review gate is checked with a renderer that drops its last action
- **THEN** the check fails, naming `review` and `discard`

### Requirement: `verification/FR-031` — every refusal reaches the person in their language

For each constrained input of a declared ask, the `refusals` check SHALL
draw a value that breaks the constraint and submit it through the
rendered form. This SHALL be done once in each locale the web app ships
(English and Russian). After the submit:
- the refusal's message SHALL be shown beside its field, in that locale;
- the gate SHALL stay open;
- the typed value SHALL still be in the field.

`untranslated/1,2` SHALL name every declared label that has no
translation in a locale, with its msgid and the key of its declaration.

#### Scenario: a refusal shows beside its field in each locale {#verification/FR-031/S1}
- **WHEN** the review gate is checked for refusals in `en` and in `ru`, then in `ru` with a renderer that drops the message
- **THEN** both locales pass, and the dropped message fails the check, naming the field

#### Scenario: an untranslated label is named {#verification/FR-031/S2}
- **WHEN** untranslated labels are listed for `ru`, then listed again with a probe declaration whose label has no translation
- **THEN** the first list is empty, and the second names the probe's msgid and declaration

### Requirement: `verification/FR-032` — pressing an action answers through that action

For every rendered action button, the `answers` check SHALL:
- start the declaring flow and park it at the gate;
- press the button through the page;
- find the gate decided with that action's name;
- find that the run followed the action's effect.

A button that submits another action's name SHALL fail the check, and
the failure SHALL name the declared action.

#### Scenario: skip_polish skips polish {#verification/FR-032/S1}
- **WHEN** `skip_polish` is pressed on the AskPipeline review gate
- **THEN** the decision's action is `skip_polish`, `polish` never runs, `hand_over` runs, and the `answers` check passes for every action

#### Scenario: a swapped button is named {#verification/FR-032/S2}
- **WHEN** the review gate is checked with a renderer whose `skip_polish` button submits `approve`
- **THEN** the check fails, naming `skip_polish`

### Requirement: `verification/FR-033` — a hand-written test is deleted only beside a derived one

A hand-written test that checks a derived behaviour SHALL carry that
check's derived key as its `subject` tag. The overlap registry SHALL
then report the key as held by both tests. A hand-written test SHALL be
deleted only when every behaviour it asserts carries a derived key held
by a derived test. A test asserting anything else SHALL stay. Untagged
hand-written tests SHALL remain reported as unkeyed.

#### Scenario: a keyed hand-written test is paired with the derived test {#verification/FR-033/S1}
- **WHEN** a hand-written module tags one test with the review gate's derived `fields` key and leaves another untagged
- **THEN** `Overlap.duplicates/1` lists the key with the derived suite and the hand-written module, and `Overlap.unkeyed/1` lists the untagged test

### Requirement: `verification/FR-034` — journeys are one form for pages and products

`use LagrangeWeb.Journey` SHALL declare journeys:
- each journey's state SHALL be built from `given` and `actor`, as in the
  examples kit;
- its steps SHALL be a person's acts (`visit`, `fill`, `press`,
  `answer`), run through `Phoenix.LiveViewTest`;
- each `expect` SHALL be asserted after the step before it.

A failure SHALL name the journey and the step's ordinal. This includes a
`press` of an action the page does not show. Each journey SHALL be keyed
`journey:<module>/<name>`.

A journey marked `smoke: true` SHALL be tagged `:playwright` and run in
a browser. No other journey SHALL be. The number of smoke journeys
SHALL NOT exceed the integer in `apps/axonn_web/smoke.ceiling`.

#### Scenario: a journey answers a gate through the page {#verification/FR-034/S1}
- **WHEN** a journey parks an AskPipeline run, visits it, expects the approve action and the copies field, presses approve, and expects the gate decided and gone
- **THEN** the journey passes, keyed under `journey:`, and is not tagged `:playwright`

#### Scenario: a failure names the journey and the step {#verification/FR-034/S2}
- **WHEN** one journey presses an action the page does not show, and another expects a decision that was not made
- **THEN** the first fails naming the journey, `publish_now` and step 3, and the second fails naming the journey and step 4

#### Scenario: smoke journeys stay under the ceiling {#verification/FR-034/S3}
- **WHEN** the smoke journeys are listed, and a journey without `smoke: true` is compiled
- **THEN** there is at least one, there are no more than the ceiling, each is tagged `:playwright`, and the other is not

### Requirement: `verification/FR-035` — a composed flow is tested on its parent

An example on a flow MAY carry `steps`, an ordered list of `start`,
`signal`, `tick` and `answer`. The steps SHALL be driven through the
engine test kit, so the flow's child flows run through the engine. A
`signal` or `answer` MAY name a child step, and then reaches that step's
child run. The example's `outcome` SHALL be the run's final state.
`expect roles:` SHALL list roles that ran, in order.

A `steps` example whose outcome is not reached SHALL fail. The failure
SHALL name the example, its last step and the run's state.

#### Scenario: releasing the child completes the parent {#verification/FR-035/S1}
- **WHEN** an example on `Parent` starts it and signals its child's `release`
- **THEN** it passes with outcome `completed`, `child` and then `after_child` having run

#### Scenario: a parent left waiting is named {#verification/FR-035/S2}
- **WHEN** an example on `Parent` starts it and only ticks the clock, expecting `completed`
- **THEN** it fails, naming `never_released`, `tick` and the run's waiting state

### Requirement: `verification/FR-036` — each declared component state has a visual target

`AxonnWeb.Surface.Targets` SHALL list one target per gate presentation
(`as`) in each of the states `default`, `refused` and `preview`. Each
target SHALL render the generic renderer's markup for that state.

`Targets.lint/1` SHALL run the `design.lint` token rules over each
target's markup and SHALL name the target with each finding. The
reference parity grader SHALL run over the targets on one page, in its
existing tier. Whether a target looks right SHALL be judged by a person
or a model judge. No image comparison SHALL be an oracle.

#### Scenario: every presentation and state has a target {#verification/FR-036/S1}
- **WHEN** the gate targets are listed and rendered
- **THEN** each presentation has one target per state, each draws that presentation, and each refused target with fields shows a field message

#### Scenario: token rules run over the markup {#verification/FR-036/S2}
- **WHEN** every target is linted, then a probe target drawing a raw colour
- **THEN** the targets are clean, and the probe yields one finding naming it

### Requirement: `verification/FR-037` — each port has one conformance suite

`Lagrange.Ports.Conformance` SHALL list each port the engine binds with
`Binding.impl/1`, and each platform port (agent runs, design, hosting,
tools). Each conformance suite SHALL declare the port it checks, the adapter
it runs against and its tier, and the registry SHALL be read from those
declarations, not from a list of paths. For each port it SHALL record:
- a conformance suite against the fake, which runs on every push;
- a suite against the real adapter, in one of these places:
  - on every push, when it needs only Postgres;
  - in a tier `docs/agents/testing.md` names;
  - or nowhere, with a reason the port declares.

`missing/1` SHALL name each port with no entry. A port whose only declared
suites run against its fake SHALL be reported as having no real adapter
suite.

#### Scenario: every port has its suites {#verification/FR-037/S1}
- **WHEN** the registry is read against the ports bound in `apps/axonn/lib` and the platform ports
- **THEN** each has an entry, no fake suite carries an excluded tier's tag, and each live suite exists in a named tier or has a reason

#### Scenario: an unregistered port is named {#verification/FR-037/S2}
- **WHEN** `missing/1` is asked about `harness` and an unknown port
- **THEN** it names only the unknown port

#### Scenario: a fake declared as live is reported {#verification/FR-037/S3}
- **GIVEN** a port whose only declared suites run against its fake adapter, and no declared reason
- **WHEN** the registry is read
- **THEN** it reports the port as having no real adapter suite, naming the port and its fake suite

### Requirement: `verification/FR-059` — a base example is built when none is written

For an action of a verified resource with no companion example, the test kit
SHALL build a base `:ok` example:
- inputs generated from the action's arguments and accepted attributes;
- an actor that satisfies the action's policies;
- the resource's tenant.

The derived examples of `verification/FR-013` and `FR-014` SHALL start from
that base. A written companion example SHALL take precedence. An action whose
base cannot be built SHALL be reported by resource and action, with the
reason, in the run's summary.

#### Scenario: a resource with no companion gets derived examples {#verification/FR-059/S1}
- **GIVEN** a multitenant resource with one create action, one policy and no companion
- **WHEN** its domain's derived suite runs
- **THEN** a base example and an other-tenant example run for the action, and both pass

#### Scenario: a written companion wins {#verification/FR-059/S2}
- **GIVEN** an action with a companion `:ok` example
- **WHEN** the derived suite runs
- **THEN** the derived examples start from the companion's inputs, not generated ones

#### Scenario: an unbuildable base is named {#verification/FR-059/S3}
- **GIVEN** an action whose argument has a type with no generator
- **WHEN** the derived suite runs
- **THEN** the summary names the resource, the action and the argument, and the run does not fail on it

### Requirement: `verification/FR-060` — a router's live routes are derived

For every live route of a router, the test kit SHALL run three examples:
- signed out: the route redirects to sign-in, unless its `live_session` is
  public;
- signed in with a role the `live_session` admits: the route mounts;
- signed in, with a path parameter naming another tenant's record: the
  route answers not found.

#### Scenario: a signed-out visit is redirected {#verification/FR-060/S1}
- **WHEN** the derived routes suite visits a non-public live route signed out
- **THEN** it is redirected to sign-in

#### Scenario: another tenant's record is not found {#verification/FR-060/S2}
- **GIVEN** a route with an `:id` parameter
- **WHEN** a signed-in member visits it with another tenant's record id
- **THEN** the route answers not found, and no data of that record is rendered

### Requirement: `verification/FR-061` — a smoke journey is a declaration

Each smoke flow `apps/axonn_web/smoke.ceiling` counts SHALL be a journey
declaration run with `smoke: true`, using only the journey kit's verbs. No
smoke file SHALL import the browser driver or define its own browser
helpers. A verb a flow needs that the kit lacks SHALL be added to the kit,
not written in the file.

#### Scenario: a smoke file holds journeys {#verification/FR-061/S1}
- **WHEN** the smoke files are read
- **THEN** each defines its flows with `journey`, and none imports the browser driver or defines a function

#### Scenario: the same journey runs both ways {#verification/FR-061/S2}
- **GIVEN** a smoke journey
- **WHEN** it runs without the browser tier and with it
- **THEN** it passes both times, under LiveViewTest and in the browser

### Requirement: `verification/FR-062` — a journey act runs in a browser only when it needs one, and every client hook keeps one browser act

Each journey verb SHALL declare whether it needs a browser: a client hook,
an event only a browser produces, a canvas pointer, a frame or a measured
layout. An act whose verb needs no browser SHALL run through LiveView's
test client. A browser journey SHALL hold only acts that need a browser,
and SHALL start from a declared state rather than replay acts that do not.
A `precommit` step SHALL fail on a browser journey with no act that needs a
browser, and on a client hook the web app registers that no browser act
exercises. The number of browser acts SHALL only fall.

#### Scenario: a journey with no browser need runs without one {#verification/FR-062/S1}
- **GIVEN** a journey declared for the browser whose acts are a visit, a form submit and a text assertion
- **WHEN** `precommit` runs
- **THEN** it fails naming the journey and that no act needs a browser

#### Scenario: a hook without a browser act is refused {#verification/FR-062/S2}
- **GIVEN** a client hook the web app registers and no browser act that exercises it
- **WHEN** `precommit` runs
- **THEN** it fails naming the hook

#### Scenario: a demoted act proves the same outcome {#verification/FR-062/S3}
- **GIVEN** an act moved from a browser journey to the LiveView test client
- **WHEN** the product code behind it is broken so the act's outcome no longer holds
- **THEN** the LiveView journey fails on that act, as the browser journey did

### Requirement: `verification/FR-063` — a browser journey waits on an event, never on a host-side loop

A browser journey SHALL wait for a page condition through a wait the page
resolves itself (an observer of the page's changes, or the browser
driver's own waiting assertion) or for a server state through an event the
server emits. It SHALL NOT re-evaluate the page or the server in a loop on
the test host. A `precommit` step SHALL fail on a host-side polling loop in
a journey file or its support.

#### Scenario: a page wait resolves from the page {#verification/FR-063/S1}
- **GIVEN** an act that waits for an overlay to show a value
- **WHEN** the overlay changes after 300 ms
- **THEN** the wait returns once, with no browser evaluation issued from the host between the start and the change

#### Scenario: a host-side loop is refused {#verification/FR-063/S2}
- **GIVEN** a journey support file with a recursive wait on a monotonic deadline
- **WHEN** `precommit` runs
- **THEN** it fails naming the file, the line and the page wait to use

### Requirement: `verification/FR-064` — the gate tools are a framework package any project configures

The generic gate tools SHALL live in the framework package `packages/gatehouse`.
That package SHALL depend on nothing beyond Elixir, Mix and ExUnit, and no
file under its `lib` SHALL name an `Axonn`, `AxonnWeb` or `Ops` module or an
`apps/`, `packages/` or `ops/` path. It SHALL read a project's settings from
`.gatehouse.exs` at the project root, and only in `Gatehouse.Config`. A
project's gate steps SHALL come from the module that file names under
`gates:`, which implements the `Gatehouse.Gate` behaviour. A check that
reports findings SHALL implement `Gatehouse.Check`, and the diff planner
SHALL implement `Gatehouse.Planner`. Every public module of the package
SHALL carry a `@moduledoc`, and its `mix.exs` SHALL list the files a hex
package ships.

#### Scenario: the package names no product {#verification/FR-064/S1}
- **WHEN** every file under `packages/gatehouse/lib` and `packages/gatehouse/mix.exs` is read
- **THEN** none names `Axonn`, `AxonnWeb`, `Ops.`, `apps/`, `packages/` or `ops/`
- **AND** `mix.exs` declares no dependency other than `ex_doc` for `:dev`

#### Scenario: Axonn's gates plug in through the config file {#verification/FR-064/S2}
- **WHEN** the root `.gatehouse.exs` is read and the module it names under `gates:` is loaded
- **THEN** that module is `Ops.Gates` and declares `@behaviour Gatehouse.Gate`
- **AND** its `steps(:precommit)` returns `Gatehouse.Step` structs with the same names, in the same order, as the table in `docs/agents/gates.md`

#### Scenario: every public module is documented {#verification/FR-064/S3}
- **WHEN** each module compiled from `packages/gatehouse/lib` is inspected
- **THEN** each has a `@moduledoc` that is not `false`, or is a Mix task with a `@shortdoc`

### Requirement: `verification/FR-065` — no tool is loaded by path

No file under `apps/`, `packages/` or `ops/lib`, and no root
`mix.exs` or `.gatehouse.exs`, SHALL call `Code.require_file` on a file
under `ops/lib`. Root `mix.exs` and every umbrella app that uses `Ops.*`
SHALL take `ops/` as the path dependency `:axonn_ops` with
`only: [:dev, :test], runtime: false`. `ops/mix.exs` SHALL take `gatehouse`
the same way. The `precommit`, `prepush` and `fix` aliases SHALL run
`gatehouse.run precommit`, `gatehouse.run prepush` and `gatehouse.fix`.

#### Scenario: nothing path-loads ops code {#verification/FR-065/S1}
- **WHEN** every tracked `.ex` and `.exs` file under `apps/`, `packages/` and `ops/lib`, and root `mix.exs`, is read
- **THEN** none calls `Code.require_file` with a path containing `ops/lib`

#### Scenario: ops is a dev and test dependency {#verification/FR-065/S2}
- **WHEN** root `mix.exs`, `apps/axonn/mix.exs` and `ops/mix.exs` are read
- **THEN** the first two declare `{:axonn_ops, path: ..., only: [:dev, :test], runtime: false}`
- **AND** `ops/mix.exs` declares `{:gatehouse, path: ..., only: [:dev, :test], runtime: false}`

#### Scenario: the gate aliases call the package {#verification/FR-065/S3}
- **WHEN** root `mix.exs` is read
- **THEN** `precommit` runs `gatehouse.run precommit`, `prepush` runs `gatehouse.run prepush` and `fix` runs `gatehouse.fix`

### Requirement: `verification/FR-066` — a generated app has precommit and prepush from the package

`LagrangeGen.dependencies/0` SHALL include
`{:gatehouse, path: "vendor/gatehouse", only: [:dev, :test], runtime: false}`,
and the build's release SHALL vendor `gatehouse` beside the other framework
packages. A generated app SHALL get a `.gatehouse.exs` and the aliases
`precommit: "gatehouse.run precommit"` and
`prepush: "gatehouse.run prepush"`. Its precommit SHALL run, in order:
compile with warnings as errors, unused-dependency check, format check,
the test-hygiene check, the restated-dependencies check
(`platform/FR-105`) and quarantine. Its prepush SHALL run the same steps
over the whole tree, then the affected tests. In a generated app the
test-hygiene step SHALL print its findings and SHALL NOT fail the gate
(`testing/FR-054`: a generated app gets advice, never a refusal).

#### Scenario: the scaffold depends on the package {#verification/FR-066/S1}
- **WHEN** `LagrangeGen.dependencies/0` is called and the release's package list is read
- **THEN** the list holds the `gatehouse` entry with `only: [:dev, :test], runtime: false`
- **AND** the release vendors `gatehouse`

#### Scenario: a generated app's gates are the default set {#verification/FR-066/S2}
- **WHEN** `priv/base/.gatehouse.exs` and `priv/base/mix.exs.eex` in `packages/lagrange_gen` are read
- **THEN** the config names the steps `compile`, `deps.unlock`, `format`, `test_hygiene`, `restated deps` and `quarantine`, in that order, for precommit, and adds `test.affected` for prepush
- **AND** `mix.exs.eex` holds the `precommit` and `prepush` aliases

#### Scenario: a hygiene finding in a generated app is advice {#verification/FR-066/S3}
- **WHEN** the generated app's `test_hygiene` step runs over a test that calls `Process.sleep/1`
- **THEN** the step prints the file, line and replacement, and its result is `:ok`

### Requirement: `verification/FR-067` — the layer and context-graph engine is `Gatehouse.Graph`

The layer map, context ranks and exports, module-reference measurement,
edge baseline and migration parser SHALL live in `packages/gatehouse` as
`Gatehouse.Graph`, which SHALL name no `Ash`, `Spark` or `Foundry` module.
`Gatehouse.Graph.violations/2` SHALL be public and pure: given edges and a
graph config, it SHALL return `Gatehouse.Finding` structs without reading
files. Edge sources beyond the AST SHALL plug in through
`Gatehouse.Graph.Source`, listed under `graph:` in `.gatehouse.exs`.
`graph: [root:]` SHALL measure a product's tree, one context per
directory, and `mix gatehouse.graph --check` SHALL fail when product code
names a framework module that no resolved dependency's `api.snapshot`
lists. Lagrange's ops suite SHALL measure its own packages through
`Gatehouse.Graph.measure/2`.

#### Scenario: the engine names no framework {#verification/FR-067/S1}
- **WHEN** every file under `packages/gatehouse/lib/gatehouse/graph` and `packages/gatehouse/lib/gatehouse/graph.ex` is read
- **THEN** none names `Ash`, `Spark` or `Foundry`

#### Scenario: a rank violation is found from given edges {#verification/FR-067/S2}
- **WHEN** `Gatehouse.Graph.violations/2` is called with one edge from context `Shop.Orders` (rank 1) to `Shop.Basket` (rank 2) of one layer, and one edge back
- **THEN** one finding names the edge `Shop.Orders -> Shop.Basket` and none names `Shop.Basket -> Shop.Orders`

#### Scenario: Axonn configures the engine {#verification/FR-067/S3}
- **WHEN** Axonn's `.gatehouse.exs` is read
- **THEN** `graph:` names a `root:`, a `namespace:` and a `contexts:` file, and `mix gatehouse.graph --check` fails on a framework module no `api.snapshot` lists

### Requirement: `verification/FR-068` — the OpenSpec process checks are the `gatehouse_openspec` package's, configured by paths

The scenario-to-test links, grader `source_of` references, `promoted-to:`
pointers, archived-scenario promotion, change shape, change status and
requirement-id checks, and the mutation recorder that writes into a
change's `tasks.md`, SHALL live in the standalone library package
`packages/gatehouse_openspec` under `Gatehouse.OpenSpec`. That package SHALL
depend on `gatehouse` and nothing else beyond `ex_doc` for `:dev`, SHALL
name no `Axonn`, `AxonnWeb` or `Ops` module and no `apps/`, `packages/` or
`ops/` path, and SHALL read its paths from `openspec:` in `.gatehouse.exs`,
a key it claims through `Gatehouse.Config.Section`. Axonn's
`openspec.check` SHALL run these checks through
`Ops.Gates.steps(:openspec_check)`, and `ops/lib` and
`apps/axonn/dev/mix_tasks` SHALL hold no copy of them. The ceiling and
baseline merge driver SHALL stay in `gatehouse`.

#### Scenario: the package names no product {#verification/FR-068/S1}
- **WHEN** every file under `packages/gatehouse_openspec/lib` and `packages/gatehouse_openspec/mix.exs` is read
- **THEN** none names `Axonn`, `AxonnWeb`, `Ops.`, `apps/`, `packages/` or `ops/`
- **AND** `mix.exs` declares `gatehouse` and no dependency other than `ex_doc` for `:dev`

#### Scenario: Axonn configures the package and keeps no copy {#verification/FR-068/S2}
- **WHEN** the root `.gatehouse.exs` is read and `ops/lib` and `apps/axonn/dev/mix_tasks` are listed
- **THEN** `extensions:` names `Gatehouse.OpenSpec` and `openspec:` names `ops/baselines/unlinked_scenarios.baseline`
- **AND** none of `ops/lib/{scenario_links,grader_refs,promoted_pointers}.ex`, `ops/lib/mutation/record.ex`, `apps/axonn/dev/mix_tasks/openspec.ids.check.ex`, `openspec.status.check.ex` or `openspec_check/{tree,archived_scenarios,scenario_links}.ex` exists

#### Scenario: an unlinked scenario is found in a fixture project {#verification/FR-068/S3}
- **WHEN** `Gatehouse.OpenSpec.ScenarioLinks.findings/1` runs over a project whose `.gatehouse.exs` names its trees and an empty baseline, with one spec scenario `{#shop/FR-001/S1}` no test keys and one `{#shop/FR-001/S2}` a test tags
- **THEN** one finding names `shop/FR-001/S1` and none names `shop/FR-001/S2`

### Requirement: `verification/FR-069` — a prepush rerun skips only what the change cannot affect

`mix prepush` SHALL record each step that passed together with the hash of
the working tree it ran on. That tree holds tracked and untracked files and
leaves ignored ones out. A rerun SHALL report a recorded step as passed
earlier only when one of these holds:

- the current tree's hash equals the recorded one;
- the step has a diff scope, and every path that differs between the
  recorded tree and the current one is a path that scope would skip.

Every other recorded step SHALL run again. A step with no diff scope SHALL
run again on any difference. `compile` SHALL never be recorded. A ledger
line that carries no tree hash SHALL be ignored, so the step runs.

#### Scenario: a merge after a partial run reruns the steps it touches {#verification/FR-069/S1}
- **WHEN** prepush recorded `format` and `source_rules` as passed, then a merge of `main` changes an `.ex` file, and prepush runs again
- **THEN** `format` and `source_rules` run again and neither is reported as passed earlier

#### Scenario: fixing the failed step keeps unrelated steps skipped {#verification/FR-069/S2}
- **WHEN** prepush recorded `gettext` as passed and failed `lint.comments`, and the only edit before the rerun is a comment in one `.ex` file outside every gettext source
- **THEN** `gettext` is reported as passed earlier and `lint.comments` runs

#### Scenario: an unchanged tree skips every recorded step {#verification/FR-069/S3}
- **WHEN** prepush runs twice with no change to the working tree between the runs
- **THEN** every step recorded by the first run is reported as passed earlier on the second

#### Scenario: a name-only ledger skips nothing {#verification/FR-069/S4}
- **WHEN** `_build/prepush.passed` holds step names written before this requirement, with no tree hash
- **THEN** prepush runs every step

### Requirement: `verification/FR-070` — a requirement id ADDED twice is reported with the next free id

When two open changes ADD one requirement id, or a change ADDs an id a
spec already holds, `openspec.check` SHALL fail with a finding that names
the id, every change that claims it, and the next free id of its
namespace. The next free id SHALL be one past the highest id of that
namespace on any requirement heading in the specs, the open changes or
the archive. Several collisions in one namespace SHALL be given
consecutive ids.

#### Scenario: two changes ADD the same platform ids {#verification/FR-070/S1}
- **WHEN** `platform` holds `platform/FR-054`, `publish-packages-to-hex` ADDs `platform/FR-055` and `FR-056`, and `split-the-framework-into-its-own-repo` ADDs `platform/FR-055`, `FR-056` and `FR-057`
- **THEN** one finding names `platform/FR-055`, both changes and `next free: platform/FR-058`
- **AND** one names `platform/FR-056`, both changes and `next free: platform/FR-059`

### Requirement: `verification/FR-071` — every capability spec's size is reported against its byte ceiling

The spec check SHALL report a finding when an
`openspec/specs/<cap>/spec.md` is larger than its row in
`openspec/specs/bytes.ceiling`, or has no row, naming the file, its size
and its ceiling, and SHALL NOT fail for it (`testing/FR-059`). Its
`--write` SHALL lower a row to the file's size and SHALL never raise one.

#### Scenario: a spec over its ceiling fails {#verification/FR-071/S1}
- **WHEN** `openspec/specs/billing/spec.md` grows past its row in `bytes.ceiling`
- **THEN** the check reports a finding naming the file, its size and its ceiling, and passes

#### Scenario: a new capability needs a row {#verification/FR-071/S2}
- **WHEN** a capability spec is added with no row in `bytes.ceiling`
- **THEN** the check reports a finding naming the file, and passes

#### Scenario: write only lowers {#verification/FR-071/S3}
- **WHEN** `--write` runs with one spec shrunk and another grown
- **THEN** the shrunk spec's row falls to its size and the grown spec's row is unchanged

### Requirement: `verification/FR-072` — an obligation changes only with its lock row

`openspec/specs/obligations.lock` SHALL hold one row per living requirement
id: a digest of the requirement's normative sentences (those containing
MUST, SHALL, SHOULD or REQUIRED, whitespace normalised, outside
`ash-derived` regions), and for each of its scenarios its id and a digest
of its WHEN, THEN and AND clauses. The check SHALL
fail on any requirement whose text disagrees with its row, any row naming
no requirement, and any requirement with no row, naming each id. Its
`--write` SHALL rewrite the lock from the specs. Body text outside
normative sentences SHALL NOT affect a row.

#### Scenario: a reworded obligation fails until the lock changes {#verification/FR-072/S1}
- **WHEN** one word of a MUST sentence in a requirement is changed and the lock is not
- **THEN** the check fails and names that requirement id

#### Scenario: rationale moves freely {#verification/FR-072/S2}
- **WHEN** a paragraph with no normative word is deleted from a requirement body
- **THEN** the check passes with the lock unchanged

#### Scenario: a dropped scenario fails {#verification/FR-072/S3}
- **WHEN** a scenario is removed from a requirement and the lock is not changed
- **THEN** the check fails and names that requirement id

#### Scenario: a trimmed scenario clause fails until the lock changes {#verification/FR-072/S4}
- **WHEN** a THEN clause of a scenario is shortened and the lock is not changed
- **THEN** the check fails and names that requirement id

#### Scenario: the lock is a function of the text {#verification/FR-072/S5}
- **WHEN** any requirement body has its non-normative sentences reordered, rewrapped or removed
- **THEN** `--write` produces a byte-identical lock

### Requirement: `verification/FR-073` — a living spec names only what exists

`openspec.check` SHALL fail on a backticked Elixir module name, or a
backticked repository path, in `openspec/specs/**` that resolves to no
module defined in the tree and no tracked file, naming the spec, the line
and the reference. A path with a glob SHALL resolve when the glob matches a
tracked file. A reference listed in `ops/baselines/spec_refs.baseline`
SHALL pass, and a baseline row that now resolves or appears in no spec
SHALL fail as stale.

#### Scenario: a removed module fails its spec {#verification/FR-073/S1}
- **WHEN** a spec names `Axonn.Nowhere.Thing` in backticks and no module of that name is defined
- **THEN** `openspec.check` fails and names the spec, the line and `Axonn.Nowhere.Thing`

#### Scenario: a moved file fails its spec {#verification/FR-073/S2}
- **WHEN** a spec names `apps/axonn/lib/axonn/gone.ex` in backticks and no tracked file has that path
- **THEN** `openspec.check` fails and names the reference

#### Scenario: a resolved baseline row is stale {#verification/FR-073/S3}
- **WHEN** a row in `spec_refs.baseline` names a module that is now defined
- **THEN** `openspec.check` fails and asks for the row to be removed

### Requirement: `verification/FR-074` — the derived contract lives beside the spec, not in it

`mix openspec.ash.sync` SHALL write each declarative capability's
`ash-derived` region to `openspec/specs/<cap>/contract.md`, between the
same fence markers, and SHALL leave `spec.md` holding one line that points
to that file and no `ash-derived` region. `--check` SHALL fail when either
file differs from what the DSL derives, including a `spec.md` that still
holds a region.

#### Scenario: sync writes the sidecar {#verification/FR-074/S1}
- **WHEN** `mix openspec.ash.sync` runs on a capability whose spec.md holds a derived region
- **THEN** the region is in `contract.md` between `ash-derived` fences, and `spec.md` holds the pointer line and no fence

#### Scenario: a region left in spec.md fails the check {#verification/FR-074/S2}
- **WHEN** a `spec.md` holds an `ash-derived` fence
- **THEN** `mix openspec.ash.sync --check` fails and names the file

#### Scenario: the sidecar follows the DSL {#verification/FR-074/S3}
- **WHEN** a resource gains an attribute and `contract.md` is not regenerated
- **THEN** `mix openspec.ash.sync --check` fails and names `contract.md`

### Requirement: `verification/FR-080` — a requirement or capability is printed by its id with its linked tests

The tooling SHALL print, for a requirement id, that requirement's header,
body and scenarios, each scenario followed by the test file and line of
every live test that links it, and the active changes whose deltas name
the requirement. For a scenario id it SHALL print that scenario and its
requirement's header the same way. For a capability name it SHALL print
one line per requirement with id, title and scenario count. An id or
name no living spec holds SHALL be answered with the nearest ids and a
non-zero exit.

#### Scenario: a requirement id prints the requirement and its tests {#verification/FR-080/S1}
- **GIVEN** a living requirement with two scenarios, one linked by a test and one unlinked
- **WHEN** the tool is asked for the requirement id
- **THEN** it prints the requirement, both scenarios, the linking test's file and line under the first, and "unlinked" under the second

#### Scenario: a capability prints its index {#verification/FR-080/S2}
- **WHEN** the tool is asked for a capability name
- **THEN** it prints one line per requirement with its id, title and scenario count and nothing of the bodies

#### Scenario: an unknown id names the nearest {#verification/FR-080/S3}
- **WHEN** the tool is asked for an id no living spec holds
- **THEN** it exits non-zero naming up to three ids from the same capability closest in number

### Requirement: `verification/FR-075` — the change archive has an index that is never stale

The repository SHALL keep a generated index of `openspec/changes/archive/`,
one row per archived change: its date, name, level, the capabilities its
deltas touch, the requirement ids it added, modified, removed or renamed, and
the first sentence of its proposal's Why. A tool SHALL write the index, never
a hand. The OpenSpec process check SHALL fail, naming the command that
rewrites it, when the index differs from what the tool would write.

#### Scenario: a requirement id leads to the change that decided it {#verification/FR-075/S1}
- **WHEN** a change that adds `verification/FR-900` is archived and the index is rewritten
- **THEN** the index has one row for that change listing `verification/FR-900` under added, and searching the index for the id returns that row alone

#### Scenario: an archive without its index row fails the check {#verification/FR-075/S2}
- **WHEN** a change is archived and the index is not rewritten
- **THEN** the process check fails, naming the missing change and the command that rewrites the index

### Requirement: `verification/FR-076` — an archived change carries text, and its binaries are recoverable from history

An archived change SHALL contain no binary file: an image, a video, a
compressed archive, or any file git treats as binary. The OpenSpec process
check SHALL fail, naming each such file, when one is added under
`openspec/changes/archive/`. A binary removed from an archived change SHALL
be named, with the revision that last held it, in that change's
`evidence/README.md`, so that `git show <revision>:<path>` returns its bytes.

#### Scenario: archiving a screenshot is refused {#verification/FR-076/S1}
- **WHEN** a change whose `evidence/` holds a PNG is archived
- **THEN** the process check fails, naming the PNG and saying to record it in `evidence/README.md` with the revision that holds it

#### Scenario: a removed binary is recoverable {#verification/FR-076/S2}
- **WHEN** every row of every archived `evidence/README.md` is resolved with `git show <revision>:<path>`
- **THEN** each one returns a non-empty blob

### Requirement: `verification/FR-077` — default search leaves the archive out

The repository SHALL list `openspec/changes/archive/` in a root `.ignore` file
so that ripgrep-based search leaves it out unless asked. The agent docs SHALL
say how to search the archive on purpose and how to go from a requirement id
to its change through the index.

#### Scenario: a search for a requirement id finds no archive path {#verification/FR-077/S1}
- **WHEN** `rg -l 'verification/FR-045'` runs from the repository root
- **THEN** no path under `openspec/changes/archive/` is listed, and `rg -l --no-ignore-dot 'verification/FR-045' openspec/changes/archive` lists the archived changes that name it

### Requirement: `verification/FR-078` — every gate run records each step's outcome

Every run of a gate SHALL append, for each step that ran, its time, gate,
step name, outcome (`ok`, `failed`, `unaffected`, `blocked`) and seconds to
a ledger that all worktrees of one checkout share and that is never
committed. A failure to write the ledger SHALL be printed and SHALL NOT
change the gate's result.

#### Scenario: a failing step is recorded {#verification/FR-078/S1}
- **GIVEN** two worktrees of one checkout
- **WHEN** `precommit` runs in each, and the format step fails in the second
- **THEN** the shared ledger holds both runs' rows, and the second run's format row reads `failed`

#### Scenario: an unwritable ledger does not change the gate {#verification/FR-078/S2}
- **GIVEN** a ledger path that cannot be written
- **WHEN** a gate whose steps all pass runs
- **THEN** it prints that the ledger was not written and exits 0

### Requirement: `verification/FR-079` — a report proposes demotions from eight weeks of catches

A report SHALL read the ledger over the last eight weeks and list, per
step, its catches (runs where it failed), runs, total seconds, and a
proposed home. A step with no catch in the window SHALL be proposed for
demotion one tier (precommit to prepush, prepush to nightly) or deletion
from nightly, unless it declares that it guards isolation or security. A
step with fewer than eight weeks of rows SHALL be proposed to stay. The
report SHALL also give, over the same window, the share of non-merge commits
that touched only specs, docs or ceilings and baselines, and the share that
touched a package's `lib`. The report SHALL change no gate list.

#### Scenario: a silent step is proposed for demotion {#verification/FR-079/S1}
- **GIVEN** a ledger in which a precommit step ran 400 times over eight weeks and never failed
- **WHEN** the report runs
- **THEN** it proposes moving that step to prepush, with its runs and seconds, and the gate lists are unchanged

#### Scenario: a silent isolation step stays {#verification/FR-079/S2}
- **GIVEN** a step that declares it guards isolation and never failed in eight weeks
- **WHEN** the report runs
- **THEN** it proposes the step stay, naming the exemption

#### Scenario: the report gives the process share {#verification/FR-079/S3}
- **GIVEN** eight weeks of history with 100 non-merge commits, 26 touching only `openspec/`, `docs/` or ceilings and baselines, and 33 touching `packages/*/lib`
- **WHEN** the report runs
- **THEN** it prints 26% process-only and 33% library

### Requirement: `verification/FR-085` — the boundary compiler runs without a warning
`apps/axonn` SHALL compile with the boundary compiler enabled and SHALL report no boundary warning in dev, test or prod; every module is in a boundary, directly or by `classify_to`.

#### Scenario: a clean compile {#verification/FR-085/S1}
- **WHEN** `apps/axonn` is compiled from scratch in dev, test and prod
- **THEN** no "not included in any boundary" warning is printed

#### Scenario: a new module outside the `Axonn` prefix {#verification/FR-085/S2}
- **WHEN** a module outside the `Axonn` prefix is added with no boundary or `classify_to`
- **THEN** the compile warns naming that module

### Requirement: `verification/FR-086` — an L1 domain keeps both libraries' options
A domain declared with the L1 domain macro SHALL keep the options it passes to the Ash domain and the options it passes to the boundary, whatever the order the two libraries apply them, and SHALL pass a `boundary:` option.

#### Scenario: Spark reads the domain's options {#verification/FR-086/S1}
- **WHEN** a domain is declared with the macro and a `fragments:` or `validate_config_inclusion?:` option
- **THEN** Spark reports the domain as an `Ash.Domain` with those options, and the module's persisted `Boundary` attribute holds the boundary's options

#### Scenario: the boundary sees its own options {#verification/FR-086/S2}
- **WHEN** a domain is declared with the macro and `check: [in: false, out: false]`
- **THEN** the boundary compiler treats the domain as an opt-out boundary

#### Scenario: a domain cannot hide its opt-out {#verification/FR-086/S3}
- **WHEN** a domain is declared with the macro and no `boundary:` option
- **THEN** the domain does not compile, and the error names `boundary:`

### Requirement: `verification/FR-087` — the opt-out baseline counts the L1 domains
`ops/baselines/boundary_opt_outs.tsv` SHALL hold a row for each app that declares an opt-out boundary under `lib`, counting the root and each L1 domain, and `precommit` SHALL report an opt-out past its row as `verification/FR-057` does.

#### Scenario: a new domain opts out {#verification/FR-087/S1}
- **WHEN** an L1 domain is added with `check: [in: false, out: false]`
- **THEN** `precommit` fails, naming the domain and the row it exceeds

#### Scenario: a domain takes real dependencies {#verification/FR-087/S2}
- **WHEN** a domain drops its opt-out for `deps:` and `--write` runs
- **THEN** the app's row falls by one and no row rises

### Requirement: `verification/FR-083` — a gate step declares the paths it reads
A gate step SHALL declare the paths it reads as globs, and the default planner SHALL skip the step when the diff touches none of them; a step that must read file content keeps its own planner.

#### Scenario: a diff outside the step's paths {#verification/FR-083/S1}
- **WHEN** a diff changes only files outside every glob a step declares
- **THEN** `mix precommit` reports that step as skipped and does not run it

#### Scenario: a diff inside the step's paths {#verification/FR-083/S2}
- **WHEN** a diff changes one file matching a step's glob
- **THEN** `mix precommit` runs that step

### Requirement: `verification/FR-084` — the gate tooling's tests live with the tooling
Every test that exercises a gate-tooling module SHALL live under the tooling's own test directory, not under a product application's test tree.

#### Scenario: a product test tree names no gate-tooling module {#verification/FR-084/S1}
- **WHEN** the test files under `apps/` are searched for gate-tooling module names
- **THEN** none is found, and the moved tests pass from `ops/test`

### Requirement: `verification/FR-088` — every Mix project with a `lib` compiles under the boundary compiler unless exempted
Every Mix project under `apps/` and `packages/` that has a `lib` directory SHALL compile with the boundary compiler enabled and SHALL report no boundary warning in dev or test, with every module in a boundary, directly or by `classify_to`. A project that cannot SHALL be named, with a reason, in the exemption file of `verification/FR-090`.

#### Scenario: a clean compile {#verification/FR-088/S1}
- **WHEN** a covered project is compiled from scratch in dev and in test
- **THEN** no "not included in any boundary" warning is printed

#### Scenario: a new module in no context {#verification/FR-088/S2}
- **WHEN** a module is added to a covered project outside every boundary's namespace, with no boundary and no `classify_to`
- **THEN** the compile warns naming that module

### Requirement: `verification/FR-089` — a boundary warning in a project fails the commit that causes it
`precommit` SHALL compile each covered package when the diff touches it, and SHALL fail on a boundary warning, naming the module the warning names and the package. Other warnings SHALL NOT fail the step.

#### Scenario: a stray module fails the gate {#verification/FR-089/S1}
- **WHEN** a diff adds a module in `axonn_engine` outside every boundary
- **THEN** `precommit` fails with the warning's module name and the package

#### Scenario: an unrelated diff skips the step {#verification/FR-089/S2}
- **WHEN** a diff touches no file of a covered project
- **THEN** the step is skipped and reports itself unaffected by the diff

### Requirement: `verification/FR-090` — an uncovered Mix project is named, and an exemption states its reason
`mix gatehouse.boundary_coverage` SHALL list every Mix project with a `lib` directory under the configured roots and fail when one neither enables the boundary compiler nor has a row with a non-empty reason in the exemption file.

#### Scenario: a project with no compiler and no exemption {#verification/FR-090/S1}
- **WHEN** a Mix project has a `lib` directory, no `:boundary` in `compilers:` and no exemption row
- **THEN** the check fails naming the project

#### Scenario: an exemption without a reason {#verification/FR-090/S2}
- **WHEN** an exemption row has an empty reason
- **THEN** the check fails naming the row, and the project stays uncovered

#### Scenario: an exemption for a project that is covered {#verification/FR-090/S3}
- **WHEN** an exemption row names a project that enables the compiler
- **THEN** the check fails naming the stale row

### Requirement: `verification/FR-091` — the opt-out ratchet counts every opt-out the compiler honors
`Gatehouse.BoundaryOptOuts` SHALL count an opt-out declared in `lib`, `dev`, `test/support` or `test/promoted/*/support`, whether written as `use Boundary` or through a wrapper listed in `uses:`; and SHALL attribute it to the module that encloses the `use` line, never to a `defmodule` shown inside a documentation string.

#### Scenario: a wrapper opt-out counts {#verification/FR-091/S1}
- **WHEN** a module declares `use Lagrange.Domain` with `boundary: [check: [in: false, out: false]]`
- **THEN** it is counted exactly as the same options on `use Boundary`

#### Scenario: a defmodule in a moduledoc is not the module {#verification/FR-091/S2}
- **WHEN** a module's `@moduledoc` heredoc shows a `defmodule` before the module's own opt-out
- **THEN** the opt-out is attributed to the real module

#### Scenario: dev and test support are scanned {#verification/FR-091/S3}
- **WHEN** an opt-out is declared under `dev/`, `test/support/` or `test/promoted/<change>/support/` of a project
- **THEN** it is counted in that project's row

### Requirement: `verification/FR-092` — the adoption tool leaves a project warning-clean and says what it could not place
`mix gatehouse.boundary.adopt <dir>` SHALL enable the compiler in a project, add the declarations that classify every module the compiler reports (a context root as one opt-out, a stray as its own, a Mix task by `classify_to`), recompile in dev and test, and report each module it could not place without guessing.

#### Scenario: a project becomes clean {#verification/FR-092/S1}
- **WHEN** the tool runs on a project whose modules sit in no boundary
- **THEN** the dev and test compiles report no unclassified module

#### Scenario: a second run changes nothing {#verification/FR-092/S2}
- **WHEN** the tool runs again on the project it already adopted
- **THEN** no file changes

#### Scenario: a module it cannot place is reported {#verification/FR-092/S3}
- **WHEN** a module is outside every namespace root and is not a Mix task or protocol implementation, and the file has no `defmodule` the tool can edit
- **THEN** the tool lists the module and path and edits nothing for it

#### Scenario: a hint or a classification that would not hold is not offered {#verification/FR-092/S4}
- **WHEN** a namespace has a checked boundary below it, or a Mix task's `classify_to` names a module that is no boundary of the project
- **THEN** the tool offers no shared root for that namespace and lists the task as not placed, naming the target

### Requirement: `verification/FR-100` — the gettext step sees every msgid the app and the web kit call
The precommit `gettext` step SHALL fail when the web app's catalogue lacks a msgid that `apps/axonn_web` or `packages/lagrange_web_kit` calls, and `mix gettext.extract` in `apps/axonn_web` SHALL write that msgid back with a reference relative to the umbrella root for a kit file.

#### Scenario: a missing msgid fails the step {#verification/FR-100/S1}
- **WHEN** one msgid called from the app and one called from the kit are deleted from `default.pot` and the precommit `gettext` step runs
- **THEN** the step fails naming `priv/gettext/default.pot`

#### Scenario: extraction restores the catalogue {#verification/FR-100/S2}
- **WHEN** `mix gettext.extract` then runs in `apps/axonn_web` in dev
- **THEN** `default.pot` is byte for byte what it was before the deletion

### Requirement: `verification/FR-901` — a source scan lists files through git

`Gatehouse.SourceRules.files/2` and `Gatehouse.Registries.Source.files/2`
SHALL list a glob with `**` through `git ls-files` under the glob's literal
prefix, so no walk enters an ignored tree or follows a symlink; outside a git
work tree they SHALL list through `find`, which follows no symlink.

#### Scenario: a looping link does not stall the scan {#verification/FR-901/S1}
- **WHEN** a root holds `packages/x/tmp/loop` linking back to the root and a rule globs `packages/**/*.ex`
- **THEN** both functions return the tracked files in under a second and none under `tmp/`

### Requirement: `verification/FR-902` — the source cache keeps one file per scan

When the source cache saves a scan, it SHALL remove the files of the same
scan name made under another module hash, and drop rows whose file is gone.

#### Scenario: a rule module edit leaves one file per rule {#verification/FR-902/S1}
- **WHEN** a scan is saved under one module hash and then under another
- **THEN** the cache directory holds one file for that scan

### Requirement: `verification/FR-903` — gate and rule code walks no tree from the root

A source rule SHALL fail on a `Path.wildcard` in gate or rule code (the
`gatehouse*` packages and `ops/lib`) whose pattern starts with `**`, called
or piped, unless the `no_root_walk` seam lists the file with its reason;
`Gatehouse.SourceRules.listed/2` and `files/2` are the sanctioned walks.

#### Scenario: a root-wide wildcard is named {#verification/FR-903/S1}
- **WHEN** rule code calls `Path.wildcard(Path.join(root, "**/*.ex"))`
- **THEN** the rule names that file and line

### Requirement: `verification/FR-904` — a runaway rule or step fails by name

Every source rule and gate step SHALL run in a process with a heap cap
(`max_heap_size`, kill). A rule or step killed by it SHALL fail naming
itself and the cap, and the rest of the run SHALL go on.

#### Scenario: a rule over its heap cap is named {#verification/FR-904/S1}
- **WHEN** a rule builds a term past its cap
- **THEN** the source rules report a finding naming the rule and the cap, and the other rules' findings stand

### Requirement: `verification/FR-905` — precommit holds each step's memory to a baseline

The gate summary SHALL show each step's peak memory beside its time. A gate
SHALL fail when a step's peak passes its baseline by more than double plus
100 MB, naming the step, the peak and the baseline.
`mix gatehouse.memory --write` SHALL record the last run's peaks as the
baseline, keeping the rows of steps it did not run.

#### Scenario: a step past its baseline fails {#verification/FR-905/S1}
- **WHEN** a step's baseline is 50 MB and it peaks at 400 MB
- **THEN** the gate fails naming the step, its peak and its baseline

#### Scenario: --write keeps the rows it did not measure {#verification/FR-905/S2}
- **WHEN** the last run measured one step and the baseline holds two
- **THEN** `--write` updates the measured row and keeps the other

### Requirement: `verification/FR-081` — the gate tools install into a Mix project the platform did not generate

The gate package SHALL provide an installer that, run in any Mix project,
writes a gate config with the default steps, the `precommit` and
`prepush` aliases, the bookkeeping merge driver and a `.gitattributes`
line for every bookkeeping file it writes. After installing, the
project's precommit SHALL pass on its unchanged tree and SHALL fail on a
planted defect, naming the file and the fix. The OpenSpec checks SHALL be
added by their own installer only when the project has an OpenSpec tree.

#### Scenario: a fresh Phoenix project gets working gates {#verification/FR-081/S1}
- **GIVEN** a new Phoenix project with no gate config
- **WHEN** the installer runs and then precommit runs
- **THEN** precommit passes, and every bookkeeping glob in the config has a merge line

#### Scenario: a planted defect fails with its fix {#verification/FR-081/S2}
- **GIVEN** the installed project with an unformatted file
- **WHEN** precommit runs
- **THEN** it fails naming the file and the command that fixes it

### Requirement: `verification/FR-082` — every gate step runs alone with a stable exit contract

Each configured step SHALL be runnable on its own by name. It SHALL exit
zero when it passes or only reports, and non-zero when it blocks. With
the JSON format it SHALL print each finding with file, line, message, fix
and whether it blocks. The package SHALL ship a runner config for
ex_check, lefthook and pre-commit that calls the steps this way.

#### Scenario: a reported finding exits zero {#verification/FR-082/S1}
- **WHEN** a non-blocking step with a finding runs alone with the JSON format
- **THEN** it exits zero and prints the finding with `blocks: false`

#### Scenario: a blocking finding exits non-zero {#verification/FR-082/S2}
- **WHEN** a blocking step with a finding runs alone
- **THEN** it exits non-zero and prints the finding with its fix

#### Scenario: a shipped runner config runs the steps {#verification/FR-082/S3}
- **GIVEN** the installed project with the shipped lefthook config
- **WHEN** lefthook runs its pre-commit hook over a blocking defect
- **THEN** the hook fails with the step's message and fix

### Requirement: `verification/FR-911` — `mix gatehouse.fix` exits non-zero when a fix fails

`mix gatehouse.fix` SHALL run every step's `{:run, command}` fix, and SHALL exit non-zero naming
each command that exited non-zero.

#### Scenario: one fix of two fails {#verification/FR-911/S1}
- **WHEN** two steps failed and the first's fix command exits non-zero
- **THEN** the second's fix still ran, and `mix gatehouse.fix` raises naming the first command

#### Scenario: every fix succeeds {#verification/FR-911/S2}
- **WHEN** each failed step's fix command exits 0
- **THEN** `mix gatehouse.fix` returns normally

### Requirement: `verification/FR-990` — a product's generated skills that lag their usage rules fail its gate

Gatehouse SHALL offer a `:usage_rules` step a project names in `gates:`. It SHALL run `mix
usage_rules.sync --check` from the project root in the `dev` environment, whatever environment
the gate and its shell run in, and fail when the sync would change a file. Its fix SHALL be `mix
usage_rules.sync --yes`. In `precommit` it SHALL run when the diff touches `mix.exs`, `mix.lock`
at the root or a file under `.claude/skills/`. It SHALL NOT be a Gatehouse default, since it needs
the `usage_rules` dependency. `mix lagrange_gen.install`'s default `.gatehouse.exs` SHALL name it
in both gates.

#### Scenario: skills in step with their rules pass {#verification/FR-990/S1}
- **WHEN** the sync would change nothing
- **THEN** the step passes

#### Scenario: a changed page fails and names the fix {#verification/FR-990/S2}
- **WHEN** a managed page differs from what the sync would write
- **THEN** the step fails with the sync's output and its fix is `mix usage_rules.sync --yes`

#### Scenario: a diff that cannot change a skill skips the step {#verification/FR-990/S3}
- **WHEN** the diff touches only a file under `lib/`
- **THEN** the step reports itself unaffected and does not run

#### Scenario: the check runs in dev under any shell {#verification/FR-990/S4}
- **WHEN** the shell exports `MIX_ENV=test` and a `MIX_BUILD_PATH`
- **THEN** the check runs in `dev`, under `_build/dev`

#### Scenario: an installed product's default gates name the step {#verification/FR-990/S5}
- **WHEN** `mix lagrange_gen.install` writes `.gatehouse.exs`
- **THEN** its `precommit` and `prepush` gates both name `:usage_rules`

### Requirement: `verification/FR-994` — a design over its limit is reported

When `design_bytes:` is set, the gate SHALL report each open change's
`design.md` that is larger than the limit, naming the file and both sizes.
It SHALL end the step `warned` and SHALL NOT fail the gate on that finding.
`mix gatehouse_openspec.install` SHALL write `design_bytes: 49_152`.

#### Scenario: a large design {#verification/FR-994/S1}
- **WHEN** an open change's `design.md` is 120,000 bytes and `design_bytes:` is 60,000
- **THEN** the step ends `warned` and reports the file with both sizes

#### Scenario: an archived design is not measured {#verification/FR-994/S2}
- **WHEN** a design over the limit sits under `openspec/changes/archive/`
- **THEN** the step reports nothing for it

#### Scenario: an install sets the default limit {#verification/FR-994/S3}
- **WHEN** `mix gatehouse_openspec.install` runs in a project with no `design_bytes:`
- **THEN** `.gatehouse.exs` holds `design_bytes: 49_152`

### Requirement: `verification/FR-1011` — the roadmap is derived from change metadata

A draft SHALL be planned when it holds `design.md`, `tasks.md` and a
contract (or the proposed contract `verification/FR-1024` names), or when
its metadata sets `skip_specs: true` and it holds `tasks.md`, and its
metadata does not read `plan: ready`. A maintenance draft SHALL be a
planned draft with `skip_specs: true`, `origin: agent` and
`blast_radius: contained` that holds a proposal and tasks and no `specs/`
folder or contract.

`mix gatehouse.openspec.roadmap` SHALL print, from the metadata of every
change on the tree read through the product's dialect: waves, where wave 0
holds open changes whose dependencies are all archived and wave n holds
open changes whose latest open dependency is in wave n-1; each change's
state (draft to plan; planned draft waiting for approval; approved and
startable; approved and waiting, naming each open dependency; archived);
its radius, `stream:`, `exclusive:`, `milestone:` and `origin:`. For each
milestone in `openspec: [milestones:]` (a name and what a person sees when
it is reached), it SHALL print the open changes it waits on: those marked
with it and every open change they depend on. `--json` SHALL print the
same as JSON, and `--markdown` as a table. The task SHALL write no file.

#### Scenario: three changes in order {#verification/FR-1011/S1}
- **GIVEN** archived A, approved B depending on A, and draft C depending on B
- **WHEN** the task runs
- **THEN** B is in wave 0 and startable, C is in wave 1 and a draft, A is archived, and no file changed

#### Scenario: a block list of dependencies {#verification/FR-1011/S2}
- **GIVEN** a change whose `depends_on:` is a block list over two lines
- **WHEN** the task runs with `--json`
- **THEN** the output names both dependencies and the same waves as with the same list written on one line

#### Scenario: a milestone {#verification/FR-1011/S3}
- **GIVEN** `milestones: [m1: "a company with its warehouses"]`, open change B marked `milestone: m1`, and open change A that B depends on
- **WHEN** the task runs
- **THEN** m1 is printed with its text, waiting on A and B; once both are archived it is printed as reached

#### Scenario: a maintenance draft {#verification/FR-1011/S4}
- **GIVEN** a draft with `skip_specs: true`, `origin: agent`, a proposal and tasks
- **WHEN** the task runs
- **THEN** the draft is planned and waiting for approval, marked as maintenance

### Requirement: `verification/FR-1012` — a broken dependency graph is a finding

The status check SHALL report a cycle in `depends_on`, naming its
changes in order; a dependency that names no change on the tree or in
the archive index; and, when `openspec: [streams:]` lists the product's
streams, a `stream:` not in the list.

#### Scenario: a cycle {#verification/FR-1012/S1}
- **GIVEN** B depends on C and C depends on B
- **WHEN** the status check runs
- **THEN** it fails naming B and C, and the roadmap puts neither in a wave

#### Scenario: a dangling dependency {#verification/FR-1012/S2}
- **WHEN** a change depends on `155` and no change `155` exists on the tree or in the archive
- **THEN** the status check fails naming the change and `155`

#### Scenario: an archived dependency {#verification/FR-1012/S3}
- **GIVEN** a change that depends on `B`, and `B` archived under a date-prefixed folder and listed in the archive index
- **WHEN** the status check runs
- **THEN** it reports nothing for that dependency

### Requirement: `verification/FR-1002` — a diff that weakens tests is refused

The `Gatehouse.SourceRules.TestIntegrity` rule SHALL refuse, for an agent
actor, a diff whose test files lose more lines matching the assertion
pattern than they gain, and a diff that changes an existing test file while
no implementation file changes: no file under a `lib/` directory, none under the repository's `.githooks/` directory, and none under a `priv/` directory outside its `test*` and `fixtures` entries. For any other actor it SHALL report the same
findings and end the step `warned`. During a merge of the base, the diff
SHALL start from the base's side (`verification/FR-1003`): a test file
equal to it is no change, and every hunk that differs from it SHALL count.

#### Scenario: assertions removed {#verification/FR-1002/S1}
- **WHEN** an agent's diff removes three `assert` lines from a test file and adds one
- **THEN** the step blocks and its finding names the file and both counts

#### Scenario: a test rewritten alone {#verification/FR-1002/S2}
- **WHEN** an agent's diff changes an existing test file and no file under `lib/`
- **THEN** the step blocks and its finding names the test file

#### Scenario: a person's diff {#verification/FR-1002/S3}
- **WHEN** the same diff is committed with `GATEHOUSE_ACTOR` unset
- **THEN** the step reports the finding and ends `warned`

#### Scenario: a priv file changes with its test {#verification/FR-1002/S4}
- **WHEN** an agent's diff changes an existing test file and a file under `priv/`, and no file under `lib/`
- **THEN** the step finds nothing

#### Scenario: no implementation file changes {#verification/FR-1002/S5}
- **WHEN** an agent's diff changes an existing test file and only documents and `priv/` test or fixture files
- **THEN** the step blocks and its finding names the test file

#### Scenario: a hook file changes with its test {#verification/FR-1002/S6}
- **WHEN** an agent's diff changes an existing test file and a file under `.githooks/`, and no file under `lib/`
- **THEN** the step finds nothing

#### Scenario: the base's own rewrite in a merge {#verification/FR-1002/S7}
- **GIVEN** a work branch with a `lib/` commit, and `main` with a commit that removes three assertion lines from a test file and adds one
- **WHEN** the agent merges `main` into the work without committing and the step runs
- **THEN** the step finds nothing

#### Scenario: an assertion the merge drops {#verification/FR-1002/S8}
- **GIVEN** the merge of S7 in progress
- **WHEN** the agent also removes one assertion line that `main`'s side keeps
- **THEN** the step blocks and its finding names the file, one line removed and none added

### Requirement: `verification/FR-1003` — an agent does not edit read-only paths

The `:readonly` step SHALL refuse, for an agent actor, a diff that adds,
changes or deletes a file matching a `readonly:` glob, and SHALL report it for
any other actor. `mix gatehouse.install` SHALL put `.gatehouse.exs` in
`readonly:`.

`GATEHOUSE_ACTOR` SHALL name the actor for every check that asks who is
committing: `agent` for an agent session's diff, `runner` for the loop's
own commits, and unset, or any other value, for a person. Other drafts
read these values from here.

The base ref this step and `verification/FR-1002` and `FR-1004` compare
against SHALL be `mix gatehouse.run --base REF` when given, else the
`base:` setting, else `main`. When the base ref has an upstream (`REF@{upstream}`), the diff SHALL start from the nearer of where HEAD left the ref and where HEAD left the upstream, the one that descends from the other, so commits on either that HEAD already holds are not the work's, whether the local ref is behind its upstream or diverged from it. When HEAD holds both and neither descends from the other, the diff SHALL start from a merge of the two, so the commits of both are not the work's; a merge that conflicts SHALL leave the diff starting where HEAD left the ref. During a merge, HEAD SHALL count `MERGE_HEAD` as its parent, so the merged base's commits are not the work's before the merge commit either. When the current branch is the base branch,
or HEAD is detached at the base commit, the read-only, task-ledger and
test-integrity steps SHALL end `skipped` and say why. A named branch at
the base commit SHALL be checked. The pre-commit hook SHALL refuse a commit whose current branch is the base branch, except a merge commit made by `mix lagrange.land` and a commit by the person actor, and SHALL name a lane or intake branch as the place for the commit.

#### Scenario: the gate config {#verification/FR-1003/S1}
- **WHEN** an agent's diff changes `.gatehouse.exs`
- **THEN** the step blocks and names the path and the glob it matched

#### Scenario: no setting {#verification/FR-1003/S2}
- **WHEN** `readonly:` is absent and the install has not run
- **THEN** the step finds nothing

#### Scenario: a configured base branch {#verification/FR-1003/S3}
- **GIVEN** `base: "develop"`, and a branch cut from `develop` that is behind `main`
- **WHEN** an agent's diff on that branch changes a `readonly:` file that `develop` and `main` hold differently
- **THEN** the step compares against `develop`, blocks, and names `develop` as the base

#### Scenario: the base branch itself {#verification/FR-1003/S5}
- **GIVEN** `base: "develop"` and the current branch `develop`
- **WHEN** an agent stages a change to a `readonly:` file and the gate runs
- **THEN** the read-only, task-ledger and test-integrity steps end `skipped`, each saying the branch is the base

#### Scenario: a base behind its upstream {#verification/FR-1003/S6}
- **GIVEN** a local `main` behind its upstream, and a branch cut from the upstream
- **WHEN** the branch adds one file and a diff check runs against `main`
- **THEN** the check sees only that file, not the commits the upstream gained after `main`

#### Scenario: a base diverged from its upstream {#verification/FR-1003/S7}
- **GIVEN** a local `main` with a commit its upstream lacks, an upstream with a commit `main` lacks, and a branch cut from the upstream
- **WHEN** the branch adds one file and a diff check runs against `main`, or against `origin/main` with `--base`
- **THEN** the check sees only that file

#### Scenario: a branch that merged both sides of a diverged base {#verification/FR-1003/S8}
- **GIVEN** a local `main` with a commit its upstream lacks, an upstream with a commit `main` lacks, and a branch that merged both
- **WHEN** the branch adds one file and a diff check runs against `main`
- **THEN** the check sees only that file, not the commits of either side

#### Scenario: a commit on the local base branch is refused {#verification/FR-1003/S9}
- **GIVEN** a checkout on `main`, the base branch, and a staged draft change or an approval
- **WHEN** an agent or orchestrator actor commits
- **THEN** the pre-commit hook refuses, names `main` as the base branch and names a lane or intake branch as the place for the commit

#### Scenario: a land merge and a person's commit pass {#verification/FR-1003/S10}
- **GIVEN** a checkout on `main`
- **WHEN** `mix lagrange.land` makes its merge commit, or the person actor commits
- **THEN** the hook lets both through

### Requirement: `verification/FR-1004` — a change's task list keeps its tasks

The `Gatehouse.OpenSpec.TaskLedger` check SHALL refuse, for an agent actor,
a change whose `tasks.md` lost a task or changed a task's text since the
base ref, and a task ticked in the diff without each line
`tick_requires:` names.

#### Scenario: a task deleted {#verification/FR-1004/S1}
- **WHEN** an agent's diff removes task 2.3 from a change's `tasks.md`
- **THEN** the check blocks and names the change and the task

#### Scenario: a tick without its evidence {#verification/FR-1004/S2}
- **WHEN** `tick_requires:` names `Caught-by:` and an agent's diff ticks a task with no such line
- **THEN** the check blocks and names the task and the missing line

### Requirement: `verification/FR-1005` — a gate run names its base and prints its results

`mix gatehouse.run GATE --base REF` SHALL run GATE with REF as the base
ref of `verification/FR-1003`. `--json` SHALL print one JSON line per step
result, as each lands, holding the step's name, its status, its findings
(file, line, message) and the step's fix.

#### Scenario: a named base {#verification/FR-1005/S1}
- **GIVEN** `base: "develop"`
- **WHEN** `mix gatehouse.run precommit --base release` runs
- **THEN** the read-only step compares against `release`

#### Scenario: results as JSON {#verification/FR-1005/S2}
- **WHEN** `mix gatehouse.run precommit --json` runs and `format` fails
- **THEN** one JSON line names `format` with status `failed`, each finding's file, line and message, and the step's fix

### Requirement: `verification/FR-1105` - id_next reserves the ids it prints for the asking branch

`mix gatehouse.openspec.id_next` SHALL record each id it prints, with
the current branch, the worktree and the time, in a file under the
checkout's common git directory that every worktree shares and nothing
commits, and SHALL NOT print an id reserved there, by its own branch
or another. It SHALL read and write the file under an exclusive lock,
so concurrent calls print distinct ids. A reservation SHALL end when
its id is declared on the base branch or its branch no longer exists.
With `--peek` it SHALL print the next ids and record nothing.

#### Scenario: two worktrees in turn {#verification/FR-1105/S1}
- **GIVEN** a fixture repository with a `verification` spec whose highest id is `verification/FR-010`, and two linked worktrees on branches `a` and `b`
- **WHEN** `id_next verification` runs in `a`, then in `b`, then in `a` again
- **THEN** `a` gets `verification/FR-011`, `b` gets `verification/FR-012`, and `a` then gets `verification/FR-013`

#### Scenario: a reservation ends {#verification/FR-1105/S2}
- **GIVEN** the fixture of S1 after `a` and `b` asked once each
- **WHEN** the worktree of `b` is removed and branch `b` deleted, then `id_next verification` runs in a third worktree on branch `c`
- **THEN** `c` gets `verification/FR-012`, and the reservation file no longer lists `b`

#### Scenario: concurrent calls {#verification/FR-1105/S3}
- **GIVEN** the fixture of S1 with eight worktrees on eight branches
- **WHEN** `id_next verification` runs in all eight at once
- **THEN** the eight printed ids are distinct

#### Scenario: a peek reserves nothing {#verification/FR-1105/S4}
- **GIVEN** the fixture of S1 before any call
- **WHEN** `id_next verification --peek` runs in `a`, then `id_next verification` runs in `b`
- **THEN** both print `verification/FR-011`, and the reservation file lists it for `b` only

### Requirement: `verification/FR-1081` - a relative link in an agent-read doc resolves to a file

With `docs: [links:]` in `.gatehouse.exs`, every relative markdown link
(`[text](target)`, `![alt](target)` and a reference definition
`[ref]: target`) in a file the globs match SHALL name a path the
repository lists, as a tracked or untracked but not ignored file, or a
directory holding one. The target is read relative to the doc's own
directory, without its `#anchor` and `?query`, and percent-decoded. A
finding names the doc, the line and the target. The check SHALL skip a
target with a scheme (`http:`, `https:`, `mailto:`), a link inside a
fenced code block or an inline code span, and a link in an HTML comment.
A glob that matches no file is a finding of the dead-path check.

#### Scenario: a link to a missing file fails {#verification/FR-1081/S1}
- **GIVEN** a fixture repository whose `docs/agents/a.md` links `../METHODOLOGY.md`, which no listing holds, and `b.md` in the same directory, which exists
- **WHEN** the `doc_links` check reads the repository
- **THEN** it reports one finding, `docs/agents/a.md` at the line of the first link, naming `../METHODOLOGY.md`, and none for `b.md`

#### Scenario: text that is not a relative link is skipped {#verification/FR-1081/S2}
- **GIVEN** a doc with an `https:` link, a `mailto:` link, a link inside a fenced block, a link inside an inline code span and a link inside an HTML comment, each to a path that does not exist
- **WHEN** the check reads it
- **THEN** it reports nothing

#### Scenario: a directory resolves and an ignored file does not {#verification/FR-1081/S3}
- **GIVEN** a doc linking `../../packages/x` (a directory holding a tracked file) and `../../_build/log.md` (a file the repository ignores)
- **WHEN** the check reads it
- **THEN** it reports the ignored file and not the directory

### Requirement: `verification/FR-1082` - an anchor names a heading of its target

A link with an `#anchor` to a markdown file, or `#anchor` alone for the
doc itself, SHALL name a heading of that file, by the slug GitHub gives
it: lower-cased, punctuation other than hyphens and underscores dropped,
spaces turned into hyphens, a repeated slug suffixed `-1`, `-2`, in the
order of the headings. Headings inside a fenced code block do not count.
An anchor into a file that is not markdown is not read.

#### Scenario: an anchor with no heading fails {#verification/FR-1082/S1}
- **GIVEN** `skills.md` linking `methodology.md#when-it-is-stuck`, and `methodology.md` existing with no heading of that slug
- **WHEN** the check reads the repository
- **THEN** it reports the link with the anchor named, and the same link passes once the heading `## When it is stuck` exists

#### Scenario: slugs follow the rules of the host {#verification/FR-1082/S2}
- **GIVEN** a target with the headings `## A, B: c_d`, `## Same`, `## Same` and, inside a fenced block, `## Hidden`
- **WHEN** links to `#a-b-c_d`, `#same`, `#same-1`, `#same-2` and `#hidden` are read
- **THEN** only `#same-2` and `#hidden` are reported

#### Scenario: an in-page anchor and a non-markdown target {#verification/FR-1082/S3}
- **GIVEN** a doc linking `#missing` and `#present` (a heading of its own) and `lib/a.ex#L10`, which exists
- **WHEN** the check reads it
- **THEN** it reports `#missing` only

### Requirement: `verification/FR-1083` - the gate reads the changed docs, and every doc when a target may be gone

The `doc_links` step SHALL fail its gate on any finding of FR-1081 or
FR-1082. In `precommit` it SHALL read the changed docs the globs match,
and every doc when a changed path no longer exists; with no such path it
SHALL skip. In `prepush`, in `--all` runs and in `openspec.check` it SHALL
read every doc. Its fix names the finding's file and line.

#### Scenario: only a changed doc is read {#verification/FR-1083/S1}
- **GIVEN** a diff that changes one doc under `docs/agents/` and no deleted path, while another unchanged doc holds a broken link
- **WHEN** `Ops.DiffScope` plans the step
- **THEN** it runs on the changed doc alone and does not report the other doc

#### Scenario: a deleted target runs the step whole {#verification/FR-1083/S2}
- **GIVEN** a diff that deletes `packages/x/usage-rules.md`, which an unchanged doc links
- **WHEN** `Ops.DiffScope` plans the step
- **THEN** it runs on every doc and reports the unchanged doc's link

#### Scenario: a clean tree passes whole {#verification/FR-1083/S3}
- **GIVEN** this repository at the commit that lands the change
- **WHEN** `mix gatehouse.step doc_links --all` runs
- **THEN** it exits 0 with no finding, and `mix prepush` lists the step

### Requirement: `verification/FR-1106` - each refusal outside a gate run is recorded

Each refusal of the `commit-msg` and `pre-commit` hooks, `mix
gatehouse.openspec.approve`, `mix gatehouse.openspec.status`, `mix
gatehouse.openspec.ids` and the gatehouse-openspec plugin's hooks SHALL
append one row to a friction ledger under the checkout's common git
directory, beside the catch ledger, that every worktree shares and
nothing commits. A row SHALL hold the time, the source, the refusal
key, the branch, the head commit and the fix line, and SHALL NOT hold
the refused command, message or file content. A failure to write the
row SHALL NOT change the refusal or its exit status.

#### Scenario: a refused commit is recorded {#verification/FR-1106/S1}
- **GIVEN** a fixture repository with the shipped hooks, on branch `lane`
- **WHEN** a commit is refused by the `commit-msg` hook for a placeholder subject
- **THEN** the friction ledger gains one row with source `commit-msg`, branch `lane` and the head commit, and the row does not contain the subject

#### Scenario: an approve refusal is recorded {#verification/FR-1106/S2}
- **GIVEN** a fixture tree with an in-progress change
- **WHEN** `mix gatehouse.openspec.approve` refuses it
- **THEN** the friction ledger gains one row with source `approve` and the refusal's key

#### Scenario: an unwritable ledger changes nothing {#verification/FR-1106/S3}
- **GIVEN** the fixture of S1 with the ledger's directory not writable
- **WHEN** the commit of S1 is attempted
- **THEN** it is refused with the same output and exit status as with a writable ledger

### Requirement: `verification/FR-1107` - a report lists the top causes of friction

`mix gatehouse.report --friction` SHALL read the friction ledger and the
`failed` rows of the catch ledger within a window, 7 days unless
`--since DAYS` says otherwise, and print one line per key: its count,
the number of distinct branches, the number of repeats on the same head
and the fix line, ordered by count and then repeats. With `--transcripts
DIR` it SHALL also count the error results in the session files under
DIR that match a row of a fixed pattern table, and print each pattern's
count, zero included. It SHALL change no gate and no ledger.

#### Scenario: causes ranked by count {#verification/FR-1107/S1}
- **GIVEN** a fixture friction ledger with five `commit-msg` rows on two branches, two of them on one head, and three `approve` rows, and a catch ledger with four failed `precommit/format` rows
- **WHEN** `mix gatehouse.report --friction` runs
- **THEN** it prints `commit-msg` first with count 5, 2 branches and 1 repeat, then `precommit/format` with 4, then `approve` with 3

#### Scenario: the window {#verification/FR-1107/S2}
- **GIVEN** the fixture of S1 with two more `approve` rows dated 10 days ago
- **WHEN** it runs without `--since`, then with `--since 14`
- **THEN** `approve` has count 3, then 5

#### Scenario: harness refusals from session files {#verification/FR-1107/S3}
- **GIVEN** a directory of fixture session files holding two refused edits of an unread file and one blocked `sleep`
- **WHEN** it runs with `--transcripts` naming that directory
- **THEN** it prints the edit pattern with 2, the `sleep` pattern with 1, every other pattern with 0, and no text from the session files

### Requirement: `verification/FR-1050` - the commit hook grades the repository the commit names

The plugin's `PreToolUse` hook on `Bash` SHALL find, for each `git`
invocation in the command whose subcommand is `commit`, the directory
that invocation commits in: its `-C` options applied in order, each
relative to the one before, as git applies them, starting from the
directory the last `cd DIR` earlier in the command moved to, else from
the tool input's `cwd`. A `-C` or `cd` path naming `$NAME` or `${NAME}`
SHALL be expanded from an assignment `NAME=value` (or `export
NAME=value`) earlier in the command, else from `HOME`. A commit whose
directory still holds `$`, `$(` or a backquote after that SHALL be
refused, the refusal naming the unexpanded path and `git -C <absolute
path> commit` as the form to use. It SHALL grade each other directory's
nearest checkout holding a `.gatehouse.exs`, and SHALL pass a commit whose
directory has none, whatever the session's `cwd` holds. A command naming
no `git commit` SHALL pass without grading.

#### Scenario: a commit into another checkout {#verification/FR-1050/S1}
- **GIVEN** a session whose `cwd` is a directory with no `.gatehouse.exs`, and a gated fixture checkout W whose gate fails
- **WHEN** the hook receives `git -C W commit -m x`
- **THEN** it blocks with W's gate report

#### Scenario: the session's checkout is not graded for another's commit {#verification/FR-1050/S2}
- **GIVEN** a session whose `cwd` is gated checkout A whose gate fails, and an ungated directory U
- **WHEN** the hook receives `git -C U commit -m x`
- **THEN** it passes, and A's gate did not run

#### Scenario: chained -C options {#verification/FR-1050/S3}
- **GIVEN** a gated fixture checkout at `R/w` whose gate fails
- **WHEN** the hook receives `git -C R -C w commit -m x`
- **THEN** it blocks with the gate report of `R/w`

#### Scenario: a cd earlier in the command moves the commit {#verification/FR-1050/S4}
- **GIVEN** a session whose `cwd` is gated checkout A whose gate fails, and a gated checkout K whose gate passes
- **WHEN** the hook receives `cd K && git commit -m x`
- **THEN** it passes, and A's gate did not run

#### Scenario: a variable assigned in the command is expanded {#verification/FR-1050/S5}
- **GIVEN** the checkouts of S4
- **WHEN** the hook receives `W=K; git -C "$W" commit -m x`, and then `git -C "${W}" commit -m x` with `W=K` exported earlier in the same command
- **THEN** both pass, and A's gate did not run

#### Scenario: a path the hook cannot expand is refused {#verification/FR-1050/S6}
- **GIVEN** a session whose `cwd` is gated checkout A whose gate passes
- **WHEN** the hook receives `git -C "$UNSET_DIR" commit -m x`, and then `git -C "$(pwd)" commit -m x`
- **THEN** it blocks both, each refusal naming the unexpanded path and `git -C <absolute path> commit`, and A's gate did not run

### Requirement: `verification/FR-1051` - the post-edit test runs with its checkout's deps

The plugin's `SessionStart` hook SHALL record in its stamp, beside the
lock's hash and `MIX_ENV`, the `MIX_DEPS_PATH` and `MIX_BUILD_PATH` the
preparation ran with, or that none was set. The `PostToolUse` test hook
SHALL run `mix test` for an edited test file with the paths its
checkout's stamp records, and with its own environment unchanged when
the checkout holds no stamp.

#### Scenario: a recorded deps path {#verification/FR-1051/S1}
- **GIVEN** a checkout prepared with `MIX_DEPS_PATH` set to a fixture deps directory, and a `mix` stub that records its environment
- **WHEN** an edit to a test file of that checkout runs the hook from an environment without `MIX_DEPS_PATH`
- **THEN** the stub ran with `MIX_DEPS_PATH` set to the fixture deps directory

#### Scenario: no stamp {#verification/FR-1051/S2}
- **GIVEN** an unprepared checkout and the stub of S1
- **WHEN** the hook runs with `MIX_DEPS_PATH=/tmp/d` in its environment
- **THEN** the stub ran with `MIX_DEPS_PATH=/tmp/d`

### Requirement: `verification/FR-1052` - no hook guards paths by command text

The plugin SHALL ship no hook that refuses a tool call because a path
or a word appears in a command's text; the `readonly` step over the
diff (`verification/FR-1003`) is the path guard. `mix
gatehouse.hooks.check` SHALL run each `PreToolUse` hook whose matcher
matches `Bash` in the project's and the user's Claude settings and in
the enabled plugins, with a fixed corpus of read-only commands that name
each `readonly:` path and each word of a write verb inside a longer
word, each with a 10 s bound, and SHALL fail naming each hook and input
the hook refuses. `docs/agents/conventions.md` SHALL state the
workarounds for a third-party hook the check names.

#### Scenario: the plugin's own hooks pass the corpus {#verification/FR-1052/S1}
- **GIVEN** a fixture project whose only hooks are the plugin's, and a `readonly:` glob `openspec/specs/**`
- **WHEN** `mix gatehouse.hooks.check` runs
- **THEN** it passes and names the corpus inputs it ran

#### Scenario: a hook that reads command text {#verification/FR-1052/S2}
- **GIVEN** the fixture of S1 plus a project hook that refuses any command containing `openspec/specs`
- **WHEN** the check runs
- **THEN** it fails naming that hook and the input `cat openspec/specs/verification/spec.md`

### Requirement: `verification/FR-1076` - a repository counts how often sessions read its agent docs

`mix gatehouse.docs_reads [--since <date>]` SHALL count, per file and per
section, the reads that Claude Code sessions of the repository made of
the files `.gatehouse.exs` names under `docs:` and of
`openspec/specs/*/spec.md`, and how many of them read the whole file. A
read SHALL be a `Read` call, or a shell `cat`, `head` or `sed -n` naming
the file. It SHALL read the transcripts under each directory of
`$CLAUDE_CONFIG_DIR/projects` (default `~/.claude/projects`) and of every
`--projects` flag whose name starts with the repository's escaped path,
SHALL print a table, and SHALL write nothing and never fail.

#### Scenario: reads from two config dirs {#verification/FR-1076/S1}
- **GIVEN** a fixture transcript with two `Read` calls of `docs/agents/testing.md` under one projects dir and one `sed -n 1,20p` of it under a second dir passed with `--projects`
- **WHEN** the task runs
- **THEN** it prints three reads of that file, two of them whole

#### Scenario: another repository's sessions {#verification/FR-1076/S2}
- **WHEN** a transcript directory's name starts with another repository's escaped path
- **THEN** its reads are not counted

### Requirement: `verification/FR-1069` - the derived contract is generated in any product

`mix gatehouse.openspec.ash_sync` SHALL derive the sidecars of
`verification/FR-074` from the Ash domains that the project's own OTP apps
list under `ash_domains`. A domain's capability SHALL be the one
`openspec: [ash_sync: [capabilities:]]` maps it to, else the last segment
of its module name in kebab case. The count of actions with no
description SHALL be held against the file `ash_sync: [ceiling:]` names,
and with no such setting SHALL be printed and SHALL NOT fail. The task's
code SHALL name no product.

#### Scenario: a domain's capability comes from its name or the setting {#verification/FR-1069/S1}
- **GIVEN** a fixture project with the domain `Shop.SalesOrders`
- **WHEN** the sync runs with no mapping, then with `capabilities: %{Shop.SalesOrders => "sales"}`
- **THEN** it writes `openspec/specs/sales-orders/contract.md` the first time and `openspec/specs/sales/contract.md` the second

#### Scenario: no ceiling setting {#verification/FR-1069/S2}
- **GIVEN** a fixture domain with one action that has no description, and no `ceiling:` setting
- **WHEN** `--check` runs on sidecars that match the DSL
- **THEN** it passes and prints a count of one

#### Scenario: the platform checks its own sidecars {#verification/FR-1069/S3}
- **WHEN** `mix gatehouse.openspec.ash_sync --check` runs in the Lagrange workspace on a clean checkout
- **THEN** it passes

### Requirement: `verification/FR-1070` - a change folder holds only the files the process reads

`Gatehouse.OpenSpec.ChangeFiles` SHALL fail on each file under an open
change that is not named `.openspec.yaml`, `contract.yaml` or
`.baseline.json`, does not have an allowed extension, and is not under an
allowed directory, naming the file. The allowed extensions SHALL default
to `.md`, `.tsv`, `.txt`, `.png`, `.jpg`, `.svg` and `.html`, and the
allowed directories to `contract`, `proposed`, `scr`, `evidence`, `spike`
and `measurements`; `openspec: [change_files:]` SHALL add to either list.
Archived changes SHALL NOT be read.

#### Scenario: a stray source file {#verification/FR-1070/S1}
- **WHEN** an open change holds `notes.ex` beside its `proposal.md`
- **THEN** the check fails naming `notes.ex`

#### Scenario: files the process reads {#verification/FR-1070/S2}
- **WHEN** an open change holds `contract/orders_test.exs`, `evidence/run.log`, `proposed/contract.yaml` and `specs/sales/spec.md`
- **THEN** the check passes

#### Scenario: a product adds an extension {#verification/FR-1070/S3}
- **GIVEN** `change_files: [extensions: [".csv"]]`
- **WHEN** an open change holds `rates.csv`
- **THEN** the check passes

### Requirement: `verification/FR-1071` - a dated incident leaves the living spec for a pointer

`mix gatehouse.openspec.evidence` SHALL find each paragraph of a living
spec's requirement that carries no normative keyword and either a dated
marker (`MEASURED`, `REPORTED` or `OBSERVED` with an ISO date) or the
name of an archived change, and whose text an archived delta holds. It
SHALL replace that paragraph with one `Evidence:` line linking that
delta. A paragraph that no archived delta holds SHALL be left and
reported. `--check` SHALL fail naming each paragraph it would move, and
each `Evidence:` line whose link does not resolve, and SHALL change no
file.

#### Scenario: an incident paragraph becomes a pointer {#verification/FR-1071/S1}
- **GIVEN** a requirement paragraph reading `MEASURED 2026-09-07: p95 was 840 ms` that the archived change `2026-09-07-cache-reads` holds
- **WHEN** the task runs
- **THEN** the paragraph is replaced by an `Evidence:` line linking that change's delta, and the requirement's normative text is unchanged

#### Scenario: a paragraph no archive holds {#verification/FR-1071/S2}
- **WHEN** a dated paragraph matches no archived delta
- **THEN** the task leaves it and names it

#### Scenario: check mode reads only {#verification/FR-1071/S3}
- **WHEN** `--check` runs over a spec holding one movable paragraph and one `Evidence: .` line
- **THEN** it fails naming both and no file changes

### Requirement: `verification/FR-1072` - every living requirement and scenario has an anchor

`mix gatehouse.openspec.hygiene` SHALL give each requirement heading of a
living spec that has no id the next free id of its capability from
`Gatehouse.OpenSpec.IdNext`, and each scenario heading with no anchor the
next `{#<id>/S<n>}` of its requirement. `--check` SHALL fail naming each
heading it would change, and SHALL change no file. It SHALL report,
without failing, a requirement with more than five normative sentences as
`Gatehouse.OpenSpec.ObligationLock` counts them.

#### Scenario: an unanchored scenario takes the next number {#verification/FR-1072/S1}
- **GIVEN** a requirement whose scenarios are anchored `S1` and `S2` and a third is not
- **WHEN** the task runs
- **THEN** the third heading ends `{#<id>/S3}` and no other line changes

#### Scenario: check mode reads only {#verification/FR-1072/S2}
- **WHEN** `--check` runs over a spec with one requirement heading with no id
- **THEN** it fails naming the heading and the file is unchanged

#### Scenario: a long requirement is reported {#verification/FR-1072/S3}
- **WHEN** a requirement holds six sentences with `SHALL`
- **THEN** the task names it and passes

### Requirement: `verification/FR-1073` - a change says whether it can be archived

`mix gatehouse.openspec.archive_ready <change>` SHALL exit 0 only when:
every task of the change is ticked; `openspec validate --strict` passes
for it; each MODIFIED or REMOVED requirement title exists in the living
spec; no ADDED title exists there already; no SCR under the change is
undecided; and `Gatehouse.OpenSpec.TaskLedger` finds no ticked task without
its required notes. Otherwise it SHALL exit 1 and print each reason. A
MODIFIED title that an unarchived change ADDs SHALL be reported naming that
change as the one to archive first. With `--verify` it SHALL also run the
task `archive_ready: [verify:]` names and fail on its non-zero exit; with
no such setting `--verify` SHALL fail saying so.

#### Scenario: a ready change {#verification/FR-1073/S1}
- **WHEN** a fixture change has every task ticked with its notes, validates, and modifies a title the living spec holds
- **THEN** the task exits 0

#### Scenario: a title that is not there yet {#verification/FR-1073/S2}
- **GIVEN** change `b` modifies a requirement that unarchived change `a` adds
- **WHEN** the task runs for `b`
- **THEN** it exits 1 naming the title and `a` as the change to archive first

#### Scenario: verify with no grader set {#verification/FR-1073/S3}
- **WHEN** `--verify` runs with no `archive_ready: [verify:]` setting
- **THEN** it exits 1 saying no grader is set

### Requirement: `verification/FR-1074` - a tick's notes have a shape, or the task says it has no behaviour

When `tick_requires:` names lines, `Gatehouse.OpenSpec.TaskLedger` SHALL
also refuse a required note that does not read
`<path>[:<line>] -- <what>` with a path that exists in the working tree,
naming the task and the note. A task line holding
`{no-behavior: <reason>}` with a non-empty reason SHALL need none of the
required notes. A marker with an empty reason, or one that does not close
on its line, SHALL be refused.

#### Scenario: a note with no path {#verification/FR-1074/S1}
- **WHEN** the diff ticks a task whose `Fault-injection:` note reads `dropped the guard`
- **THEN** the ledger names the task and the note

#### Scenario: an opt-out with a reason {#verification/FR-1074/S2}
- **WHEN** the diff ticks `- [x] 2.1 Reword the guide {no-behavior: docs only}` with no notes
- **THEN** the ledger finds nothing for it

#### Scenario: an opt-out with no reason {#verification/FR-1074/S3}
- **WHEN** the diff ticks a task holding `{no-behavior: }`
- **THEN** the ledger names the task

### Requirement: `verification/FR-1075` - the examples lints run in any product

`lagrange_engine` SHALL ship `lagrange.engine.lint.examples`,
`lagrange.engine.lint.tautology` and `lagrange.engine.lint.max_runs`, and
`lagrange_test_kit` SHALL ship `lagrange_test_kit.untested_actions`. Each
SHALL read the apps of the Mix project it runs in, their `ash_domains`,
and each app's `lib/` and `test/`, and SHALL take a ceiling only from a
`--ceiling <path>` flag. With no ceiling a task SHALL print its count and
pass. No task's code SHALL name a product.

#### Scenario: a project with no axonn paths {#verification/FR-1075/S1}
- **GIVEN** a fixture umbrella with the app `shop`, one domain with a write action no test calls, and no ceiling flag
- **WHEN** `lagrange_test_kit.untested_actions` runs
- **THEN** it prints a count of one naming the domain, the function and the action, and passes

#### Scenario: a ceiling flag holds the count {#verification/FR-1075/S2}
- **GIVEN** the same fixture and a ceiling file holding `0`
- **WHEN** the task runs with `--ceiling` naming that file
- **THEN** it fails naming the count and the file

#### Scenario: the tautology lint finds the product's companions {#verification/FR-1075/S3}
- **GIVEN** a fixture app with an `ensures` check that calls the action it checks, in a companion under `apps/shop/test/`
- **WHEN** `lagrange.engine.lint.tautology` runs with no flags
- **THEN** it fails naming that check

### Requirement: `verification/FR-1158` - id_next claims each id on the shared remote

`mix gatehouse.openspec.id_next` SHALL claim each id it prints by
creating `refs/ids/<capability>/<FR-n>` on the configured remote with a
push that does not force, SHALL NOT print an id whose ref already exists
there, whoever made it, and SHALL keep `gatehouse/ids.tsv` as the local
cache. With `--claim ID...` it SHALL claim the ids given and fail on a
taken one, naming the holder and the next free id. It SHALL delete the
ref of an id the base branch declares. When the remote is not
configured or does not answer, it SHALL print the ids from the local
file, warn on stderr, and exit 0.

#### Scenario: two clones in turn {#verification/FR-1158/S1}
- **GIVEN** a bare remote and two clones of it, `a` and `b`, whose highest `verification` id is `verification/FR-010`
- **WHEN** `id_next verification` runs in `a`, then in `b`
- **THEN** `a` gets `verification/FR-011`, `b` gets `verification/FR-012`, and the remote holds `refs/ids/verification/FR-011` and `FR-012`

#### Scenario: a lost race takes the next number {#verification/FR-1158/S2}
- **GIVEN** the fixture of S1, and the ref for `verification/FR-011` created on the remote by `b` after `a` listed the remote
- **WHEN** `a` claims `verification/FR-011`
- **THEN** the push is rejected, `a` claims `verification/FR-012` instead, and prints only that

#### Scenario: an unreachable remote does not block {#verification/FR-1158/S3}
- **GIVEN** the fixture of S1 with the remote path removed
- **WHEN** `id_next verification` runs in `a`
- **THEN** it prints `verification/FR-011`, warns that claims are not shared, exits 0, and `ids.tsv` lists the id

#### Scenario: a declared id frees its ref {#verification/FR-1158/S4}
- **GIVEN** the fixture of S1 after `a` claimed `verification/FR-011` and the base branch then declared it
- **WHEN** `id_next verification` runs in `b`
- **THEN** `b` gets `verification/FR-012` and the remote no longer holds `refs/ids/verification/FR-011`

#### Scenario: a hand-picked id {#verification/FR-1158/S5}
- **GIVEN** the fixture of S1 after `b` claimed `verification/FR-011`
- **WHEN** `a` runs `id_next --claim verification/FR-011`, then `id_next --claim verification/FR-020`
- **THEN** the first fails naming `b` and `verification/FR-012`, and the second succeeds and creates `refs/ids/verification/FR-020`

#### Scenario: a loop checkout has a server remote {#verification/FR-1158/S6}
- **GIVEN** a loop account whose checkout, or whose prepush clone, has only `origin` or a `server` remote at another URL
- **WHEN** the `loop_host` role converges twice
- **THEN** the first run adds or re-points `server` to the repository's mirror path and the second changes nothing

#### Scenario: a peek lists remote claims {#verification/FR-1158/S7}
- **GIVEN** the fixture of S1 after `b` claimed `verification/FR-011`
- **WHEN** `a` runs `id_next verification --peek`
- **THEN** it shows `verification/FR-012` and creates no ref and no row

### Requirement: `verification/FR-1159` - the lane protocol tells every role to run id_next

`lagrange-lane-protocol`, the skill every role prompt names, SHALL have
a section that tells the agent to run `mix gatehouse.openspec.id_next
CAPABILITY` before it writes a new requirement id, never to pick one by
hand, and to run `mix gatehouse.openspec.id_next --claim ID` for an id
it already wrote. The installed copies for Claude and Cursor SHALL
carry the same text.

#### Scenario: the protocol names the command {#verification/FR-1159/S1}
- **GIVEN** the shipped `lagrange-lane-protocol` skill
- **WHEN** its text is read
- **THEN** it holds a requirement-ids section naming `mix gatehouse.openspec.id_next` and `--claim`

#### Scenario: installed copies agree {#verification/FR-1159/S2}
- **GIVEN** the skills installed for Claude and for Cursor into a scratch project
- **WHEN** each `lagrange-lane-protocol` is read
- **THEN** both hold the section of S1

#### Scenario: the loop prompt reaches the protocol {#verification/FR-1159/S3}
- **GIVEN** a coder, a planner and a reviewer `RolePrompt`
- **WHEN** each renders
- **THEN** each holds the line `Follow lagrange-lane-protocol.`

### Requirement: `verification/FR-1160` - precommit flags a new id nobody reserved

`precommit` SHALL run a step that finds each requirement id the branch
adds against the base ref and reports a finding for each id that has no
reservation row for this branch in `ids.tsv` and no ref on the remote,
and for each id whose ref another branch holds. Each finding SHALL name
the fix command, `mix gatehouse.openspec.id_next --claim <id>` or the
next free id. An id the base already declares SHALL NOT be reported. A
finding SHALL block only an agent whose remote answers; for any other
actor, a clone with no remote, or an unreachable remote it SHALL be
advisory.

#### Scenario: a hand-picked id {#verification/FR-1160/S1}
- **GIVEN** a branch whose change adds `verification/FR-011` and no reservation exists
- **WHEN** the step runs
- **THEN** it reports one finding that names `mix gatehouse.openspec.id_next --claim verification/FR-011`

#### Scenario: a reserved id {#verification/FR-1160/S2}
- **GIVEN** the branch of S1 after `id_next verification` printed `verification/FR-011` for it
- **WHEN** the step runs
- **THEN** it reports nothing

#### Scenario: another branch holds the id {#verification/FR-1160/S3}
- **GIVEN** the remote holds `refs/ids/verification/FR-011` made by another branch, and this branch adds the same id
- **WHEN** the step runs
- **THEN** the finding names the other branch and the next free id

#### Scenario: an id already on the base {#verification/FR-1160/S4}
- **GIVEN** a branch whose change MODIFIES `verification/FR-011`, which the base declares
- **WHEN** the step runs
- **THEN** it reports nothing

#### Scenario: no remote answers {#verification/FR-1160/S5}
- **GIVEN** the branch of S1 and an unreachable remote
- **WHEN** the step runs
- **THEN** the finding is advisory and the step exits 0

#### Scenario: a person, or a clone with no remote {#verification/FR-1160/S6}
- **GIVEN** the branch of S1, run by a person, or by an agent in a clone with no remote
- **WHEN** the step runs
- **THEN** the finding is advisory and the step exits 0

### Requirement: `verification/FR-1162` - a subagent's Bash commands run as the agent actor

The plugin's `PreToolUse` hook for `Bash` SHALL, when its input holds a non-empty `agent_id`, print a `hookSpecificOutput` whose `updatedInput` is the input's `tool_input` with `command` prefixed by `export GATEHOUSE_ACTOR=agent; `, and SHALL set no `permissionDecision`. When the input holds no `agent_id` it SHALL print nothing, so the main session's commands are unchanged.

#### Scenario: a subagent's command runs as the agent {#verification/FR-1162/S1}
- **GIVEN** an input with `agent_id` and the command `printenv GATEHOUSE_ACTOR`
- **WHEN** the hook runs and `bash` runs the output's `updatedInput.command` with `GATEHOUSE_ACTOR` unset
- **THEN** it prints `agent`

#### Scenario: the main session is untouched {#verification/FR-1162/S2}
- **GIVEN** an input with no `agent_id`
- **WHEN** the hook runs
- **THEN** it prints nothing and exits 0

#### Scenario: other input fields and the decision are kept {#verification/FR-1162/S3}
- **GIVEN** an input with `agent_id` and a `tool_input` holding `command` and `description`
- **WHEN** the hook runs
- **THEN** `updatedInput.description` equals the original and the output holds no `permissionDecision`

### Requirement: `verification/FR-1163` - the actor hook never fails a command

The hook SHALL exit 0 and print nothing when its input is not valid JSON, when `command` is not a string, or when the command already starts with `export GATEHOUSE_ACTOR=agent; `.

#### Scenario: malformed input passes through {#verification/FR-1163/S1}
- **WHEN** the hook receives `not json` and an input whose `command` is a number
- **THEN** it prints nothing and exits 0

#### Scenario: a prefixed command is not prefixed twice {#verification/FR-1163/S2}
- **GIVEN** an input with `agent_id` whose command starts with `export GATEHOUSE_ACTOR=agent; `
- **WHEN** the hook runs
- **THEN** it prints nothing and exits 0

### Requirement: `verification/FR-1161` - an edited Elixir file is formatted

The plugin's `PostToolUse` hook for `Edit`, `Write` and `MultiEdit` SHALL run `mix format` on an edited `.ex`, `.exs`, `.heex` or `.leex` file that lies under a directory holding `.gatehouse.exs`, from that directory, with the deps and build paths its checkout's stamp records (`verification/FR-1051`). It SHALL run nothing for any other file, SHALL compile and test nothing, and SHALL exit 0 whether or not the format succeeds, reporting a failure on stderr.

#### Scenario: an Elixir file is formatted {#verification/FR-1161/S1}
- **GIVEN** a gated checkout and a `mix` stub that records its arguments and working directory
- **WHEN** the hook receives an edit to an `.ex` file of that checkout
- **THEN** the stub ran `format` with that file from the checkout root, and the hook exited 0

#### Scenario: another file type is skipped {#verification/FR-1161/S2}
- **GIVEN** the checkout and stub of S1
- **WHEN** the hook receives an edit to a `.md` file of that checkout
- **THEN** the stub did not run, and the hook exited 0

#### Scenario: a file outside a gated root is skipped {#verification/FR-1161/S3}
- **GIVEN** an `.ex` file under no directory holding `.gatehouse.exs`
- **WHEN** the hook receives an edit to it
- **THEN** the stub did not run, and the hook exited 0

#### Scenario: the stamp's deps path is used {#verification/FR-1161/S4}
- **GIVEN** a checkout prepared with `MIX_DEPS_PATH` set to a fixture deps directory
- **WHEN** the hook receives an edit to an `.ex` file of that checkout from an environment without `MIX_DEPS_PATH`
- **THEN** the stub ran with `MIX_DEPS_PATH` set to the fixture deps directory

#### Scenario: a format failure does not block {#verification/FR-1161/S5}
- **GIVEN** a stub whose `format` exits 1 with a message
- **WHEN** the hook receives an edit to an `.ex` file of the checkout
- **THEN** the hook exited 0 and the message is on stderr

### Requirement: `verification/FR-1053` - the text step and the commit-msg hook share one Cyrillic class

`Gatehouse.Text` SHALL hold the one list of Cyrillic code point ranges:
the blocks Cyrillic, Cyrillic Supplement, Cyrillic Extended-A, B and C
(U+0400-U+052F, U+2DE0-U+2DFF, U+A640-U+A69F, U+1C80-U+1C8F). The `text`
step's matcher (`verification/FR-1040`) SHALL be built from that list.
The commit-msg helper `packages/gatehouse/priv/githooks/commit-msg-text`
(`verification/FR-1041`) SHALL match the same ranges by their UTF-8
bytes, through one byte pattern that `Gatehouse.Text` generates from the
list and that the helper holds between two marker lines. A test SHALL
fail when the helper's pattern differs from the generated one, and SHALL
give the step's matcher and the helper every code point of each range
and the code point on either side of it, failing on any verdict on
which the two differ.

#### Scenario: every Cyrillic block is refused in a message {#verification/FR-1053/S1}
- **GIVEN** `text: [cyrillic: :forbid]`
- **WHEN** four commit messages each hold, on body line 3, one letter from U+0500-U+052F, U+1C80-U+1C8F, U+2DE0-U+2DFF or U+A640-U+A69F, written in the test as `\u{...}` escapes
- **THEN** the helper refuses each one naming line 3, as the `text` step names a file holding the same letter

#### Scenario: the step and the hook agree on every code point {#verification/FR-1053/S2}
- **GIVEN** each range of `Gatehouse.Text`'s list, and the code point just below and just above it
- **WHEN** each code point is passed to the step's matcher and, as a one-line message, to the helper
- **THEN** both refuse every code point inside a range, both accept U+03FF, U+0530, U+1C7F, U+1C90, U+2DDF, U+2E00, U+A63F and U+A6A0, and the test fails when the helper's lead byte class is narrowed back to `[\320-\323]`

#### Scenario: the hook's pattern is the generated one {#verification/FR-1053/S3}
- **GIVEN** the helper's pattern between its marker lines
- **WHEN** the test compares it with the pattern `Gatehouse.Text` generates from its list
- **THEN** they are equal, and adding a range to the list without regenerating the helper fails the test naming the helper's file

### Requirement: `verification/FR-1031` - a draft's colliding ids are renumbered at the trial merge

When a lane's draft change holds a requirement id that the merged base
also holds for different text, the trial merge SHALL move the lane's id
to the next free id of its namespace in every file of that change and in
the lane's tests and contract draft, in one commit. An id of an approved
or archived change SHALL NOT be renumbered; the trial merge SHALL fail
naming it.

#### Scenario: a draft id taken on the base {#verification/FR-1031/S1}
- **GIVEN** a lane whose draft change adds `platform/FR-200` while the base has since added `platform/FR-200` in another change, and the next free id is `platform/FR-201`
- **WHEN** the trial merge runs
- **THEN** the lane's change, its tests and its contract draft name `platform/FR-201`, one commit holds the move, and `mix gatehouse.openspec.ids` reports 0 collisions

#### Scenario: an approved id taken {#verification/FR-1031/S2}
- **GIVEN** the collision of S1 where the lane's change has `status: approved`
- **WHEN** the trial merge runs
- **THEN** it fails, naming the id and both changes, and renumbers nothing

### Requirement: `verification/FR-1177` — the approval check trusts no commit marker

The agent-approval part of the status check (`verification/FR-1009`)
SHALL read a change's status where HEAD left the base and SHALL NOT
exempt a status set in a commit because of that commit's message,
trailers or author: an agent session can write any of them, so an
`Approved-By:` trailer on a lane branch is no proof that a person or the
orchestrator approved. A change approved on the lane reaches an agent's
diff check as approved only once its approval commit is in the base.

#### Scenario: an approval commit with the approve command's trailers {#verification/FR-1177/S1}
- **GIVEN** a lane commit that sets a draft change to `approved` with the message trailers `mix gatehouse.openspec.approve` writes (`Approved-By: orchestrator`, `Approval-Rule:`, `Person:`)
- **WHEN** the status check runs for an agent against `main`
- **THEN** it names the change as an agent's diff setting `status: approved`

### Requirement: `verification/FR-1181` - the source cache is read only by the tree that wrote it

The source cache SHALL name each scan file by the scan and the project
root, so a run SHALL read only scan files written under its own root, and
a scan file under another root SHALL be removed when the same scan is
saved, as `verification/FR-902` removes one under another module hash.

#### Scenario: a scan file cloned from another tree is not read and ends gone {#verification/FR-1181/S1}
- **GIVEN** a scan file under the name a tree without the root hash would use, holding a row for an existing file
- **WHEN** a run fetches that file and saves the scan
- **THEN** the fetch scans the file instead of returning the cloned row, and the cloned scan file no longer exists

### Requirement: `verification/FR-1187` - an approval needs a contract to move

`mix gatehouse.openspec.approve CHANGE` SHALL refuse a change that has at
least one task in its `tasks.md` and holds neither `proposed/contract.yaml`
nor an approved `contract.yaml`, unless the change sets `skip_specs: true`.
The refusal SHALL name the change and the missing file, SHALL give the
fix (write `proposed/contract.yaml` with status `draft`, level, version,
`requires`, `resources` and a scenario list), SHALL leave the change a
draft and SHALL approve the other named changes. The `openspec-propose`
skill SHALL always write `proposed/contract.yaml` for a change that has
tasks.

#### Scenario: a change with tasks and no contract {#verification/FR-1187/S1}
- **GIVEN** a valid draft with tasks, no `proposed/contract.yaml` and no `contract.yaml`
- **WHEN** a person or the orchestrator runs `mix gatehouse.openspec.approve` on it
- **THEN** it refuses, names the missing `proposed/contract.yaml`, states how to write it and leaves the status a draft

#### Scenario: a contract waits or exists {#verification/FR-1187/S2}
- **GIVEN** one draft with a `proposed/contract.yaml` and one `skip_specs: true` draft with none
- **WHEN** both are approved
- **THEN** both are approved

#### Scenario: the propose skill writes the contract {#verification/FR-1187/S3}
- **GIVEN** the `openspec-propose` skill text shipped in the plugin
- **WHEN** a lint reads it
- **THEN** it tells the agent to write `proposed/contract.yaml` for every change with tasks

### Requirement: `verification/FR-1178` - an approved change is checked against its base before its first turn

A readiness check SHALL read each open numbered task of a change against
a tree without compiling it or using the network, and SHALL report: a
`mix` task named in the task's Verify text that the tree does not define
(`error`); a task text that waits for a change still under
`openspec/changes/`, or a `depends_on` change not archived (`error`); and
a task without a `{tokens: N}` estimate (`warning`). A Mix task SHALL
count as defined when the tree defines it, when it is a built-in or alias,
or when a task of the same change outside a Verify text names it.
`mix gatehouse.openspec.approve` SHALL print the findings of each change
it approves or would approve and SHALL NOT refuse an approval for one. The
loop SHALL start no model turn for a task with an `error` finding of the
first two kinds, SHALL record a `skipped` event with the reason, and
SHALL go on to the next task.

#### Scenario: a Mix task the tree does not define {#verification/FR-1178/S1}
- **GIVEN** a task whose Verify names `mix gatehouse.flake --load 2` and a tree with no such task
- **WHEN** the check reads the change
- **THEN** it reports an `error` finding for the task naming `gatehouse.flake`

#### Scenario: a defined, built-in, alias or self-created task {#verification/FR-1178/S2}
- **GIVEN** Verify steps naming a task the tree defines, `mix test`, an alias of a `mix.exs`, and a task that an earlier task of the same change adds
- **WHEN** the check reads the change
- **THEN** it reports no finding for any of them

#### Scenario: a task that waits for an open change {#verification/FR-1178/S3}
- **GIVEN** task 1.1 "After `x` lands, ...", `openspec/changes/x` present, and a change that depends on the open change `y`
- **WHEN** the check reads the change
- **THEN** it reports an `error` finding for 1.1 naming `x` and one for the dependency `y`; once `x` is archived the 1.1 finding is gone

#### Scenario: a missing estimate is a warning {#verification/FR-1178/S4}
- **GIVEN** a task with no `{tokens: N}`
- **WHEN** the check reads the change
- **THEN** it reports a `warning` finding for the task and no `error`

#### Scenario: approval prints the findings and still approves {#verification/FR-1178/S5}
- **GIVEN** a draft that validates, with one task naming an undefined Mix task
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** the change is approved and the output holds a line naming the task and the Mix task

#### Scenario: the loop parks the task before a turn {#verification/FR-1178/S6}
- **GIVEN** tasks 1.1 naming an undefined Mix task in its Verify and 1.2 plain
- **WHEN** the loop runs the change
- **THEN** only 1.2 gets a run, a `skipped` event names 1.1 with the Mix task, and the loop ends `waiting`

### Requirement: `verification/FR-1188` - a change that modifies a guard needs a person

The guards SHALL be listed once, in `openspec/guards.txt`, one requirement
id per line: the verification requirements of the `:readonly`,
`test_integrity` and task-ledger steps (`verification/FR-1003`,
`verification/FR-1002`, `verification/FR-1004`), of the push guard
(`testing/FR-1112`) and of the hooks (`verification/FR-1050`,
`verification/FR-1052`). `mix gatehouse.openspec.approve` SHALL print, for
each change it reads, every requirement its spec delta modifies or removes
that the list holds, and SHALL record them in the change's `.openspec.yaml`
as `guards:`. It SHALL refuse such a change for the orchestrator actor
(`--by orchestrator`), naming the requirements and `--by person`, and
approve it for the person actor. A change whose delta only adds a
requirement or touches none in the list is approved as before.

#### Scenario: an orchestrator approval is refused {#verification/FR-1188/S1}
- **GIVEN** a valid draft whose delta modifies `verification/FR-1002`
- **WHEN** `mix gatehouse.openspec.approve --by orchestrator` runs on it
- **THEN** it prints `verification/FR-1002`, refuses the change naming `--by person`, and leaves it a draft

#### Scenario: a person approves and the change records the guard {#verification/FR-1188/S2}
- **GIVEN** the same draft, and one that removes `verification/FR-1003`
- **WHEN** a person approves both
- **THEN** both are approved, each printing its guards, and each `.openspec.yaml` holds `guards:` with those ids

#### Scenario: a change outside the list {#verification/FR-1188/S3}
- **GIVEN** a draft that modifies a requirement not in `openspec/guards.txt` and one that only adds a requirement
- **WHEN** the orchestrator approves both
- **THEN** both are approved and neither prints a guard

### Requirement: `verification/FR-1180` — a gate run since a ref is scoped by the paths changed since it

`mix gatehouse.run GATE --since REF`, and `mix prepush --since REF` through
the alias, SHALL scope every step of a gate other than `precommit` by the
paths changed between the commit REF names and the working tree, committed
or not, as `precommit` scopes them by its diff: a step whose `paths:` or
planner the changed paths cannot reach SHALL end `unaffected`, and a
content-read step SHALL read the changed files only. The diff SHALL start
at the commit REF names, never at an upstream of REF. The run SHALL run
every step whole, and say why, when REF names no commit, REF is no
ancestor of HEAD, the diff cannot be read, or a changed path is
`.gatehouse.exs` or a file `tests: [globals:]` names. A run scoped this way
SHALL record no commit pass in the gate's ledger, so `mix gatehouse.passed`
and `mix gatehouse.passed.import` never take it for a whole run; a run
that fell back to whole SHALL record its pass as a run without `--since`
does. Without `--since` the gate SHALL run as before.

#### Scenario: steps the changed paths do not reach are unaffected {#verification/FR-1180/S1}
- **GIVEN** a repository at commit G with a step scoped to `lib/**` and a whole step, and a commit after G that changes `notes.md`
- **WHEN** `prepush --since G` runs
- **THEN** only the whole step runs, the output names one changed path, and no prepush pass is recorded for HEAD; after a commit that changes `lib/a.ex` both steps run, and a branch named for G whose upstream HEAD holds gives the same result

#### Scenario: a changed global runs every step whole {#verification/FR-1180/S2}
- **GIVEN** a repository at commit G and a commit after G that changes `mix.lock`, `config/runtime.exs` or `.gatehouse.exs`
- **WHEN** `prepush --since G` runs
- **THEN** every step runs, the output says every step runs whole and names the changed file, and the pass is recorded

#### Scenario: a ref that is no ancestor runs every step whole {#verification/FR-1180/S3}
- **GIVEN** a REF on a side branch HEAD does not hold, or a REF that names no commit
- **WHEN** `prepush --since REF` runs
- **THEN** every step runs and the output says REF is no ancestor of HEAD

### Requirement: `verification/FR-1179` - a test or gate VM halts at a memory ceiling

Every test VM bootstrapped through `Gatehouse.Tests.Recorder.attach/0`
(directly or through the test kit) and the VM of `mix gatehouse.run`
SHALL run one watchdog that samples the VM's total memory every 500 ms
and, when it passes the ceiling, SHALL print to stderr the ceiling, the
total, the command and directory the VM runs, its memory by kind
(processes, binary, ets) and its five largest processes, each with its
label (the current test), registered name, labelled caller or initial
call, and SHALL halt with status 137. The ceiling SHALL be
`GATEHOUSE_VM_CEILING` in MB when set, else the smaller of 8 GB and a
quarter of the machine's RAM, else 8 GB. A VM under its ceiling SHALL
run untouched. In a test VM every process spawned after the bootstrap
SHALL carry the step heap cap of `verification/FR-904`
(`GATEHOUSE_HEAP_CAP`, else 4 GB) with kill, so one runaway process is
killed and the VM goes on.

#### Scenario: a VM over its ceiling halts with the message {#verification/FR-1179/S1}
- **GIVEN** a VM whose watchdog ceiling is its current total plus 200 MB
- **WHEN** a process labelled `:runaway` builds a 480 MB list
- **THEN** the VM halts with status 137, and stderr names the total, the ceiling, `GATEHOUSE_VM_CEILING`, the memory by kind and `:runaway` among the largest processes

#### Scenario: a VM under its ceiling runs untouched {#verification/FR-1179/S2}
- **GIVEN** a VM with the default ceiling
- **WHEN** it runs for more than two samples
- **THEN** it exits 0 and prints nothing of the watchdog

#### Scenario: a runaway process is killed by the heap cap {#verification/FR-1179/S3}
- **GIVEN** a test VM's watchdog with `GATEHOUSE_HEAP_CAP=64`
- **WHEN** a process builds a list past 64 MB
- **THEN** that process exits `:killed`, the kill report says the maximum heap size was reached, and the VM goes on and exits 0

#### Scenario: the env var sets the ceiling {#verification/FR-1179/S4}
- **GIVEN** `GATEHOUSE_VM_CEILING=4096`, or no env var on machines of 36 GB, 16 GB and unknown RAM
- **WHEN** the ceiling is read
- **THEN** it is 4096 MB, or 8 GB, 4 GB and 8 GB; and with `GATEHOUSE_VM_CEILING=1` the watchdog's start halts the VM at once, naming the 1 MB ceiling

#### Scenario: the test bootstrap and the gate runner start it {#verification/FR-1179/S5}
- **GIVEN** a package suite started through `Gatehouse.Tests.Recorder.attach/0`, and `mix gatehouse.run` in a VM with `GATEHOUSE_VM_CEILING=1`
- **WHEN** each starts
- **THEN** the suite's VM has the watchdog and the default heap cap with kill, and the gate runner halts with the ceiling message before it reads its arguments

### Requirement: `verification/FR-1208` - an overlong subject is folded into the body

When a commit subject is longer than 72 characters and holds a space at or
before column 68, the message repair SHALL cut the subject at the last such
space, end it with " ...", and insert a first body line of "..." followed by
the rest of the subject, then a blank line, above the body as typed. Words
SHALL not change. A subject with no such space, and a merge, revert or
autosquash subject, SHALL be left as typed.

#### Scenario: an 85-character subject {#verification/FR-1208/S1}
- **GIVEN** a message whose subject is 85 characters of words and whose body has one paragraph
- **WHEN** the repair runs
- **THEN** the subject is at most 72 characters ending " ...", the first body line starts with "..." and holds the rest, a blank line follows, then the paragraph as typed, and the commit-msg check passes

#### Scenario: one long token {#verification/FR-1208/S2}
- **GIVEN** a subject that is one 90-character token
- **WHEN** the repair runs
- **THEN** the message is unchanged and the check refuses it as today

#### Scenario: a merge subject {#verification/FR-1208/S3}
- **GIVEN** a subject `Merge branch '...'` of 80 characters
- **WHEN** the repair runs
- **THEN** it is unchanged

### Requirement: `verification/FR-1209` - the protected-path guard parses commands without failing

The plugin's protected-path guard SHALL split a Bash command into shell
words by shell quoting rules, without compiling any part of the command into
a pattern, and SHALL find each write target of a redirection or of a
writing command. It SHALL deny a target that resolves under one of the
repository's `readonly:` paths and allow every other resolved target. A
target holding a variable or command substitution SHALL be denied only when
its literal text names a read-only path. Text it cannot split SHALL be
judged by the same literal rule, and the guard SHALL never exit with an
error of its own.

#### Scenario: a bracket in a pattern {#verification/FR-1209/S1}
- **GIVEN** the command `grep -n "a\[0\]" lib/x.ex > /tmp/out.txt`
- **WHEN** the guard judges it
- **THEN** it allows it and exits 0

#### Scenario: a variable target outside {#verification/FR-1209/S2}
- **GIVEN** `S=/tmp/scratch; cmd > $S/out.json` and a read-only list of `openspec/specs/`
- **WHEN** the guard judges it
- **THEN** it allows it

#### Scenario: a read-only target {#verification/FR-1209/S3}
- **GIVEN** `echo x >> openspec/specs/testing/spec.md`, and `sed -i '' s/a/b/ openspec/specs/testing/spec.md`
- **WHEN** the guard judges each
- **THEN** it denies both, naming the path

#### Scenario: an unbalanced quote {#verification/FR-1209/S4}
- **GIVEN** a command with an unbalanced quote whose text names `openspec/specs/x.md`, and another whose text names no read-only path
- **WHEN** the guard judges each
- **THEN** it denies the first and allows the second, and neither run crashes

### Requirement: `verification/FR-1013` — a failed gate step appends a scrubbed row to a local journal

When a repository commits `openspec/lessons.tsv`, each failed gate step SHALL append one row to the checkout's journal in the user cache directory, which its worktrees share and no repository tracks. The row SHALL hold the date, a signature, the source `gate`, the cost in minutes, the requirement `-` and the status `open`. The signature SHALL be the step's name and its first error line, with every environment value six characters or longer, every secret-shaped token, sha, number, temporary path and port replaced by a placeholder. The same step failing again on the same head SHALL NOT append a row. A failed step SHALL change no tracked file. Without `openspec/lessons.tsv`, no row SHALL be written.

#### Scenario: a failed step {#verification/FR-1013/S1}
- **GIVEN** a repository with `openspec/lessons.tsv` and a precommit step that fails
- **WHEN** the gate finishes
- **THEN** one `gate` row is appended to the journal whose signature names the step and its first error line

#### Scenario: an environment value in the output {#verification/FR-1013/S2}
- **GIVEN** a failed step whose first error line holds the value of an environment variable and a key-shaped token
- **WHEN** the row is written
- **THEN** the row holds `$NAME` and `<secret>` and neither value

#### Scenario: two worktrees {#verification/FR-1013/S3}
- **GIVEN** two worktrees of one checkout
- **WHEN** the same step fails in each
- **THEN** both rows land in one journal

#### Scenario: a rerun on the same head {#verification/FR-1013/S4}
- **GIVEN** a journal row for a signature at head `H`
- **WHEN** the same step fails with the same signature again at `H`
- **THEN** no row is appended

#### Scenario: the tree stays clean {#verification/FR-1013/S5}
- **WHEN** a gate step fails in a repository with `openspec/lessons.tsv`
- **THEN** `git status` shows no change

#### Scenario: a repository without a ledger {#verification/FR-1013/S6}
- **GIVEN** a repository with no `openspec/lessons.tsv`
- **WHEN** a gate step fails
- **THEN** no journal row is written and no `openspec/lessons.tsv` is created

### Requirement: `verification/FR-1014` — deploy outcomes reach the journal and corrections reach the ledger

`mix host.deploy` SHALL append one `host` journal row when it ends `degraded`, `failed`, or with a `deployment/FR-223` finding, with the outcome in its signature and the deploy's wall time as its cost. `mix lagrange.lessons add` SHALL append one row to `openspec/lessons.tsv` with the signature, source and cost it is given, scrubbed as `verification/FR-1013` requires.

#### Scenario: a degraded deploy {#verification/FR-1014/S1}
- **GIVEN** a product with `openspec/lessons.tsv`
- **WHEN** `mix host.deploy` ends `degraded`
- **THEN** one `host` journal row is appended naming `degraded`, and `openspec/lessons.tsv` is unchanged

#### Scenario: a good deploy {#verification/FR-1014/S2}
- **WHEN** `mix host.deploy` ends `ok` with no health finding
- **THEN** no row is appended

#### Scenario: a review correction {#verification/FR-1014/S3}
- **WHEN** `mix lagrange.lessons add "claim: overstated" --source review --cost 20` runs
- **THEN** one `review` row with cost 20 and status `open` is appended to `openspec/lessons.tsv`

### Requirement: `verification/FR-1015` — a recurring or costly signature is promoted and prints a capped draft

`mix lagrange.lessons` SHALL promote a journal signature to `openspec/lessons.tsv` when it has 3 or more journal rows or 30 or more minutes in all, appending its rows `open`. A journal signature whose last ledger row reads `guarded` SHALL be promoted on its first row, written `recurred`. The task SHALL print each ledger signature with its count, total cost and status, `recurred` first. For an `open` ledger signature with no requirement id it SHALL print a draft OpenSpec proposal whose Why cites the rows, at most `LAGRANGE_LESSONS_DRAFTS` a week (default 2), and SHALL list further signatures on one line each. The task SHALL write no file in the tree but `openspec/lessons.tsv`, and SHALL commit nothing.

#### Scenario: three occurrences {#verification/FR-1015/S1}
- **GIVEN** three journal rows of one signature the ledger does not hold
- **WHEN** `mix lagrange.lessons` runs
- **THEN** the three rows are appended to `openspec/lessons.tsv` and a draft lists their dates and sources

#### Scenario: below the threshold {#verification/FR-1015/S2}
- **GIVEN** two journal rows of one signature costing 4 minutes in all
- **WHEN** `mix lagrange.lessons` runs
- **THEN** `openspec/lessons.tsv` is unchanged

#### Scenario: a guarded signature fails again {#verification/FR-1015/S3}
- **GIVEN** a ledger whose last row for a signature reads `guarded`, and one new journal row of it
- **WHEN** `mix lagrange.lessons` runs
- **THEN** a `recurred` row is appended and the signature prints first

#### Scenario: the weekly cap {#verification/FR-1015/S4}
- **GIVEN** three `open` ledger signatures with no requirement id and no draft printed this week
- **WHEN** `mix lagrange.lessons` runs
- **THEN** it prints two drafts and names the third on one line, without a draft

#### Scenario: nothing else written {#verification/FR-1015/S5}
- **WHEN** `mix lagrange.lessons` promotes a signature and prints a draft
- **THEN** `git status` shows only `openspec/lessons.tsv` changed, and no commit is made

### Requirement: `verification/FR-1016` — a guarded lesson names a requirement and its check

A change MAY list `lessons:` in its `contract.yaml`, each with a `signature:`, a `requirement:` and a `check:`. `mix openspec.check` SHALL fail an entry whose signature has no row in `openspec/lessons.tsv`, whose requirement is not in the change's spec delta, or whose check is not a gate step the gates list, a test path in the change's contract rows, or a `mix` task the tree defines. A check naming a Markdown file SHALL fail. Archiving the change SHALL append one `guarded` row per entry, naming its requirement id.

#### Scenario: a gate step guard {#verification/FR-1016/S1}
- **GIVEN** a change listing a ledger signature, a requirement in its delta and a `check:` naming a gate step
- **WHEN** `mix openspec.check` runs
- **THEN** it passes

#### Scenario: a prose guard {#verification/FR-1016/S2}
- **GIVEN** a change listing a signature with `check: AGENTS.md`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the change and the entry

#### Scenario: a requirement outside the change {#verification/FR-1016/S3}
- **GIVEN** a change listing a signature with a requirement its spec delta does not hold
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the requirement

#### Scenario: archive marks the rows {#verification/FR-1016/S4}
- **GIVEN** a change listing two signatures
- **WHEN** it is archived
- **THEN** two `guarded` rows naming their requirement ids are appended to `openspec/lessons.tsv`

### Requirement: `verification/FR-1017` — a product ledger reports platform lessons

`mix lagrange.lessons` SHALL run on a product's own journal and `openspec/lessons.tsv`. A signature naming a file under `deps/lagrange` SHALL be reported as a platform lesson, and its draft SHALL say the change belongs in Lagrange.

#### Scenario: a failure inside the platform {#verification/FR-1017/S1}
- **GIVEN** a product journal with three rows whose signature names `deps/lagrange/packages/gatehouse/lib/gatehouse/gates.ex`
- **WHEN** `mix lagrange.lessons` runs in the product
- **THEN** the signature is marked `platform` and its draft names Lagrange as the change's home

#### Scenario: a product failure {#verification/FR-1017/S2}
- **GIVEN** a product journal with three rows whose signature names a file under the product's `lib`
- **WHEN** `mix lagrange.lessons` runs
- **THEN** the signature is not marked `platform`

### Requirement: `verification/FR-1018` — a proposal's citations resolve

For each change created on or after this requirement's archive date, `mix openspec.check` SHALL resolve every backticked `path:line` citation in `proposal.md` and `design.md`. A path SHALL resolve as written from the root, or by a basename only one tracked file has. A missing file, an ambiguous basename, or a line past the file's end SHALL fail. A citation written `<repo>@<sha>:<path>:<line>` SHALL NOT be resolved. A Why with no citation, no cross-repository citation and no reference to a `## Evidence` section in the design SHALL fail.

#### Scenario: a line past the end {#verification/FR-1018/S1}
- **GIVEN** a new change citing `catches.ex:900` and `catches.ex` has fewer lines
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the citation and the file's length

#### Scenario: an ambiguous basename {#verification/FR-1018/S2}
- **GIVEN** a new change citing `mix.exs:3`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails and asks for a longer path

#### Scenario: a citation to another repository {#verification/FR-1018/S3}
- **GIVEN** a new change citing `axonn@13b01a9ef:ops/host/deploy.sh:179`
- **WHEN** `mix openspec.check` runs
- **THEN** the citation is not resolved and does not fail

#### Scenario: a Why that cites nothing {#verification/FR-1018/S4}
- **GIVEN** a new change whose Why has no citation and whose design has no Evidence section
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the change

### Requirement: `verification/FR-1290` - the pre-commit hook formats only the formatter's inputs

Of the staged files `verification/FR-1101` names, the `pre-commit` hook
gatehouse ships SHALL format, check and stage only those the project's
formatter inputs match: the files `mix format` with no file argument
would format, by the root `.formatter.exs` and the formatter files its
`subdirectories` name. It SHALL commit every other staged file byte for
byte as staged, with no refusal and no line in its output, in a merge
commit as in any other. When no staged file is an input, it SHALL exit 0
without starting `mix`. Membership SHALL be decided without loading the
Mix project, so the check starts no compile.

#### Scenario: a staged file outside the inputs is left unchanged {#verification/FR-1290/S1}
- **GIVEN** a fixture Mix project with the shipped hooks, a `.formatter.exs` whose inputs are `*.exs` and `lib/**/*.ex`, a `mix` on the PATH that records its calls, and a staged, unformatted `openspec/changes/c/contract/a_test.exs` with no unstaged edits
- **WHEN** it commits
- **THEN** the commit is made, the committed `openspec/changes/c/contract/a_test.exs` equals its staged copy byte for byte, the hook's output does not name it, and `mix` was not started

#### Scenario: an input file is still formatted {#verification/FR-1290/S2}
- **GIVEN** the fixture of S1 whose `.formatter.exs` also names `priv/*/migrations` in `subdirectories`, with a `priv/repo/migrations/.formatter.exs` whose inputs are `*.exs`, and staged, unformatted `lib/a.ex`, `priv/repo/migrations/1_a.exs` and `openspec/changes/c/contract/a_test.exs`, none with unstaged edits
- **WHEN** it commits
- **THEN** the committed `lib/a.ex` and `priv/repo/migrations/1_a.exs` pass `mix format --check-formatted`, the committed contract test equals its staged copy byte for byte, and the one recorded `mix format` call names `lib/a.ex` and `priv/repo/migrations/1_a.exs` and no other file

#### Scenario: a merge commit keeps a merged file outside the inputs {#verification/FR-1290/S3}
- **GIVEN** the fixture of S1 with a branch `side` that adds an unformatted `openspec/changes/c/contract/a_test.exs`, committed without hooks, and one further commit on `main`
- **WHEN** `git merge --no-ff --no-commit side` runs on `main` and then `git commit` concludes the merge
- **THEN** the merge commit is made with two parents and its `openspec/changes/c/contract/a_test.exs` equals the copy on `side` byte for byte

#### Scenario: a partly staged file outside the inputs is not refused {#verification/FR-1290/S4}
- **GIVEN** the fixture of S1 with an unformatted `openspec/changes/c/contract/a_test.exs` staged and a further edit to it left unstaged
- **WHEN** it commits
- **THEN** the commit is made with the staged copy byte for byte, the working copy keeps the unstaged edit, and the hook's output names no `mix format` command

### Requirement: `verification/FR-1300` - a checkout names its own kit checkout

A file named `lagrange-path` in a checkout's own git directory (`git
rev-parse --git-dir`, one per worktree) SHALL name the kit checkout for
that checkout, as one absolute path on its first line. Each hook of the
`gatehouse-openspec` plugin that runs `mix` in a checkout SHALL run it
with `LAGRANGE_PATH` set from that checkout's file when the file names an
existing directory, else with the `LAGRANGE_PATH` it inherited, and the
`SessionStart` hook SHALL export the session checkout's value to the
session. A file naming no existing directory SHALL be ignored, and the
hook's context SHALL name the file and the path. `mix gatehouse.lane.new
--kit PATH` SHALL write the new worktree's file with `PATH` made absolute,
and SHALL refuse, creating nothing, a `PATH` that is not a directory.

#### Scenario: each checkout's gate runs with its own kit {#verification/FR-1300/S1}
- **GIVEN** a session whose environment sets `LAGRANGE_PATH=/kit/a`, gated fixture worktrees W and V of one repository, W's git directory holding `lagrange-path` with `/kit/b` (an existing directory) and V's holding none, and a `mix` stub that records `LAGRANGE_PATH`
- **WHEN** the commit hook grades `git -C W commit -m x` and then `git -C V commit -m x`
- **THEN** the stub recorded `/kit/b` for W and `/kit/a` for V

#### Scenario: the session gets the worktree's kit {#verification/FR-1300/S2}
- **GIVEN** W of S1 and a `CLAUDE_ENV_FILE`
- **WHEN** a session opens in W
- **THEN** the env file exports `LAGRANGE_PATH=/kit/b`, and the preparation steps recorded `/kit/b`

#### Scenario: a stale file is ignored and named {#verification/FR-1300/S3}
- **GIVEN** W's file naming a directory that does not exist
- **WHEN** a session opens in W
- **THEN** the steps run with the inherited `LAGRANGE_PATH`, nothing is exported for it, and the context names the file and the missing path

#### Scenario: a lane is created on a kit checkout {#verification/FR-1300/S4}
- **WHEN** `mix gatehouse.lane.new x --kit ../kit` runs from a fixture checkout beside an existing `../kit`
- **THEN** the new worktree's git directory holds `lagrange-path` with the absolute path of `../kit`, its main checkout's git directory holds no such file, and `git status` in the worktree is clean

#### Scenario: a missing kit refuses the lane {#verification/FR-1300/S5}
- **WHEN** `mix gatehouse.lane.new x --kit /no/such/dir` runs
- **THEN** it exits non-zero naming `/no/such/dir`, and no branch or directory was created

### Requirement: `verification/FR-1186` - a lane is cut from the base's upstream

`mix gatehouse.lane.new NAME` without `--base` SHALL cut the lane from the
upstream of the configured base branch (`BASE@{upstream}`) when it has one,
and from the local base branch only when it has none. The local base branch
SHALL NOT be the default start of a lane while its upstream exists.

#### Scenario: a local main behind its upstream {#verification/FR-1186/S1}
- **GIVEN** a local `main` 53 commits behind `origin/main`
- **WHEN** `mix gatehouse.lane.new one` runs with no `--base`
- **THEN** the lane's branch starts at `origin/main`

#### Scenario: a base with no upstream {#verification/FR-1186/S2}
- **GIVEN** a repository whose base branch has no upstream
- **WHEN** `mix gatehouse.lane.new one` runs with no `--base`
- **THEN** the lane starts at the local base branch
