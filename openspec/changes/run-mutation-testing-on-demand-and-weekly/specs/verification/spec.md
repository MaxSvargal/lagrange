## ADDED Requirements

Reason (`verification/FR-1259` to `verification/FR-1270`): on 2026-11-14 a RESHER `prepush` with a mutation step ran 10 h 22 min, 2430 mutant runs over 31 files, and did not finish (`MEASURED 2026-11-14`). Mutation testing leaves every gate; these requirements make the on-demand run fast, honest and focused, and give it a weekly schedule.

Reason (`verification/FR-1273` to `verification/FR-1276`): the owner asked on 2026-11-14 that the loop's agents mutate their own task's code and record the results, without slowing the loop, with metrics. A `mix gatehouse.mutate --function Resher.Clock.travel/2` smoke on RESHER took 305 s, mostly constant overhead (`MEASURED 2026-11-14`): an in-task run is affordable only with a fixed budget and one warm baseline per task.

### Requirement: `verification/FR-1259` - mutants run in their own test database and job count

`mutation: [partition_suffix:]` SHALL be appended to the `MIX_TEST_PARTITION` of the environment `mix gatehouse.mutate` is started in (empty when unset), and the result SHALL be that variable in every suite a run starts, after `mutation: [env:]`. `mutation: [jobs:]` SHALL be the default of `--jobs`, and `--jobs` SHALL win.

#### Scenario: the partition gets a suffix {#verification/FR-1259/S1}
- **GIVEN** `partition_suffix: "_mutants"` and `MIX_TEST_PARTITION=3` in the caller's environment
- **WHEN** a run starts a suite
- **THEN** that suite's `MIX_TEST_PARTITION` is `3_mutants`, and with the variable unset it is `_mutants`, also when `env:` sets the variable

#### Scenario: the flag beats the setting {#verification/FR-1259/S2}
- **GIVEN** `jobs: 4`
- **WHEN** a run is asked `--jobs 2`
- **THEN** it runs at most 2 mutants at once

### Requirement: `verification/FR-1260` - a suite that does not load the mutant stops the run with the line to add

The baseline run of each app SHALL load a probe through `GATEHOUSE_MUTANT` that writes a marker file and changes nothing else. When the baseline exits 0 and the marker is absent, the app's test helper does not load mutants: every mutant of that app SHALL end `not_run` with the reason `loader`, no mutant of that app SHALL start, and the run SHALL print the app's test helper path with the line to add, `if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)`, and SHALL exit 1 after the other apps' mutants finish. A run SHALL never report `survived` for a mutant whose app never loaded one.

#### Scenario: a helper without the loader is named {#verification/FR-1260/S1}
- **GIVEN** a fixture app whose `test/test_helper.exs` does not read `GATEHOUSE_MUTANT`, and a tested function in its `lib`
- **WHEN** `mix gatehouse.mutate --file` that file runs
- **THEN** no mutant is `survived`, every mutant is `not_run` with reason `loader`, the output names `test/test_helper.exs` and the loader line, and the task exits 1

#### Scenario: a helper with the loader runs as before {#verification/FR-1260/S2}
- **GIVEN** the same app with the loader line added
- **WHEN** the same run starts
- **THEN** the mutants run and the task exits 0 with a survivor among them

#### Scenario: one app without the loader does not stop another {#verification/FR-1260/S3}
- **GIVEN** two apps, one with the loader and one without, each with a mutated file
- **WHEN** both files are mutated in one run
- **THEN** the first app's mutants have their outcomes, the second's are `not_run` with reason `loader`, and the task exits 1

### Requirement: `verification/FR-1261` - each mutant runs only the test files that executed its clause

