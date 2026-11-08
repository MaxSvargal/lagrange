## ADDED Requirements

### Requirement: `testing/FR-1040` — every suite a lane runs records its passes

Every app suite a test lane runs SHALL record its passes and skips in the store the lane names, as `testing/FR-003` defines them. A lane whose tests ran with no failure and which recorded no pass and no skip SHALL fail, naming its app's `test/test_helper.exs`.

#### Scenario: a host suite pass is kept {#testing/FR-1040/S1}
- **GIVEN** a `lagrange_host` test file that passed in its lane
- **WHEN** `mix test.affected` runs again and nothing in the file's closure changed
- **THEN** the file is not selected

#### Scenario: a helper that leaves the recorder out {#testing/FR-1040/S2}
- **GIVEN** an app whose `test/test_helper.exs` starts ExUnit without the recorder
- **WHEN** its lane runs and every test passes
- **THEN** the lane fails, and its message names that `test/test_helper.exs`

#### Scenario: a second run after a failure {#testing/FR-1040/S3}
- **GIVEN** a gate run in which one test file failed and every other selected file passed
- **WHEN** the gate runs again on the same tree
- **THEN** it selects the failed file and no file that passed

### Requirement: `testing/FR-1041` — a tier lane's key covers the inputs its tier declares

Each tier with a gate lane SHALL declare in the tier registry, for each directory its lane runs in, the repository paths outside the Elixir closure that its tests read, or `:all`. The key a tagged file is recorded under in the tier's store SHALL cover its closure and those paths. A gate tier with no declaration SHALL fail the step that plans the tier lanes, naming the tier. A tier that declares `:all` SHALL run its lane on every gate run.

#### Scenario: a role edit makes the host tier due {#testing/FR-1041/S1}
- **GIVEN** every `integration_docker` file of `lagrange_host` recorded passing in the tier's store
- **WHEN** a file under `packages/lagrange_host/priv/ansible/roles/` changes and the tier lanes are planned
- **THEN** the `lagrange_host` tier lane runs

#### Scenario: a docs edit leaves the host tier recorded {#testing/FR-1041/S2}
- **GIVEN** every `integration_docker` file of `lagrange_host` recorded passing in the tier's store
- **WHEN** only a file under `docs/` changes and the tier lanes are planned
- **THEN** no `lagrange_host` tier lane runs, and the plan prints that every tagged file is recorded passing

#### Scenario: a tier with no declaration {#testing/FR-1041/S3}
- **GIVEN** a tier registry entry with a gate lane and no `inputs:`
- **WHEN** the tier lanes are planned
- **THEN** the step fails naming the tier

#### Scenario: a tier that declares everything {#testing/FR-1041/S4}
- **GIVEN** a tier declaring `inputs: :all`, every tagged file of which is recorded passing
- **WHEN** the tier lanes are planned
- **THEN** its lane runs every tagged file

### Requirement: `testing/FR-1042` — the template build reuses the package's dependency builds

When the test template is built in a build path of its own, the lane runner SHALL first seed that build path with each hex dependency build of the package's own test build, under the rules of `testing/FR-934`. A seeded dependency SHALL NOT be compiled again by the template build unless Mix finds it stale. Seeding SHALL leave the package's test build unchanged.

#### Scenario: a first template build {#testing/FR-1042/S1}
- **GIVEN** a package whose `_build/test` holds a finished build of every hex dependency, and no template build path
- **WHEN** the template is built
- **THEN** the build compiles no hex dependency, and the template's tables are the same as a cold build's

#### Scenario: a test build still compiling {#testing/FR-1042/S2}
- **GIVEN** a hex dependency whose `_build/test` build has `ebin` and no `.app`
- **WHEN** the template is built
- **THEN** the template build compiles that dependency itself

#### Scenario: a dependency the package configures {#testing/FR-1042/S3}
- **GIVEN** a hex dependency that the package's `config/` configures
- **WHEN** the template build path is seeded
- **THEN** that dependency is not seeded

### Requirement: `testing/FR-1072` — a Molecule file's tier key covers its scenario's inputs

