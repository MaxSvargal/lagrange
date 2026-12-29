## ADDED Requirements

### Requirement: `deployment/FR-2022` - a light gate the check host answers busy runs at once in the loop host's warm checkout

When every seat of the check host refuses a mix command of `lagrange-mix` (`deployment/FR-1676`) with exit 75 before a seat took the run, and the command is a light gate, any command but `lagrange.loop`, `prepush` and `gatehouse.heavy`, the shim SHALL run it at once in the repository's warm checkout on its own host, `LAGRANGE_MIX_WARM/REPO`, instead of waiting for a seat. It SHALL hold the checkout's lock for the run, so one local run of a repository runs at a time and a second waits on the lock; check the sent work tree out detached there; run it through `lagrange-mix-seat` at nice 19 with `LAGRANGE_MIX_RUN=local:PID`; and put the checkout back at its HEAD afterwards. During the run the checkout's branch `main` SHALL be the sender's base, the merge base of its HEAD and its `main`, so a gate that compares with `main` judges only the sender's own commits. Its output, exit, changed files, index, commit and verdict rows SHALL come back as a seat's do. A mix command such a run starts with a database server named in `PGHOST` SHALL run beside it, never on a seat, which gets neither that address nor its password. A run that cannot start there, with no warm checkout, a `mix.lock` of the sent tree other than the warm checkout's, or a sent tree the checkout cannot fetch, SHALL record no verdict and print one line saying why, and the command SHALL wait for a seat as `deployment/FR-1676` sets. A heavy gate SHALL wait for a seat as before. Each verdict row the shim appends to the checkout's record SHALL carry `host`, `local` for a local run and the check host for a seat's.

#### Scenario: a busy light gate runs locally and records host local {#deployment/FR-2022/S1}
- **GIVEN** a loop host whose check host answers exit 75 and a warm checkout of the repository with the work tree's `mix.lock`
- **WHEN** a gate command runs through the shim
- **THEN** it runs in the warm checkout at nice 19 with no seat and no fallback line, the file it changed comes back to the work tree, its verdict row lands in the checkout's record with `"host":"local"`, and the warm checkout is back on its branch and clean

#### Scenario: a busy heavy gate waits as before {#deployment/FR-2022/S2}
- **GIVEN** the same host and warm checkout
- **WHEN** `mix prepush` runs through the shim
- **THEN** it says it waits for the first free seat and runs on the seat, and nothing runs in the warm checkout

#### Scenario: a second local run waits on the lock {#deployment/FR-2022/S3}
- **GIVEN** another local run holds the warm checkout's lock
- **WHEN** a busy light gate goes to the warm checkout
- **THEN** it says another local run holds the checkout, waits, and runs there once the lock is free

#### Scenario: a changed mix.lock skips the local run {#deployment/FR-2022/S4}
- **GIVEN** a work tree whose `mix.lock` differs from the warm checkout's, or no warm checkout at all
- **WHEN** a busy light gate runs through the shim
- **THEN** it says why the local run cannot start, records no verdict, waits for the first free seat and runs there

#### Scenario: a gate compares with the sender's main {#deployment/FR-2022/S5}
- **GIVEN** a warm checkout cloned before the last landing, and a sender with one commit over the `main` of now
- **WHEN** a busy light gate runs in the warm checkout
- **THEN** `main` there is the landed commit for the run, and the one the checkout had after it

### Requirement: `deployment/FR-9363` - a lane-gate request of a queued or running spec and tree joins that run

A `lagrange-lane-gate` request whose gate spec, `--files` and tree equal those of a run of the same repository queued or running on the host SHALL join that run instead of taking a seat or a queue place: one execution, each joined client getting the run's log, exit and result as the run's own client does. This SHALL hold for `step:NAME`, `precommit-step:NAME`, `files:` and `mix:SPEC` gates as for `precommit` and `prepush` (`deployment/FR-447`); a `mix:SPEC` joiner SHALL get the same result archive on stdout. A `mix:SPEC` whose command writes the tree, `format` without `--check-formatted` or a `--fix`, SHALL join only a run of the same SPEC, which the key already holds.

#### Scenario: three step requests of one tree run once {#deployment/FR-9363/S1}
- **GIVEN** three `mix:SPEC` requests of `gatehouse.step readonly --format json` on tree T, sent while the first runs
- **WHEN** the entry claims them
- **THEN** one seat runs it, the other two print the seat line with `, attached`, and all three exit with its exit and print its result