With narrowing on (the default; `--no-narrow` turns it off), the baseline of a mutated file SHALL run its closure-picked tests (`verification/FR-023`) once with the file's modules cover-compiled, one test module at a time, and SHALL record for each test file the lines of the mutated file it executed. Each mutant of a `def` or `defp` clause SHALL then run only the picked test files that executed a line of its clause; a clause no test file executed SHALL make its mutants `uncovered` without a run. The record SHALL be cached per picked test file under that file's closure key (`testing/FR-001`), and a cached record SHALL stand for that file's baseline: a second run on the same keys SHALL start no covered run and no baseline run, and a run SHALL start a covered run only over the picked test files that have no record (`verification/FR-1273`). A mutant outside a `def` or `defp` (`verification/FR-1266`) SHALL run every picked test file.

#### Scenario: a test that never calls the clause is not run {#verification/FR-1261/S1}
- **GIVEN** a module with functions `a/1` and `b/1`, a test file that calls only `a/1` and one that calls only `b/1`, both picked by the closure
- **WHEN** a mutant of `a/1` runs
- **THEN** only the first test file runs against it

#### Scenario: an executed-by-nobody clause is uncovered without a run {#verification/FR-1261/S2}
- **GIVEN** a function no picked test calls
- **WHEN** its mutants are planned and run
- **THEN** each is `uncovered` and no test process starts for them

#### Scenario: the second run on the same tree reuses the record {#verification/FR-1261/S3}
- **WHEN** the same file is mutated twice on an unchanged tree
- **THEN** the second run starts no covered run and no baseline, and picks the same test files per mutant

#### Scenario: a changed test misses the cache {#verification/FR-1261/S4}
- **WHEN** a picked test file changes between two runs
- **THEN** the second run starts a covered run

#### Scenario: narrowing off runs every picked test {#verification/FR-1261/S5}
- **WHEN** the run is asked `--no-narrow`
- **THEN** no covered run starts and every mutant runs every picked test file

### Requirement: `verification/FR-1262` - an unchanged function is not mutated again

A mutant's outcome SHALL be cached under a key built from: the mutant's stable key (module, function and arity or section, operator, occurrence, code before and after), the hash of every clause of its function, the operator set, the engine version, and the closure keys of the test files it ran, each computed without the mutated file. A run SHALL reuse a cached `killed`, `timeout`, `survived`, `uncovered` or `invalid` outcome without starting a test process, and SHALL mark the line `cached`. A `not_run` outcome SHALL NOT be cached. A cached entry older than `mutation: [cache_days:]` (default 28) SHALL be ignored. `--no-cache` SHALL ignore every entry and write fresh ones.

#### Scenario: an edit elsewhere in the module keeps a function's results {#verification/FR-1262/S1}
- **GIVEN** a run over a file with functions `a/1` and `b/1`
- **WHEN** only `b/1` is edited and the file is mutated again
- **THEN** every mutant of `a/1` is reused as `cached` and only `b/1`'s mutants start test processes

#### Scenario: a changed test re-runs its mutants {#verification/FR-1262/S2}
- **WHEN** a test file that killed a mutant of `a/1` changes
- **THEN** that mutant runs again

#### Scenario: an unrun mutant is never cached {#verification/FR-1262/S3}
- **GIVEN** a run whose baseline failed, so its mutants ended `not_run`
- **WHEN** the baseline is fixed and the run repeats
- **THEN** every mutant starts a test process

#### Scenario: `--no-cache` runs everything {#verification/FR-1262/S4}
- **WHEN** the run of S1 repeats with `--no-cache`
- **THEN** no mutant is `cached`

### Requirement: `verification/FR-1263` - a wall-time budget stops a run cleanly

`--budget-minutes N` SHALL bound a run's wall time. Once N minutes have passed, no new mutant SHALL start, and each running mutant SHALL be stopped as a timeout stops it (`verification/FR-023`) and end `not_run` with reason `budget`. The run SHALL then report as a whole run does, add one line naming the mutants run, the mutants not started and the functions left unfinished, write the report when asked, and exit 0. A budget SHALL never turn a mutant `survived` or `killed`.

#### Scenario: the budget stops the run {#verification/FR-1263/S1}
- **GIVEN** a budget of 1 minute and a fixture whose mutants each sleep 20 seconds, 10 of them, one job
- **WHEN** the run starts
- **THEN** it ends within the budget plus the stop grace, at most 3 mutants have an outcome other than `not_run`, the rest are `not_run` with reason `budget`, the summary names the unfinished functions, and it exits 0