When a tier declares `{:scenario, fallback}` for a directory, the key of a tagged file there that names one Molecule scenario by a literal SHALL cover the file's closure, that scenario's folder, every role directory its converge reaches, the Ansible files under no role, and the harness files the scenario runs in. It SHALL NOT cover a role the scenario does not reach. A tagged file that names no scenario, or names one by a non-literal, SHALL be keyed over `fallback`. A pass recorded by a lane's tier run SHALL hold for the gate whenever the key is the same.

#### Scenario: a role another scenario converges {#testing/FR-1072/S1}
- **GIVEN** the `cohost` and `escrow` Molecule files recorded passing in the tier's store, and a role only `escrow` reaches
- **WHEN** a task file of that role changes and the tier lanes are planned
- **THEN** the lane runs the `escrow` file and not the `cohost` file

#### Scenario: a role reached by include {#testing/FR-1072/S2}
- **GIVEN** a scenario whose `converge.yml` reaches a role through `include_role` only, recorded passing
- **WHEN** a template of that role changes
- **THEN** the scenario's file is due

#### Scenario: a file under no role {#testing/FR-1072/S3}
- **GIVEN** every Molecule file of `lagrange_host` recorded passing
- **WHEN** a file under `priv/ansible/group_vars/` changes
- **THEN** every Molecule file of `lagrange_host` is due

#### Scenario: a lane's pass holds at landing {#testing/FR-1072/S4}
- **GIVEN** a lane worktree whose `mix test.tiers` recorded the `cohost` file passing
- **WHEN** the lane is merged onto a `main` that changed only roles `cohost` does not reach, and the gate plans the tier lanes on the merge
- **THEN** the `cohost` file is not run

#### Scenario: a file with no scenario name {#testing/FR-1072/S5}
- **GIVEN** a tagged file that runs no `LagrangeHost.Molecule.run/4` with a literal name
- **WHEN** any file its `fallback` matches changes
- **THEN** the file is due

### Requirement: `testing/FR-1073` — a gate runs its likely failures first and stops at the first

The pass store SHALL record each test file whose run failed, by its path, and a later pass of that path SHALL remove the record. The lane runner SHALL rank each selected file. A file with a failure record ranks first. A changed test file, or one that directly references a changed file, ranks next. Other files rank by their reference distance to the nearest changed file, and a file with no reference path to a changed file ranks last. Lanes SHALL start in rank order, a gate tier lane split by rank. A step that fails the gate SHALL start no further lane once one of its lanes has failed, SHALL let running lanes finish and record, and SHALL name each lane it did not start. `GATEHOUSE_KEEP_GOING=1` SHALL start every lane.

#### Scenario: last run's failure goes first {#testing/FR-1073/S1}
- **GIVEN** a file that failed in its last recorded run and is selected again with nine others, at one lane at a time
- **WHEN** the lanes start
- **THEN** the first lane holds that file

#### Scenario: a pass clears the record {#testing/FR-1073/S2}
- **GIVEN** a file with a failure record
- **WHEN** the file passes
- **THEN** the record is gone and the file no longer ranks first

#### Scenario: nearer the change goes earlier {#testing/FR-1073/S3}
- **GIVEN** a change to module A, a test that references A, a test that references B which references A, and a test selected only because `mix.lock` changed
- **WHEN** the lanes start at one lane at a time
- **THEN** they start in that order

#### Scenario: the first failure stops new lanes {#testing/FR-1073/S4}
- **GIVEN** a blocking step with three lanes at one lane at a time, the first of which fails
- **WHEN** the step runs
- **THEN** the other two do not start, the step fails naming them, and with `GATEHOUSE_KEEP_GOING=1` all three run

### Requirement: `testing/FR-1074` — a heavy tier's preflight runs before its first container

A gate tier MAY declare `preflight:` in the tier registry, a list of commands and test globs that start no container. The lane runner SHALL run a tier's preflight before the tier's first lane. A preflight failure SHALL fail the tier's step and SHALL start none of the tier's lanes.

