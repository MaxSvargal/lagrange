## ADDED Requirements

### Requirement: `testing/FR-034` — an answer to a gate action no gate declares fails at precommit

A `precommit` step SHALL read each literal action a test passes to the
engine kit's `answer/2,3` or to `Gates.decide/4`, and SHALL resolve it
against the gates of the pipeline the same test binds or runs, or, when the
test names no pipeline, against every declared gate. An action that does not
resolve SHALL fail the step, naming the file, the line, the action and the
gate's declared actions. An answer marked `refuses: true` SHALL be skipped.
The kit's `answer/2,3` SHALL check the parked gate's declared actions before
it decides, and SHALL fail with the same message.

#### Scenario: an undeclared action is named at precommit {#testing/FR-034/S1}
- **GIVEN** a test that runs a pipeline whose one gate declares `:approve` and `:revise`, and answers `:build`
- **WHEN** the step runs
- **THEN** it fails naming the file, the line, `:build`, and `:approve` and `:revise`

#### Scenario: an answer meant to be refused passes {#testing/FR-034/S2}
- **GIVEN** a test that answers `:bogus` with `refuses: true`
- **WHEN** the step runs
- **THEN** it passes

#### Scenario: a computed action is checked at run time {#testing/FR-034/S3}
- **GIVEN** a test that answers a parked gate with an action held in a variable that the gate does not declare
- **WHEN** the test runs
- **THEN** it fails before the engine decides, naming the action and the gate's declared actions

#### Scenario: no raw decide outside the engine's gate tests {#testing/FR-034/S4}
- **WHEN** the step lists `Gates.decide` calls in test files
- **THEN** each is in the engine's own gate tests or in a test kit

### Requirement: `testing/FR-059` — a ceiling or baseline overflow is reported and never fails a gate

Every `*.ceiling` file and every `ops/baselines/*.tsv` file, with
`surface.baseline`, `docs/agents/rules.count` and the byte and unenforced
ceilings of the agent docs, holds a measured number. When a measure is over
its row or has no row, `precommit`, `prepush` and `mix openspec.check` SHALL
print it as a finding, SHALL end that step `warned`, and SHALL NOT fail the
gate for it. A reviewer reads the findings
and decides; a gate SHALL NOT block on a ceiling. The rows SHALL keep
recording the measure and SHALL fall when a gate writes them. A raised value
or a new row SHALL need no trailer, annotation or exempt row, and no count of
raising commits SHALL be checked.

A check that grades correctness SHALL keep failing: compile, format, credo,
tests, OpenSpec structure, telemetry declarations, the tier table, source
reads, framework subjects, forbidden domain edges, uncited or dangling doc
rules. A debt row past its end date or without an owner (`testing/FR-929`)
SHALL fail too: its date is a person's commitment, not a measure.

#### Scenario: an app's counts over their rows are reported {#testing/FR-059/S1}
- **GIVEN** an app whose `slow` and `support_lines` rows are below their measured counts
- **WHEN** the product tests are checked
- **THEN** both findings are marked reported, the step ends `warned` without failing the gate, and the report names each count and row

#### Scenario: a package's counts over their rows are reported {#testing/FR-059/S2}
- **GIVEN** a package whose `lines` row is below its measured test lines
- **WHEN** the package tests are checked
- **THEN** the finding is marked reported, and the step ends `warned` without failing the gate

#### Scenario: a rule still fails {#testing/FR-059/S3}
- **GIVEN** a doc rule with no citation and an `(unenforced)` count over its ceiling
- **WHEN** `docs.rules` runs
- **THEN** the uncited rule is an error and the count is a printed note

#### Scenario: a domain edge over its baseline is reported {#testing/FR-059/S4}
- **GIVEN** an edge whose measured count is above its baseline row
- **WHEN** the domain graph is checked
- **THEN** the verdict is `warned` and the report names the edge as reported, not failing