#### Scenario: under the budget nothing changes {#verification/FR-1263/S2}
- **GIVEN** a budget of 10 minutes and mutants that finish in seconds
- **WHEN** the run starts
- **THEN** no mutant is `not_run` with reason `budget`

### Requirement: `verification/FR-1264` - the operator set is configurable and skips arid code

`mutation: [operators:]` SHALL name the operators a run applies, by operator name (`verification/FR-022`, `verification/FR-1265`, `verification/FR-1266`) or by preset: `:default` (the operators of `verification/FR-022`), `:decimal` and `:ash`. The default SHALL be `[:default]`. `--operators NAME,NAME` SHALL replace the setting for one run. An unknown name SHALL refuse the run before planning, naming the known names. No operator SHALL mutate a node inside a call that `mutation: [arid:]` names (default: `Logger` calls, `IO.inspect/1,2`, `dbg/0,1,2`, `:telemetry.execute/2,3`).

#### Scenario: a narrower set plans fewer mutants {#verification/FR-1264/S1}
- **GIVEN** a file with a comparison and an arithmetic expression
- **WHEN** it is planned with `operators: [:comparison]`
- **THEN** every mutant is `comparison`

#### Scenario: an unknown operator is refused {#verification/FR-1264/S2}
- **WHEN** a run is asked `--operators comparsion`
- **THEN** it exits 1 before planning and names every known operator and preset

#### Scenario: a log line is not mutated {#verification/FR-1264/S3}
- **GIVEN** a clause whose body is `Logger.info("count #{n + 1}")` followed by `n`
- **WHEN** it is planned with the default set
- **THEN** no mutant changes the `Logger.info` call

### Requirement: `verification/FR-1265` - Decimal arithmetic and comparison are mutated

The `:decimal` preset SHALL add these operators over calls to `Decimal` by its full name or a file-level alias of it: `decimal_arithmetic` (`add` and `sub`, `mult` and `div` swapped), `decimal_comparison` (`gt?` and `lt?` swapped, `eq?` to `not eq?`) and `decimal_compare` (the two arguments of `compare` swapped).

#### Scenario: a money sum's mutant is killed {#verification/FR-1265/S1}
- **GIVEN** a function `Decimal.add(price, fee)` tested with a non-zero fee
- **WHEN** it is mutated with `operators: [:default, :decimal]`
- **THEN** a `decimal_arithmetic` mutant reading `Decimal.sub(price, fee)` is `killed`

#### Scenario: an alias is followed {#verification/FR-1265/S2}
- **GIVEN** a file with `alias Decimal, as: D` and a call `D.gt?(a, b)`
- **WHEN** it is planned with `:decimal`
- **THEN** a `decimal_comparison` mutant reads `D.lt?(a, b)`

### Requirement: `verification/FR-1266` - an Ash resource's declarations are mutated in its module body

The `:ash` preset SHALL mutate, in the body of a module that uses `Ash.Resource`, the top-level sections `policies`, `field_policies`, `actions`, `attributes`, `relationships`, `validations`, `changes`, `calculations` and `aggregates`, by these operators: `policy_flip` (`authorize_if` and `forbid_if` swapped), `expr_comparison` (a comparison flipped inside `expr(...)`), `allow_nil` (`allow_nil? true` and `false` swapped, an absent `allow_nil?` set to its opposite default) and `drop_entry` (one `change` or `validate` entry removed). A section SHALL be a scope unit named `Module#section`: the diff scope SHALL select a section whose lines meet the diff, and `--module` or `--file` SHALL select every section. The mutant SHALL be compiled as the whole module with that one node replaced, and a mutant that a DSL transformer or verifier refuses SHALL end `invalid`.

#### Scenario: a loosened policy is caught {#verification/FR-1266/S1}
- **GIVEN** a fixture resource whose policy has `forbid_if actor_attribute_equals(:role, :guest)` and a test that a guest is refused
- **WHEN** its `policies` section is mutated with `operators: [:ash]`
- **THEN** the `policy_flip` mutant reading `authorize_if` is `killed`