#### Scenario: a preflight failure starts no container {#testing/FR-1074/S1}
- **GIVEN** a tier whose preflight runs a command that fails, and a `docker` on the path that records each call
- **WHEN** the tier lanes run
- **THEN** the step fails naming the preflight command, and `docker` is never called

#### Scenario: a passing preflight lets the tier run {#testing/FR-1074/S2}
- **GIVEN** a tier whose preflight passes
- **WHEN** the tier lanes run
- **THEN** the preflight runs first and each due tier lane starts after it

### Requirement: `testing/FR-1075` — a guard a product runs over Lagrange has a platform-side check

Each guard a canary product runs over its Lagrange dependency SHALL be listed in `ops/consumer_guards.exs` with the Lagrange gate step or test file that finds the same problem in Lagrange's own tree. A row whose platform check names no gate step and no test file SHALL fail precommit, naming the row. When the canary reports a product test failing that reads `deps/lagrange` and has no row, the report SHALL name it as an unmirrored guard.

#### Scenario: a row with no platform check {#testing/FR-1075/S1}
- **GIVEN** a row whose platform check names a test file that does not exist
- **WHEN** precommit runs
- **THEN** the check fails naming the product, its guard and the missing file

#### Scenario: an unmirrored guard fails in the canary {#testing/FR-1075/S2}
- **GIVEN** a canary product whose failing test reads `deps/lagrange` and has no row
- **WHEN** the canary reports that product
- **THEN** its line names the test as an unmirrored guard

## MODIFIED Requirements

### Requirement: `testing/FR-001` — a test file's closure is what can change its outcome

Every test file under `apps/*/test` and `packages/*/test` SHALL have a
closure: the set of repository files whose change can change the file's
outcome. The closure SHALL hold the test file, its app's
`test/test_helper.exs`, every source file defining a module either of them
references (test support included), and, transitively, every source file
defining a module those reference. A reference to a port
listed in `ops/ports.exs` SHALL add the port's file and the file of the
implementation the test environment configures for it, and SHALL NOT add
the port's other implementations. Every closure SHALL hold `mix.lock`,
every file under `config/`, every migration, the lane table, the tier
registry and the `tests:` settings of the gate configuration.

#### Scenario: the closure follows references {#testing/FR-001/S1}
- **WHEN** a test references module A, A references B, and nothing references C
- **THEN** the test's closure holds A's and B's files and not C's

#### Scenario: a port is crossed only to its configured implementation {#testing/FR-001/S2}
- **WHEN** a test references a port whose test-environment implementation is F, and the port has another implementation R
- **THEN** the closure holds the port's file and F's file, and not R's

#### Scenario: configuration and migrations are in every closure {#testing/FR-001/S3}
- **WHEN** any test's closure is computed
- **THEN** it holds `mix.lock`, every file under `config/` and every migration

#### Scenario: a module the helper calls {#testing/FR-001/S4}
- **GIVEN** an app whose `test/test_helper.exs` calls a test kit module that none of its test files references, and a second app whose helper does not call it
- **WHEN** that module's file changes
- **THEN** every test file of the first app is selected, and no test file of the second app is selected for it

#### Scenario: the lane table and tier registry {#testing/FR-001/S5}
- **WHEN** `ops/lib/lanes.ex`, `ops/lib/tier_lanes.ex` or `ops/tiers.exs` changes
- **THEN** every test file is selected

#### Scenario: the gate configuration {#testing/FR-001/S6}
- **WHEN** `.gatehouse.exs` changes outside its `tests:` settings
- **THEN** a test file is selected only when its closure holds `.gatehouse.exs` through a reference of its own

### Requirement: `testing/FR-295` — the products are built at Lagrange HEAD

After a push to main lands, the pre-push hook SHALL start a background run that builds each product named in the canary file against the pushed commit. It SHALL fetch the product's dependencies and compile it with warnings as errors, and SHALL stop that product at the first of the two that fails. After a clean compile it SHALL run the product's precommit gate and its test suite, each whatever the other's result, and SHALL report each product's result with every failed step and the Lagrange commit, in its log and its ledger row. A product's failure SHALL be reported and SHALL NOT fail the push. A product the canary file declares blocking SHALL instead be built before the push, by the push gate's `canary` step. A blocking product that fails, or that cannot be fetched, SHALL fail the push. A push that does not land SHALL build no product. The next push gate SHALL print the last landed commit's canary result before its first step.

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