#### Scenario: a raised value needs no reason {#testing/FR-059/S5}
- **WHEN** `mix openspec.check` lists its checks
- **THEN** neither "ratchet raises explained" nor "ratchet raise counts" is among them, and no `Ratchet-Raise:` trailer is read anywhere

#### Scenario: an expired debt row still fails {#testing/FR-059/S6}
- **GIVEN** a debt row whose end date has passed and a limit row below its measured count
- **WHEN** the gate runs
- **THEN** the debt row fails the step, and the limit row is only reported

### Requirement: `testing/FR-072` — prepush runs independent steps at the same time and reports as a serial run would

Prepush SHALL start a step as soon as every step whose result it reads has
finished, rather than after the step listed before it. A step SHALL NOT run
a test file that a concurrent step is running in the same prepush. Prepush
SHALL report every step's failures, SHALL exit non-zero when any step
failed, and SHALL print each step's own time and the run's total.

#### Scenario: independent steps overlap {#testing/FR-072/S1}
- **GIVEN** two steps that read no result of each other, each taking at least one second
- **WHEN** prepush runs them
- **THEN** their running intervals overlap, and the total is less than the sum of the two

#### Scenario: every failure is reported {#testing/FR-072/S2}
- **GIVEN** two concurrent steps that both fail
- **WHEN** prepush finishes
- **THEN** it exits non-zero and names both steps' failures

#### Scenario: a file is not run by two concurrent steps {#testing/FR-072/S3}
- **WHEN** the repeat step and the affected step run at the same time
- **THEN** no test file appears in both steps' selections

### Requirement: `testing/FR-073` — prepush records passes under the tree it started on

Prepush SHALL compute every pass key from the tree as it was when prepush
started, and every step SHALL read that one set of keys. A file whose
closure changed on disk while prepush ran SHALL get no recorded pass from
that run, and prepush SHALL name it at the end. The change SHALL NOT fail
the run.

#### Scenario: a file edited during prepush is named and not recorded {#testing/FR-073/S1}
- **GIVEN** a prepush whose first step is running
- **WHEN** a test file in the selection is edited before prepush ends
- **THEN** prepush names that file at the end, its pass is not recorded, and the other files' passes are

#### Scenario: steps share one set of keys {#testing/FR-073/S2}
- **GIVEN** a file that the repeat step recorded as passing in this prepush
- **WHEN** the affected step selects files in the same prepush
- **THEN** that file is not selected

### Requirement: `testing/FR-074` — a test held by a tier's gate lane runs once per prepush

A test tagged with a tier that has a gate lane SHALL run in that lane and
SHALL NOT also run in the plain or machine-global lanes of the same prepush.

#### Scenario: a tier test is not in the plain pool {#testing/FR-074/S1}
- **GIVEN** a test file tagged `:integration_reference`, and the gate lanes listed for a prepush
- **WHEN** the plain and machine-global lanes' files are listed
- **THEN** the file is in none of them, and it is in the `integration_reference` tier lane

### Requirement: `testing/FR-079` — the repeat check runs the branch's own tests after the suites and tells load from order

`prepush`'s product repeat check SHALL select only the product test files
that the branch adds or changes against its merge-base with `origin/main`.
It SHALL run after `test.affected`, `test.contracts` and `test.tiers`, and
none of those SHALL wait on it.

Before it reports a test whose outcome differed between seeds, it SHALL
run that test's file alone with the seed under which the test failed:

- If the test fails alone, it SHALL be reported as depending on the seed, with that seed (`testing/FR-015`).
- If the test passes alone, it SHALL be reported as load-sensitive, naming its failed assertion. The step SHALL NOT fail on that report, and the file SHALL NOT be recorded as steady.

#### Scenario: a test file the branch did not touch is not repeated {#testing/FR-079/S1}
- **WHEN** the branch changes one product test file and one `lib` module that 200 other test files load
- **THEN** the repeat check runs that one test file and no other