#### Scenario: another tree takes its own run {#deployment/FR-9363/S2}
- **GIVEN** the run of S1 and a request of the same SPEC on tree U
- **WHEN** the entry claims it
- **THEN** it takes its own seat

### Requirement: `deployment/FR-9364` - a command that reads only the source tree runs in place, with no seat and no compile

`lagrange-mix` SHALL run a command that reads only the source tree at once in the caller's own tree, on a build that tree has, the caller's build root first and the work tree's own `_build` after it: `format`, `gatehouse.openspec.task`, `gatehouse.openspec.tree_check`, `gatehouse.passed` of `precommit` or `prepush`, and `gatehouse.step` naming only `readonly`, `test_integrity` and steps the project's gates declare steady and with no need of a compile. Such a run SHALL take no lane-gate seat, no fallback slot and no Mix build lock, SHALL call its Mix task by module so that no project alias runs before it, and SHALL compile nothing. `source_rules` SHALL need the compile only when a rule module the project names is not built or a source of its application is newer than that build, when the project ships rule modules of its own, or when a dependency's rule modules are not built. A command that cannot start so, with no build of its task or a formatter plugin that is built in none of them, SHALL say why in one line and go to a seat as `deployment/FR-1676` and `deployment/FR-2022` set.

#### Scenario: a source-tree command runs beside held seats and a held build lock {#deployment/FR-9364/S1}
- **GIVEN** every seat of the repository held, the tree's Mix build lock held, and a project whose alias compiles before `gatehouse.step`
- **WHEN** `format FILE`, `gatehouse.step readonly`, `gatehouse.openspec.task`, or what the pre-push hook asks (`gatehouse.passed precommit SHA`, `gatehouse.openspec.tree_check SHA`) runs through the shim
- **THEN** it runs at once in the caller's tree, takes no seat, compiles nothing, and exits with the task's exit

#### Scenario: a step that needs compiled code still waits {#deployment/FR-9364/S2}
- **GIVEN** the seats of S1 and a project whose own rule modules are not built
- **WHEN** `gatehouse.step source_rules` or `gatehouse.step credo` runs through the shim
- **THEN** it does not run in place and goes to a seat or the warm checkout

#### Scenario: an empty copy of the build sends no source command to a seat {#deployment/FR-9364/S3}
- **GIVEN** the seats of S1, a build root of the caller whose `dev` holds no compiled module, and a work tree whose `_build/test` holds the formatter plugin and the gate tasks
- **WHEN** `format FILE` or `gatehouse.step source_rules` runs through the shim
- **THEN** it runs at once on the work tree's build and exits 0

#### Scenario: rule modules built from the sources as they are need no seat {#deployment/FR-9364/S4}
- **GIVEN** the seats of S1 and a project whose `.gatehouse.exs` names a rule module of a dependency in the tree, built after its last edit
- **WHEN** `gatehouse.step source_rules` runs through the shim, and again after a source of that dependency was edited
- **THEN** the first run is in place, and the second goes to a seat or the warm checkout

### Requirement: `deployment/FR-12264` - a wait in an agent's shell call ends with the place in the queue

A run of `lagrange-mix` in an agent's own shell call (`CLAUDECODE` set and no `LAGRANGE_MIX_MAX_WAIT_S`) that finds no seat SHALL end with exit 75 after a quarter of that call's time limit (`BASH_DEFAULT_TIMEOUT_MS`, 120000 when unset). It SHALL say its place in the queue and, once ten runs of the repository are recorded, the expected minutes to a seat: the median of the last 40 runs for each round of seats before it. Unlike any other end of a waiting run (`deployment/FR-12262`), this one SHALL keep the place, and the same command of the same work tree SHALL take it again. The steps the session hook detaches (`testing/FR-1003`) are no shell call of the agent: the hook SHALL set their `LAGRANGE_MIX_MAX_WAIT_S`, 7200 when unset, so they wait for their seat.

#### Scenario: a waiting run returns its place and takes it again {#deployment/FR-12264/S1}
- **GIVEN** a held seat, ten recorded runs of ten minutes, and a command an agent's shell call runs through the shim
- **WHEN** a quarter of the call's limit is over, a detached run comes, the same command runs again and the seat is freed
- **THEN** the first call ends with exit 75, naming place 1 and about 10 minutes, and the second takes the seat before the detached run

#### Scenario: the preparation of a checkout waits for its seat {#deployment/FR-12264/S2}
- **GIVEN** a session hook or a `mix gatehouse.lane.new` started in an agent's shell call
- **WHEN** it prepares the checkout
- **THEN** each step runs with a wait bound of 7200 seconds, or the one the caller set