#### Scenario: a dropped validation survives an untested path {#verification/FR-1266/S2}
- **GIVEN** an action with `validate present(:amount)` and no test of a missing amount
- **WHEN** the `actions` section is mutated
- **THEN** the `drop_entry` mutant without that `validate` is `survived` and names `Module#actions`

#### Scenario: a diff in one section mutates only that section {#verification/FR-1266/S3}
- **WHEN** only a line inside `attributes do` changed against the base
- **THEN** every planned `:ash` mutant belongs to `Module#attributes`

#### Scenario: a mutant the DSL refuses is invalid {#verification/FR-1266/S4}
- **GIVEN** a mutant whose module fails a Spark verifier when compiled
- **WHEN** it runs
- **THEN** it is `invalid`, not `killed`

### Requirement: `verification/FR-1267` - focus names the places worth mutating

`mutation: [focus: [glob]]` SHALL name the source files worth mutating, matched like `sources:`. `--focus` SHALL select every unit (`def` and `defp` functions, and `:ash` sections when that preset is on) of every file both `sources:` and `focus:` match. When `focus:` is set, the diff scope with no named scope (`verification/FR-021`) SHALL keep only focus files and SHALL print the count of changed functions it left out; `--all-changed` SHALL keep them. A named scope (`--module`, `--file`, `--function`) SHALL ignore `focus:`.

#### Scenario: a diff outside the focus is left out and counted {#verification/FR-1267/S1}
- **GIVEN** `focus: ["lib/**/money/**"]` and a diff touching one function in `lib/app/money/sum.ex` and one in `lib/app/web/page.ex`
- **WHEN** the task runs with no scope option
- **THEN** every mutant belongs to `sum.ex`, and the output says one changed function was left out of focus

#### Scenario: `--all-changed` restores the whole diff {#verification/FR-1267/S2}
- **WHEN** the same run is asked `--all-changed`
- **THEN** mutants of both files are planned

#### Scenario: a named file ignores focus {#verification/FR-1267/S3}
- **WHEN** the run is asked `--file lib/app/web/page.ex`
- **THEN** that file's mutants are planned

### Requirement: `verification/FR-1268` - rotation mutates the least recently mutated focus units first

`--rotate` SHALL need `--budget-minutes` and SHALL order the focus units (`verification/FR-1267`) as: units never mutated, then units whose clause hash changed since their last run, then the rest by the time of their last run, oldest first; it SHALL run them in that order until the budget (`verification/FR-1263`). The history SHALL live in `_build/mutation/history.json`, one row per unit with its clause hash and the time its last run finished, and SHALL record a unit only when every one of its mutants ended other than `not_run`. A unit removed from the tree SHALL be dropped from the history.

#### Scenario: a never-mutated unit goes first {#verification/FR-1268/S1}
- **GIVEN** a history holding units `a` (run 3 days ago) and `b` (run 10 days ago), and a new focus unit `c`
- **WHEN** a rotation runs with a budget that fits one unit
- **THEN** it mutates `c` only, and the history then holds all three

#### Scenario: the oldest goes next {#verification/FR-1268/S2}
- **WHEN** the rotation of S1 runs again with the same budget and no edit
- **THEN** it mutates `b`

#### Scenario: a unit cut by the budget is not recorded {#verification/FR-1268/S3}
- **WHEN** the budget stops a unit with some mutants `not_run`
- **THEN** its history row is unchanged, so the next rotation takes it first among the run ones

#### Scenario: rotate without a budget is refused {#verification/FR-1268/S4}
- **WHEN** the task is asked `--rotate` without `--budget-minutes`
- **THEN** it exits 1 before planning and names the missing flag

### Requirement: `verification/FR-1269` - a weekly run on the loop host files survivors in the inbox