#### Scenario: a flake in the repeat check does not skip the suites {#testing/FR-079/S2}
- **WHEN** the repeat check fails in a prepush run
- **THEN** `test.affected`, `test.contracts` and `test.tiers` have already run and report their own result, not "skipped"

#### Scenario: a test that passes alone is reported as load-sensitive {#testing/FR-079/S3}
- **WHEN** a test fails under one seed because a timeout ran out, and passes when its file runs alone with that seed
- **THEN** the repeat check reports it as load-sensitive with its assertion, does not report it as depending on the seed, and does not fail

#### Scenario: a test that fails alone is reported with its seed {#testing/FR-079/S4}
- **WHEN** a test fails under one seed and fails again when its file runs alone with that seed
- **THEN** the repeat check fails and names the test and the seed

### Requirement: `testing/FR-291` — the surface gate counts every configuration and OS-environment read

The `package_surface` step SHALL count a package's reads through its config
wrapper as configuration reads, and SHALL report, by file and line, each
OS-environment read in a package's `lib/` outside the exempt paths that
`platform/FR-070` names.

#### Scenario: a wrapper read is counted {#testing/FR-291/S1}
- **WHEN** a package module reads a key through `Lagrange.Config.get_env/3`
- **THEN** the step's env rows for that package include the key

#### Scenario: a runtime OS read is reported {#testing/FR-291/S2}
- **WHEN** a module under `packages/lagrange_kernel/lib/lagrange/` calls `System.get_env/1`
- **THEN** the step reports the file, the line and the variable

#### Scenario: a read inside a string or an exempt path is not reported {#testing/FR-291/S3}
- **WHEN** `System.get_env/1` appears only inside a heredoc of a raise message, as in `accounts/identity_url.ex`, or in `packages/lagrange_kernel/lib/mix/tasks/lagrange.db.preflight.ex`
- **THEN** the step reports no OS-env read for either file

### Requirement: `testing/FR-292` — a tooling variable has one name

A tooling or test variable SHALL be read only under its `LAGRANGE_` name, and
framework code that sets it for a child process SHALL set that name. The advisory
lock that serializes test-role setup SHALL be `lagrange_test_roles`.

#### Scenario: the old name is not read {#testing/FR-292/S1}

- **WHEN** a product suite exports only `AXONN_TEST_DB_PORT`
- **THEN** the test kit does not connect on that port

#### Scenario: the new name wins {#testing/FR-292/S2}

- **WHEN** both `LAGRANGE_TEST_DB_PORT` and `AXONN_TEST_DB_PORT` are set and differ
- **THEN** the test kit uses `LAGRANGE_TEST_DB_PORT`

#### Scenario: suites on the old and new pin share one Postgres {#testing/FR-292/S3}

- **WHEN** a suite on the old pin and a suite on the renaming pin set up test roles on one Postgres at the same time
- **THEN** their role setup runs one after the other

### Requirement: `testing/FR-293` — a product's references to internal framework modules only fall

The gate SHALL count the distinct framework modules a product names whose
tier is internal, and SHALL fail when the count exceeds the product's
committed ceiling, naming each new module and the file that names it. When
the count falls below the ceiling, the gate SHALL pass and print the lower
ceiling to commit.

#### Scenario: a new internal reference fails {#testing/FR-293/S1}
- **WHEN** a product file names an internal framework module not named before, raising the count above the ceiling
- **THEN** the gate fails naming that module and file

#### Scenario: a falling count passes {#testing/FR-293/S2}
- **WHEN** a product stops naming an internal module
- **THEN** the gate passes and prints the lower ceiling

#### Scenario: a missing ceiling file fails with the count to commit {#testing/FR-293/S3}
- **WHEN** the gate runs in a product with no ceiling file at the given path
- **THEN** it fails naming the path and today's count

