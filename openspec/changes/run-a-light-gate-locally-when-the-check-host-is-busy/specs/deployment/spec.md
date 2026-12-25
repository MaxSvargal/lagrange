## ADDED Requirements

### Requirement: `deployment/FR-2022` - a light gate the check host answers busy runs at once in the loop host's warm checkout

When every seat of the check host refuses a mix command of `lagrange-mix` (`deployment/FR-1676`) with exit 75 before a seat took the run, and the command is a light gate, any command but `lagrange.loop`, `prepush` and `gatehouse.heavy`, the shim SHALL run it at once in the repository's warm checkout on its own host, `LAGRANGE_MIX_WARM/REPO`, instead of waiting for a seat. It SHALL hold the checkout's lock for the run, so one local run of a repository runs at a time and a second waits on the lock; check the sent work tree out detached there; run it through `lagrange-mix-seat` at nice 19 with `LAGRANGE_MIX_RUN=local:PID`; and put the checkout back at its HEAD afterwards. Its output, exit, changed files, index, commit and verdict rows SHALL come back as a seat's do. A run that cannot start there, with no warm checkout, a `mix.lock` of the sent tree other than the warm checkout's, or a sent tree the checkout cannot fetch, SHALL record no verdict and print one line saying why, and the command SHALL wait for a seat as `deployment/FR-1676` sets. A heavy gate SHALL wait for a seat as before. Each verdict row the shim appends to the checkout's record SHALL carry `host`, `local` for a local run and the check host for a seat's.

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

`lagrange-mix` SHALL run a command that reads only the source tree at once in the caller's own tree, on the build that tree has: `format`, `gatehouse.openspec.task`, and `gatehouse.step` naming only `readonly`, `test_integrity`, `task_ledger` and `source_rules`, each of the last two only while its step in the project's gates needs no compile. Such a run SHALL take no lane-gate seat, no fallback slot and no Mix build lock, SHALL call its Mix task by module so that no project alias runs before it, and SHALL compile nothing. `source_rules` SHALL need the compile only when the project names or ships rule modules of its own, or a dependency's rule modules are not built. A command that cannot start so, with no build of its task or a formatter plugin that is not built, SHALL say why in one line and go to a seat as `deployment/FR-1676` and `deployment/FR-2022` set.

#### Scenario: a source-tree command runs beside held seats and a held build lock {#deployment/FR-9364/S1}
- **GIVEN** every seat of the repository held, the tree's Mix build lock held, and a project whose alias compiles before `gatehouse.step`
- **WHEN** `format FILE`, `gatehouse.step readonly` or `gatehouse.openspec.task` runs through the shim
- **THEN** it runs at once in the caller's tree, takes no seat, compiles nothing, and exits with the task's exit

#### Scenario: a step that needs compiled code still waits {#deployment/FR-9364/S2}
- **GIVEN** the seats of S1 and a project that holds its own rule modules
- **WHEN** `gatehouse.step source_rules` or `gatehouse.step credo` runs through the shim
- **THEN** it does not run in place and goes to a seat or the warm checkout

### Requirement: `deployment/FR-12240` - the shim makes and keeps the warm checkout from the loop's seed

With `LAGRANGE_MIX_WARM_SEED` set, which the `loop_host` role sets to the loop's seed pool (`coding-loop/FR-446`), `lagrange-mix` SHALL make the warm checkout of `deployment/FR-2022` itself on its first use, while this host has room and the sent tree's `mix.lock` is that of its merge base with main: a clone sharing the origin's objects, its `deps` hard-linked and its dependency builds copied from the seed of that `mix.lock`, else fetched. The fill SHALL run beside the command, which takes the first of a free seat and the filled checkout. It SHALL fill a checkout it made again when that `mix.lock` moved, and remove one that no run used for 7 days. It SHALL never fill or remove a checkout a person placed. Neither the fill nor the run SHALL read or write the caller's repository or build through an inherited git or Mix variable.

#### Scenario: the first busy light run makes the checkout {#deployment/FR-12240/S1}
- **GIVEN** no warm checkout, a seed pool, and a caller with `GIT_DIR`, `GIT_INDEX_FILE` and `MIX_BUILD_ROOT` set
- **WHEN** a busy light gate runs through the shim
- **THEN** it says the checkout is being filled, then runs in the new warm checkout whose `deps` came from the seed, and the caller's branch, HEAD and build are as before

#### Scenario: a made checkout follows the mix.lock of main {#deployment/FR-12240/S2}
- **GIVEN** a checkout the shim made, a moved `mix.lock` on main, and no seed of it
- **WHEN** a busy light gate of a tree with the new `mix.lock` runs
- **THEN** the checkout is filled again, its `deps` fetched, and the gate runs there; a seat that frees during a fill takes the gate

#### Scenario: an unused made checkout goes {#deployment/FR-12240/S3}
- **GIVEN** a made checkout last used 9 days ago, one used yesterday, and one a person placed
- **WHEN** the shim runs
- **THEN** only the first is removed