The `loop_host` role of `lagrange_host` SHALL install, for an account with a repository row marked `mutation: true`, the user units `lagrange-mutation-weekly.timer` (`OnCalendar` from `lagrange_loop_mutation_schedule`, default weekly, `Persistent=true`) and `lagrange-mutation-weekly.service`, which runs, for each marked row, `mix gatehouse.mutate --rotate --budget-minutes B --to-inbox` (B from `lagrange_loop_mutation_budget_minutes`) in a clone of the mirror's `main` kept between runs, so `_build/mutation` keeps its history and caches. With no marked row the units SHALL be absent. `--to-inbox` SHALL hand the survivors to the recorder named by `mutation: [inbox:]`, and Lagrange's `Lagrange.Loop.MutationInbox` SHALL open one inbox item per survivor keyed by its stable key, open no second item for a survivor already open, and close the open item of a survivor that the run found `killed` or accepted (`verification/FR-1270`). The weekly run SHALL write no red verdict and fail no gate; a run that could not start or exited non-zero SHALL open one inbox item naming its log.

#### Scenario: a marked row gets the timer {#verification/FR-1269/S1}
- **GIVEN** an account with one row marked `mutation: true` and one not
- **WHEN** the role is played
- **THEN** the timer and service exist and are enabled, the service runs the task for the marked row only, and a second play reports no change

#### Scenario: no marked row, no units {#verification/FR-1269/S2}
- **GIVEN** the units from S1 installed and the row's mark removed
- **WHEN** the role is played
- **THEN** both units are gone and the timer is stopped

#### Scenario: a survivor opens one item, once {#verification/FR-1269/S3}
- **GIVEN** a run with one survivor and `inbox: Lagrange.Loop.MutationInbox`
- **WHEN** the run is asked `--to-inbox` twice
- **THEN** one open item names the survivor's line, and the second run opens none

#### Scenario: a killed survivor closes its item {#verification/FR-1269/S4}
- **WHEN** a test is added that kills the survivor of S3 and the run repeats with `--to-inbox`
- **THEN** that item is closed

#### Scenario: a failed weekly run is an item, not a red verdict {#verification/FR-1269/S5}
- **GIVEN** a marked repository whose test helper does not load the mutant
- **WHEN** the weekly service runs
- **THEN** one inbox item names the run's log, and the verdict stream gains no row for the run

### Requirement: `verification/FR-1270` - an equivalent mutant is accepted once, with a reason

`mix gatehouse.mutate --equivalent MUTANT_ID --reason TEXT` SHALL write one row to the file named by `mutation: [accepted:]` (default `test/mutation_accepted.tsv`): the mutant's stable key, `Module.function/arity` or section, operator, code before and after, the reason, and the date. A blank reason SHALL write nothing and exit 1. Rows SHALL merge by stable key as other keyed rows do (`verification/FR-050`). A planned mutant whose stable key has a row SHALL not run, SHALL not be listed with the survivors, and SHALL be counted once as `accepted` in the summary. A row whose key no planned mutant of its unit matches, when that unit is planned, SHALL be printed as stale with its line.

#### Scenario: an accepted mutant stops being reported {#verification/FR-1270/S1}
- **GIVEN** a survivor that is equivalent (`n * 1` to `n / 1` on an integer path)
- **WHEN** it is accepted with a reason and the run repeats
- **THEN** it is not listed among the survivors, starts no test process, and the summary counts 1 `accepted`

#### Scenario: a blank reason writes nothing {#verification/FR-1270/S2}
- **WHEN** `--equivalent ID --reason " "` runs
- **THEN** the file is unchanged and the task exits 1

#### Scenario: a stale row is named {#verification/FR-1270/S3}
- **GIVEN** an accepted row whose code before no longer appears in its function
- **WHEN** that function is mutated
- **THEN** the run prints the row as stale with its line in the file

#### Scenario: an accepted mutant closes its inbox item {#verification/FR-1270/S4}
- **GIVEN** an open inbox item for a survivor
- **WHEN** it is accepted and the run repeats with `--to-inbox`
- **THEN** the item is closed