#### Scenario: a swap at equal count passes and names the new module {#testing/FR-293/S4}
- **WHEN** a product drops one internal reference and adds another in the same diff
- **THEN** the gate passes and prints the newly named module and its file

#### Scenario: the framework is found where the product's build finds it {#testing/FR-293/S5}
- **WHEN** a product points its Lagrange dependency at a path other than `deps/lagrange`, as axonn does with `LAGRANGE_PATH`
- **THEN** the gate reads module tiers from that path

### Requirement: `testing/FR-294` — every package ships its usage rules

The gate SHALL fail on a framework package that has a `lib/` directory and
no `usage-rules.md`, naming the package. It SHALL also fail on a package
that defines a Spark DSL extension and has no `spark.cheat_sheets` alias,
naming the package and the extension.

#### Scenario: a package without usage rules fails {#testing/FR-294/S1}

- **WHEN** a package has a `lib/` and no `usage-rules.md`
- **THEN** the gate fails naming that package

#### Scenario: a DSL without a cheat sheet fails {#testing/FR-294/S2}

- **WHEN** a package defines a Spark extension and its `mix.exs` has no `spark.cheat_sheets` alias
- **THEN** the gate fails naming the package and the extension

### Requirement: `testing/FR-295` — the products are built at Lagrange HEAD

Each product named in the canary file SHALL be built against a Lagrange commit. It SHALL fetch the product's dependencies and compile it with warnings as errors, and SHALL stop that product at the first of the two that fails. After a clean compile it SHALL run the product's precommit gate and its test suite, each whatever the other's result, and SHALL report each product's result with every failed step and the Lagrange commit. A product the canary file declares blocking SHALL be built before the push, by the push gate's `canary` step, and a blocking product that fails, or that cannot be fetched, SHALL fail the push. A product that does not block SHALL be built after the push lands, by a host, and its failure SHALL NOT fail the push, except for a removed package that a product still names (`testing/FR-1043`).

#### Scenario: a broken product is reported {#testing/FR-295/S1}
- **WHEN** a framework change makes a product fail to compile
- **THEN** the run prints that product, the failing step and the Lagrange commit, and the push stays landed

#### Scenario: healthy products pass {#testing/FR-295/S2}
- **WHEN** every product compiles and passes its precommit and its test suite
- **THEN** the run prints an `ok` line per product

#### Scenario: a failed check does not hide the suite {#testing/FR-295/S3}
- **WHEN** a product's precommit fails on a check and its test suite also fails
- **THEN** the run names both the precommit's failed check and `test`, prints the tail of each output, and the push stays landed

#### Scenario: a blocking product fails the push {#testing/FR-295/S4}
- **GIVEN** the canary file declares a product `blocking: true`
- **WHEN** that product fails a step, or cannot be fetched
- **THEN** the push gate's `canary` step fails, naming the product, its step and the Lagrange commit

### Requirement: `testing/FR-297` — dependency advisories are reported against an accepted list

The gate SHALL report, and SHALL NOT fail on, any advisory or retired package
in the project's locked dependencies that the committed accepted list does
not name, naming the package, the advisory and the in-range version that
clears it when one exists. It SHALL fail on an accepted row without a
package and a reason. An accepted row whose advisory no longer applies SHALL
be reported as stale.

#### Scenario: a new advisory fails {#testing/FR-297/S1}
- **WHEN** a locked package gains an advisory not on the accepted list
- **THEN** the step passes reporting the package and the advisory

#### Scenario: an accepted advisory passes {#testing/FR-297/S2}
- **WHEN** the only advisories are on the accepted list
- **THEN** the step passes and prints the accepted count

### Requirement: `testing/FR-298` — requirement ids cited in source are held by a spec

The OpenSpec check SHALL count, per namespace, the requirement ids cited in
tracked source that no living spec, active change or upstream spec holds,
and SHALL fail when a namespace's count exceeds its committed ceiling. The
next-id allocator SHALL never answer a number that tracked source cites.