#### Scenario: no blocking product, no wait {#testing/FR-295/S5}
- **GIVEN** a canary file that declares no product blocking
- **WHEN** the push gate runs
- **THEN** its `canary` step builds no product and passes, printing that the products run after the push

#### Scenario: the run waits for the push to land {#testing/FR-295/S6}
- **GIVEN** a trunk push the hook has accepted, and a remote whose `main` is not yet the pushed commit
- **WHEN** the remote's `main` becomes the pushed commit
- **THEN** the run builds each product then, and when the remote never moves within its limit it builds nothing and says so

#### Scenario: the next push gate prints the last result {#testing/FR-295/S7}
- **GIVEN** a landed commit whose background canary reported a product failing
- **WHEN** a push gate starts in any worktree
- **THEN** it prints that product's line and the commit, marked `warned`, before its first step

### Requirement: `testing/FR-923` — a step's recorded outcome is what happened

The gate summary and the ledger SHALL record a step that found a problem and does not block as `warned`. A rerun SHALL NOT reuse a recorded outcome when the state that step inspected has changed, including another checkout it inspects.

#### Scenario: a canary failure {#testing/FR-923/S1}
- **WHEN** a product's precommit fails during the canary run after a push
- **THEN** the canary's ledger row and its report say `warned`, name the failed product step, and the push stays landed

#### Scenario: a product moved between two runs {#testing/FR-923/S2}
- **WHEN** the canary reran with the same framework source and a new product commit
- **THEN** the step runs again and does not report an earlier result

#### Scenario: a clean clone {#testing/FR-923/S3}
- **WHEN** the canary runs a product's precommit in a fresh clone
- **THEN** no step reports unaffected because of an empty diff

### Requirement: `testing/FR-935` — heavy runs on one machine take turns

A full run of the test lanes, a push gate, the canary run after a push, a Molecule scenario and a
test's image build SHALL run
one at a time across every worktree on the machine, the second waiting and printing who holds the
lock. Inside a run, its container scenarios and image builds SHALL take turns with each other, so
the Docker VM's peak is the largest of them and not their sum, while its lanes still run side by
side. The lock SHALL be held only by the process doing the work, and the kernel SHALL free it the
moment that process dies, with nothing left for anyone to kill or clean up.
While a heavy run holds the lock, a light run (`mix test`, `mix test.affected` without `--gate`,
a `mix test.lanes` lane set or `mix precommit`) SHALL wait before it starts and a
`mix precommit` SHALL wait before each step, printing who holds the lock, and SHALL take
nothing. A heavy run's own children SHALL NOT wait. `GATEHOUSE_HEAVY_YIELD=0` SHALL skip the wait.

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

#### Scenario: a light run waits for a heavy run {#testing/FR-935/S8}
- **WHEN** a `mix test` starts while another process holds the lock
- **THEN** it runs no test until the lock frees, prints the holder's label, pid and directory, and a second light run waiting beside it does not wait on it

#### Scenario: a precommit stops between steps {#testing/FR-935/S9}
- **WHEN** a heavy run takes the lock while a `mix precommit` is inside a step
- **THEN** that step finishes, the next waits until the lock frees, and with `GATEHOUSE_HEAVY_YIELD=0` it does not wait

#### Scenario: a light run waits on no heavy run {#testing/FR-935/S19}
- **WHEN** a heavy run holds the machine and a test suite starts, and a `mix precommit` runs
- **THEN** the suite starts at once and every step of the precommit runs, each without waiting

#### Scenario: the count of heavy runs is configurable {#testing/FR-935/S20}
- **WHEN** `GATEHOUSE_HEAVY_RUNS` is 2 and three heavy runs ask for the lock, and again with the variable unset, 0 or not an integer and two ask
- **THEN** the first two of the three run side by side, the third waits until one is out, a child of the second holder is inside its run, and with the variable unset, 0 or not an integer the second waits for the first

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