### Requirement: `verification/FR-1273` - an in-task run takes the task's tests, a budget in seconds and one warm baseline

`--tests PATH` (repeatable) SHALL replace the closure's pick (`verification/FR-023`) by the named test files for every mutated file of the run; a named file that does not exist SHALL refuse the run before planning, naming it. `--budget-seconds N` SHALL be the budget of `verification/FR-1263` in seconds, and asking it with `--budget-minutes` SHALL refuse the run before planning. Within one clone, the covered record of `verification/FR-1261` SHALL be reused per test file, so a run that repeats after test files were added or changed SHALL start a covered run only over those files and no plain baseline, and the mutated file's own edits SHALL miss the record of every test file whose closure holds it.

#### Scenario: a re-run after a new test covers only that test {#verification/FR-1273/S1}
- **GIVEN** a run with `--tests test/a_test.exs` over a file whose function `f/1` has a survivor
- **WHEN** `test/b_test.exs` is added and the run repeats with `--tests test/a_test.exs --tests test/b_test.exs`
- **THEN** the covered run starts for `test/b_test.exs` only, no plain baseline starts, and the survivor's mutant runs `test/b_test.exs`

#### Scenario: the named tests replace the closure's pick {#verification/FR-1273/S2}
- **GIVEN** a mutated file whose closure picks `test/a_test.exs` and `test/b_test.exs`
- **WHEN** the run is asked `--tests test/a_test.exs`
- **THEN** no covered run, baseline or mutant runs `test/b_test.exs`

#### Scenario: a budget in seconds stops the run {#verification/FR-1273/S3}
- **GIVEN** mutants that each sleep 20 seconds, one job
- **WHEN** the run is asked `--budget-seconds 30`, and then `--budget-seconds 30 --budget-minutes 1`
- **THEN** the first ends within 30 seconds plus the stop grace with the rest `not_run` with reason `budget` and exits 0, and the second exits 1 before planning, naming both flags

#### Scenario: an unknown test path is refused {#verification/FR-1273/S4}
- **WHEN** the run is asked `--tests test/missing_test.exs`
- **THEN** it exits 1 before planning and names `test/missing_test.exs`

### Requirement: `verification/FR-1274` - a task's mutation tally is one line under the task

`mix gatehouse.mutate --tally CHANGE/TASK` SHALL write under that task of `openspec/changes/CHANGE/tasks.md` one line `Mutants: K killed, S survived, E equivalent, T s`, replacing an earlier `Mutants:` line of that task and changing no other line, where, over every run tallied to that task in the clone: S counts the distinct mutants (by stable key) that survived any of them; E counts those of S accepted with `--equivalent` (`verification/FR-1270`); K counts the mutants whose last tallied outcome is `killed` or `timeout`; and T is the sum of those runs' wall seconds, rounded up. The tally SHALL keep the stable keys behind S under `_build/mutation/tally/`, so a later run cannot lower S. A survivor of S that the last run neither killed nor found accepted SHALL add `, O open`, and mutants ended `not_run` with reason `budget` SHALL add `, N not run (budget)`. A run with no unit in scope or whose every mutant ended `not_run` SHALL write `Mutants: skipped (REASON), T s`, with REASON `no unit`, `budget`, `loader` or `baseline`; the same line MAY be written by hand when no run was started. `Gatehouse.OpenSpec.TaskLedger` SHALL accept, under a ticked task, a `Mutants:` note of this form, and SHALL report a `Mutants:` note of another form, or whose E plus O exceeds S, as a finding naming the line; it SHALL NOT require the line and SHALL NOT read a mutation result.

#### Scenario: a first tally names what was found {#verification/FR-1274/S1}
- **GIVEN** a run of 40 seconds over a task's functions with 5 mutants `killed` and 2 `survived`
- **WHEN** it is asked `--tally demo/1.2`
- **THEN** task 1.2 gains the line `Mutants: 5 killed, 2 survived, 0 equivalent, 40 s, 2 open` and no other line of the file changes