#### Scenario: a new unheld citation fails {#testing/FR-298/S1}
- **WHEN** a source file cites a requirement id no spec holds, raising its namespace's count above the ceiling
- **THEN** the check fails naming the file and the id

#### Scenario: allocation skips a cited number {#testing/FR-298/S2}
- **WHEN** source cites `deployment/FR-075` and no spec holds it
- **THEN** the next deployment id is above every cited and held number

### Requirement: `testing/FR-299` — complexity is ratcheted per package

The gate SHALL measure, per package, modules over 400 lines, functions over
40 lines, moduledocs over 15 lines, application config keys read,
environment variables read, and behaviours with one implementation and no
test double, and SHALL report each measure above its committed ceiling,
naming the files. Writing the ceiling SHALL only lower it.

#### Scenario: a module grows past the ceiling {#testing/FR-299/S1}
- **WHEN** a commit makes one more module exceed 400 lines than the ceiling allows
- **THEN** the step reports the measure and names the module

#### Scenario: writing never raises {#testing/FR-299/S2}
- **WHEN** `--write` runs while a measure is above its row
- **THEN** the row keeps its value

### Requirement: `testing/FR-300` — deprecations expire

Every `@deprecated` attribute SHALL name a replacement and a removal date.
The gate SHALL report each deprecation past its date and one without a
date, and the prepush gate SHALL fail on a deprecation more than 30 days
past its date.

#### Scenario: an expired deprecation is reported {#testing/FR-300/S1}

- **WHEN** a function's `@deprecated` date has passed
- **THEN** the step reports the function and its date

#### Scenario: a dateless deprecation is reported {#testing/FR-300/S2}

- **WHEN** a `@deprecated` has no removal date
- **THEN** the step reports it

### Requirement: `testing/FR-301` — the codemap table is generated

The codemap's package and context table SHALL be generated from the
project's packages, domains, layers and moduledocs, and the gate SHALL
report the table when it differs from a fresh generation.

#### Scenario: a new context appears in the map {#testing/FR-301/S1}
- **WHEN** a context is added and `--write` runs
- **THEN** the table has its row with path, layer and first moduledoc sentence

#### Scenario: a stale table is reported {#testing/FR-301/S2}
- **WHEN** a context is renamed without `--write`
- **THEN** `--check` reports the stale row

### Requirement: `testing/FR-302` — a maintenance pass stays local

The maintenance task SHALL commit ratchet, dependency and map updates on a
new local branch, one commit per job, SHALL leave out a job whose gate
fails and name it in the summary, and SHALL never push, merge or change
the branch it started from.

#### Scenario: a failing bump is left out {#testing/FR-302/S1}

- **WHEN** the in-range dependency bump breaks `precommit`
- **THEN** the branch has no bump commit and the summary names the failure

#### Scenario: nothing is published {#testing/FR-302/S2}

- **WHEN** the task finishes
- **THEN** no remote ref and no local branch other than `maintenance/<date>` has changed

#### Scenario: a scheduler reads the outcome {#testing/FR-302/S3}

- **WHEN** the task runs with `--json`
- **THEN** standard output is one JSON object naming the branch, each commit and each left-out job with its reason

#### Scenario: a second run the same day or on a dirty tree changes nothing {#testing/FR-302/S4}

- **WHEN** the task runs while `maintenance/<date>` already exists, or while the working tree has uncommitted changes
- **THEN** it exits non-zero naming the branch or the dirty paths
- **AND** no ref and no file changes

#### Scenario: dead functions are deleted one commit each {#testing/FR-302/S5}

- **WHEN** the classification finds two dead functions and deleting the second breaks `precommit`
- **THEN** the branch has one deletion commit for the first, and the summary names the second with the failure

### Requirement: `testing/FR-303` — a stale baseline or ceiling row fails the gate

Every gatehouse step that reads a baseline or a ceiling SHALL fail on a row
that no longer holds, naming it: a baseline row whose subject is gone or
whose recorded violation is gone, and a ceiling row whose path is gone.
Rewriting with `--write` SHALL drop such rows and leave every other row
unchanged. Rows of kinds that record history SHALL not be judged.

#### Scenario: a deleted function's row fails {#testing/FR-303/S1}
- **WHEN** `surface.baseline` lists `Lagrange.Billing.account_for/1` and no module defines it
- **THEN** `package_surface` fails naming the row

#### Scenario: a fixed violation's row fails {#testing/FR-303/S2}
- **WHEN** a row records `unused` for a function another package now calls
- **THEN** the step fails naming the row and the calling module

#### Scenario: a ceiling for a missing path fails {#testing/FR-303/S3}
- **WHEN** a ceiling row names a path that does not exist
- **THEN** the step fails naming the row

#### Scenario: rewriting drops stale rows only {#testing/FR-303/S4}
- **WHEN** `--write` runs on a file holding one stale row and one current row
- **THEN** the stale row is gone and the current row is unchanged

### Requirement: `testing/FR-306` — a new uncalled public function fails at the commit that adds it

The pre-commit gate SHALL fail on an added public function with no caller
in library code outside its module unless it implements a callback, is
hidden from the documented API, or is named in the package's usage rules,
and SHALL fail on an added zero-arity function returning a bare module
attribute that only tests call, each with a fix hint.

#### Scenario: an uncalled new function fails {#testing/FR-306/S1}
- **WHEN** a diff adds `def thresholds, do: @thresholds` called only from a test
- **THEN** precommit fails naming the function and the hint

#### Scenario: a called new function passes {#testing/FR-306/S2}
- **WHEN** the same diff adds a caller in another module's `lib/` code
- **THEN** the rule passes

#### Scenario: existing code is not judged {#testing/FR-306/S3}
- **WHEN** a diff touches a file with an old uncalled public function and adds none
- **THEN** the rule passes

### Requirement: `testing/FR-307` — declared and used registry keys agree

The gate SHALL compare, for Oban queues, config keys, runtime environment
variables and test subjects, the keys each registry declares with the keys
code uses, SHALL fail on a key declared and never used or used and never
declared unless the baseline holds it, and SHALL fail on a worker that
runs on a queue only another extension declares.

#### Scenario: a worker on another extension's queue fails {#testing/FR-307/S1}
- **WHEN** a platform worker declares `queue: :hosting_reconcile` and only the hosting extension declares that queue
- **THEN** the step fails naming the worker and both extensions

#### Scenario: a key set and never read fails {#testing/FR-307/S2}
- **WHEN** `config/config.exs` sets a key no code reads
- **THEN** the step fails naming the key and its location

#### Scenario: an env var missing from the template fails {#testing/FR-307/S3}
- **WHEN** `runtime.exs` reads an env var the env template does not list
- **THEN** the step fails naming the variable

#### Scenario: a test of a deleted module fails {#testing/FR-307/S4}
- **WHEN** a test file names a module that is no longer compiled
- **THEN** the step fails naming the file and the module

### Requirement: `testing/FR-309` — the framework tree names no old product

`mix precommit` SHALL fail on a tracked line that says `axonn`, in any case,
unless the line is in a CHANGELOG, in an OpenSpec change, or a row of `ops/baselines/old_names.tsv` covers it. Each row names a path glob, a
pattern and the reason the name stays.

#### Scenario: a new old name fails the gate {#testing/FR-309/S1}
- **WHEN** a package file gains a line naming `AXONN_NEW_KNOB`
- **THEN** the `source_rules` step reports that file and line

#### Scenario: an allowlisted name passes {#testing/FR-309/S2}
- **WHEN** a row covers a line's path and pattern
- **THEN** the step reports nothing for it

#### Scenario: a document is read too {#testing/FR-309/S3}
- **WHEN** a file under `docs/` or `openspec/specs/` gains a line naming `axonn`
- **THEN** the step reports that file and line