#### Scenario: a re-tally after a killing test and an accept keeps S {#verification/FR-1274/S2}
- **GIVEN** the tally of S1, then a test that kills one survivor and `--equivalent` with a reason for the other
- **WHEN** the run repeats for 20 seconds with `--tally demo/1.2`
- **THEN** task 1.2 holds the one line `Mutants: 6 killed, 2 survived, 1 equivalent, 60 s`

#### Scenario: nothing in scope is a skip {#verification/FR-1274/S3}
- **WHEN** a run with no unit in scope is asked `--tally demo/1.2`
- **THEN** task 1.2 gains `Mutants: skipped (no unit), T s` with T the run's seconds

#### Scenario: the tick check accepts the line and names a malformed one {#verification/FR-1274/S4}
- **GIVEN** an agent's diff ticking three tasks, one with `Mutants: 5 killed, 2 survived, 1 equivalent, 60 s`, one with no `Mutants:` line, and one with `Mutants: 3 killed, 1 survived, 2 equivalent, 9 s`
- **WHEN** the `task_ledger` step runs
- **THEN** its only finding names the third task's line

### Requirement: `verification/FR-1275` - the implementer mutates what its task changed, inside a budget

For a task without a `{no-behavior:` mark in a change whose blast radius is `coupled` or `critical`, the runner SHALL end the coder prompt's budget field with `mutation B s`, where B is the smaller of 300 and a tenth of the median wall seconds of the repository's last 20 `closed` task outcomes, rounded down, and 180 while fewer than 5 are recorded; for any other task the prompt SHALL name no mutation budget. `lagrange-lane-protocol` SHALL state, for a coder and for a lane agent: when the prompt names `mutation B s`, or, in a lane whose prompt names none, when the change is `coupled` or `critical` and the task changed behaviour (B then 180), the agent SHALL, after the task's tests are green and before its closing note or task commit, run `mix gatehouse.mutate` over only the functions and sections the task's diff changed (`--base HEAD --all-changed`, or `--function M.f/a` for each), with `--tests` naming the task's test files, `--budget-seconds` the budget left and `--tally CHANGE/TASK`; kill each survivor with a test in the same task or accept it with `--equivalent ID --reason TEXT`; repeat the run once within the budget left; and spend no more than B seconds in all. When the budget left cannot hold a run, the agent SHALL write `Mutants: skipped (budget), T s` and go on. A budget cut or an open survivor SHALL NOT fail the task, refuse its tick, hold its commit or start a repair round.

#### Scenario: a coupled behaviour task gets a budget from the loop's own pace {#verification/FR-1275/S1}
- **GIVEN** a `coupled` change and 20 `closed` task outcomes whose median wall time is 1500 seconds
- **WHEN** the coder prompt of one of its behaviour tasks is built
- **THEN** its budget field ends with `mutation 150 s`

#### Scenario: the cap and the default {#verification/FR-1275/S2}
- **WHEN** the median of the last 20 outcomes is 5000 seconds, and then only 3 outcomes are recorded
- **THEN** the budget field ends with `mutation 300 s`, and then with `mutation 180 s`

#### Scenario: no budget where no mutation is due {#verification/FR-1275/S3}
- **WHEN** the coder prompt is built for a task of a `contained` change, and for a `{no-behavior: documentation}` task of a `critical` change
- **THEN** neither prompt names `mutation`

#### Scenario: the shipped skill tells the agent when and how {#verification/FR-1275/S4}
- **WHEN** the `lagrange-lane-protocol` skill shipped by `gatehouse_openspec` is read
- **THEN** it names `mutation B s`, `coupled` and `critical`, `mix gatehouse.mutate`, `--tests`, `--budget-seconds`, `--tally`, `--equivalent` and `Mutants: skipped (budget)`, and says that a budget cut never blocks a task

#### Scenario: a skipped or open tally closes the task as any other {#verification/FR-1275/S5}
- **GIVEN** a coder turn whose task's diff holds `Mutants: 4 killed, 1 survived, 0 equivalent, 170 s, 1 open`
- **WHEN** the runner checks and commits the task
- **THEN** the task is ticked and committed with no repair round, and the runner starts no `mix gatehouse.mutate`