### Requirement: `testing/FR-901` — the test and gate load is sized from the machine it runs on

The lane runner SHALL size its load at run time from one budget: the CPU
count scaled by its idle share (never the load average, which disk indexing
inflates), the available memory (macOS `vm_stat` free, inactive and speculative
pages; Linux `MemAvailable`, or a lower cgroup limit), the Docker VM's memory
and CPUs, and the test database's connections. Units SHALL be the smallest of
the CPU bound, the available memory less a reserve divided by the unit's
cost, and the database bound. A unit's cost SHALL be its kind's peak in the
memory baseline, or a conservative estimate when the baseline has none. The
cases SHALL be spread over the units so their total matches the CPU budget,
fewer units with more cases preferred. A unit SHALL start only while live
free memory less the reserve and the costs of units still starting covers its
cost, and always when none runs. An env var SHALL pin each input it names.
The run SHALL print the budget and its binding bound in one line.
`package_repeat`, `product_repeat`, `boundary.packages` and sobelow SHALL take
their units from the same pool.
Across every lane runner on the machine, the running test lanes SHALL NOT
outnumber the CPUs, unless `GATEHOUSE_MACHINE_SLOTS` pins another count. A
lane SHALL wait for a free machine slot before it starts, and a lane that dies
SHALL free its slot.

#### Scenario: memory binds before the CPU {#testing/FR-901/S1}
- **WHEN** the budget is computed for 14 CPUs, 9 GB available, a 2 GB reserve and lanes that peak at 1.5 GB
- **THEN** it gives 4 lanes, says they are memory-bound, and gives each 5 of the 21 cases

#### Scenario: an env var pins the budget {#testing/FR-901/S2}
- **WHEN** the lane count is pinned to 2
- **THEN** the budget gives 2 lanes whatever the machine reports, and says they are pinned

#### Scenario: a unit waits for free memory {#testing/FR-901/S3}
- **WHEN** one unit runs and live free memory is below the reserve plus the next unit's cost
- **THEN** the next unit waits until memory frees or the running unit ends

#### Scenario: a busy CPU bounds by its idle share {#testing/FR-901/S4}
- **WHEN** the budget is computed for 14 CPUs half idle and memory to spare
- **THEN** it counts 7 idle schedulers, 10 cases, and 2 lanes

#### Scenario: two runners share one cap {#testing/FR-901/S5}
- **WHEN** two lane runners on a machine with 4 CPUs each plan 3 lanes and start together
- **THEN** at most 4 lanes run at once across both, and each waiting lane starts when one ends

#### Scenario: a killed lane frees its slot {#testing/FR-901/S6}
- **WHEN** every machine slot is held and one lane's process is killed with `SIGKILL`
- **THEN** a waiting lane starts at once

### Requirement: `testing/FR-908` — child VMs of a gate do not busy-wait

The gate and lane runners SHALL start every child VM with scheduler
busy-wait off (`+sbwt none +sbwtdcpu none +sbwtdio none` in `ERL_AFLAGS`)
and SHALL set `MIX_OS_DEPS_COMPILE_PARTITION_COUNT` to the budget's units,
keeping a value the operator already set. Releases SHALL NOT carry either.

#### Scenario: child env set, operator value kept {#testing/FR-908/S1}
- **WHEN** the runner exports the child env with `ERL_AFLAGS` already set and no partition count, then again with a partition count set
- **THEN** the busy-wait flags are appended once, the partition count is the budget's units the first time and the operator's the second

### Requirement: `testing/FR-909` — a worktree reuses the main checkout's dependency builds

When a package lane's test build lacks a Hex dependency that no sibling
package has built, and the root is a linked git worktree, the lane runner
SHALL seed it from the main checkout's package builds by copy-on-write
clone, never by symlink.