### Requirement: `verification/FR-1276` - metrics show what in-task mutation costs and finds, per week

When the runner closes a task it SHALL read the task's `Mutants:` line (`verification/FR-1274`) from its notes and SHALL add its figures to the task's `closed` outcome: killed, survived, equivalent, open, not run, the skip reason and the seconds. `mix lagrange.loop metrics` SHALL print, after the day rows of `coding-loop/FR-275`, one row per ISO week the window meets, with: the tasks with a line; the mean mutation seconds per task with a line; the mutation share, the sum of their mutation seconds over the sum of their wall seconds, with its target of 10%; the tasks skipped or cut by the budget; the survivors found (sum of S); the survivors killed (sum of S minus E minus O); the equivalents; and the behaviour tasks of `coupled` or `critical` changes closed without a line. `metrics --mutation --json` SHALL print those week rows as a list of maps, and `metrics --json` SHALL print the rows of `coding-loop/FR-275` unchanged. When a task's close lifts its ISO week's share above 10% with at least 5 tasks with a line that week, the runner SHALL open one inbox item `kind: "mutation_share"` for the orchestrator, keyed `mutation_share:<ISO year>-W<week>`, naming the share, the target and the three tasks with the most mutation seconds; a later close the same week SHALL open no second item.

#### Scenario: a week's figures {#verification/FR-1276/S1}
- **GIVEN** in one ISO week three closed behaviour tasks of a `coupled` change: one of 1000 s with `Mutants: 5 killed, 2 survived, 1 equivalent, 60 s`, one of 2000 s with `Mutants: skipped (budget), 180 s`, and one of 1500 s with no line
- **WHEN** `metrics --mutation --json` runs
- **THEN** the week shows 2 tasks with a line, 120 seconds per task, a share of 8.0% against 10%, 1 skipped by budget, 2 survivors found, 1 killed, 1 equivalent and 1 task without a line

#### Scenario: a share over target raises one item {#verification/FR-1276/S2}
- **GIVEN** four tasks with a line in ISO week 2026-W46 at a share of 9%
- **WHEN** a fifth closes and lifts the share to 12%, and then a sixth closes at 13%
- **THEN** one open item `mutation_share` keyed `mutation_share:2026-W46` names 12.0% and 10%, and the sixth close opens none

#### Scenario: the day rows stay as they were {#verification/FR-1276/S3}
- **WHEN** `metrics --json` runs over the days of S1
- **THEN** it prints the day and total rows of `coding-loop/FR-275` only, with the same keys as before

## MODIFIED Requirements

### Requirement: `verification/FR-020` — mutation testing runs only when asked

`mix gatehouse.mutate` SHALL run only when a person or an agent invokes it,
or when the weekly unit of `verification/FR-1269` starts it. No
`precommit`, `prepush`, `verify`, `test.lanes` or `test.affected` step, no
step `Gatehouse.Steps` builds, no preset, no git hook and no CI workflow
SHALL invoke it, directly or through a function it calls. Its results
SHALL NOT fail any gate, and the weekly run SHALL NOT write a red verdict.
The implementer's in-task run of `verification/FR-1275` is an agent's
invocation: no runner check, gate step or hook SHALL start it, and a
budget cut or a survivor SHALL NOT refuse a task's tick or commit. Reading
the form of a task's `Mutants:` line (`verification/FR-1274`) reads no
mutation result.

#### Scenario: no gate runs the task {#verification/FR-020/S1}
- **WHEN** the repository's gate aliases, the functions they call, its git hooks and its CI workflows are read
- **THEN** a `mutate` alias exists and none of them invokes `mix gatehouse.mutate`

#### Scenario: no built-in step or preset runs mutants {#verification/FR-020/S2}
- **WHEN** every step `Gatehouse.Steps` can build and every gate of every preset in `Gatehouse.Preset` are listed
- **THEN** none calls `Gatehouse.Mutation` or `mix gatehouse.mutate`