#### Scenario: a linked worktree seeds from the main checkout {#testing/FR-909/S1}
- **WHEN** the main checkout has a package built with a dependency and the worktree's package has none
- **THEN** seeding gives the worktree's package that dependency's build

### Requirement: `testing/FR-919` — a row that covers nothing fails the gate

The `source_rules` gate step SHALL report a row of
`ops/baselines/old_names.tsv` that covers no tracked line, so a renamed value
cannot leave a row behind that would excuse its return.

#### Scenario: a dead row is reported {#testing/FR-919/S1}
- **WHEN** a row's glob and pattern match no line
- **THEN** the step reports that row by its line in the allowlist

### Requirement: `testing/FR-935` — heavy runs on one machine take turns

A full run of the test lanes, a push gate, the canary run after a push, a Molecule scenario and a
test's image build SHALL run across every worktree on the machine no more than
`GATEHOUSE_HEAVY_RUNS` at a time (default 1; an unset value, a non-integer or a value below 1 is
1), the next waiting and printing who holds the lock. Inside a run, its container scenarios and
image builds SHALL take turns with each other, so the Docker VM's peak is the largest of them and
not their sum, while its lanes still run side by side. The lock SHALL be held only by the process
doing the work, and the kernel SHALL free it the moment that process dies, with nothing left for
anyone to kill or clean up. A light run, `mix test`, `mix test.affected` without `--gate` and
`mix precommit` among them, SHALL start and finish while a heavy run holds the machine and SHALL
NOT wait on one.

#### Scenario: a second test while one runs {#testing/FR-935/S1}
- **WHEN** a caller holds the lock and a second caller asks for it
- **THEN** the second waits until the first is out, and a first caller that raises still frees it

#### Scenario: a waiter says who it waits for {#testing/FR-935/S2}
- **WHEN** a heavy run asks for the lock another process holds
- **THEN** it prints the holder's label, pid and directory before the holder is out

#### Scenario: a killed holder frees the lock {#testing/FR-935/S3}
- **WHEN** a holder running a fake heavy command is killed with `SIGKILL` while that command lives on
- **THEN** a waiter takes the lock at once, and nothing killed the command or removed a file for it

#### Scenario: a run's children do not wait on the run {#testing/FR-935/S4}
- **WHEN** a child of a holder asks for a whole run, and two of its children each ask for a turn
- **THEN** the first runs at once, and the two turns run one after the other

#### Scenario: a child that outlived its holder queues {#testing/FR-935/S5}
- **WHEN** a holder is dead and a process it started asks for a turn while another run holds the lock
- **THEN** that process waits for the other run

#### Scenario: the heavy commands take it {#testing/FR-935/S6}
- **WHEN** `mix gatehouse.heavy`, `mix test.lanes`, `mix test.lanes --full` or `mix prepush` runs while another run holds the lock
- **THEN** each waits, a `--dry-run` or a lane set does not, and `mix gatehouse.heavy` exits with its command's status

#### Scenario: a Molecule scenario takes a turn and a stub does not {#testing/FR-935/S7}
- **WHEN** `LagrangeHost.Molecule.run/4` runs while another run holds the lock
- **THEN** with a fake `docker` on the path it calls nothing until the lock frees, and with a stub `:runner` it does not wait

#### Scenario: a light run waits on no heavy run {#testing/FR-935/S19}
- **WHEN** a heavy run holds the machine and a test suite starts, and a `mix precommit` runs
- **THEN** the suite starts at once and every step of the precommit runs, each without waiting

#### Scenario: the count of heavy runs is configurable {#testing/FR-935/S20}
- **WHEN** `GATEHOUSE_HEAVY_RUNS` is 2 and three heavy runs ask for the lock, and again with the variable unset, 0 or not an integer and two ask
- **THEN** the first two of the three run side by side, the third waits until one is out, a child of the second holder is inside its run, and with the variable unset, 0 or not an integer the second waits for the first
