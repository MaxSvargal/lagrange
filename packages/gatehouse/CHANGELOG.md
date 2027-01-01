# Changelog

## Unreleased

- The selection of tests builds the compiled links in a heap of the process's own floor: with the floor of the source scans beside the scans a collection passed the 4096 MB cap of a gate step, and the kill failed the landing of a finished task (`verification/FR-904`).
- A loop or answer unit that waits, its VM beside a `sleep` that polls for a gate or the land lock, owes the run slice no growth: its next turn asks for room itself (`testing/FR-12282`). The loop hosts need the new runtime for it.
- Idle loop and answer units owe only the growth that can come at once: their largest shortfalls, one more of them than units that hold a turn's memory, or all of them less the reserve when that is more, where each idle loop was charged a whole turn (`testing/FR-12282`). The loop hosts need the new runtime for it.
- `tests: [quarantine_ceiling: :fail]` makes the `quarantine` step fail on a count over the suite's row, and name the tests; `:report`, the default, prints it as before (`testing/FR-12289`).
- The commit gate refuses a checkout that tracks `assets/package.json` and has no `assets/node_modules` before it runs a step, names `npm ci --prefix assets` and records no verdict (`testing/FR-1839`): the red a step gave for it stayed on the tree after the install.
- A lane table may answer `deferred(name)` with `[touch: [GLOB]]` for a slow lane: a gate that compares with a base starts it only when the diff changes a file of the globs or one its tests reach, and names it in its summary otherwise. The nightly, and any run under `GATEHOUSE_DEFERRED=run`, runs every lane (`testing/FR-2082`).
- The `commit-msg` hook no longer calls a capital first letter lowercase under a collating locale such as `en_US.UTF-8` (`gates/FR-1994`), and the `pre-commit` hook drops a recorded gate environment with a capital in every locale (`testing/FR-2171`).
- `mix gatehouse.handback --quick` ends a lane with one check of the files it changed: compile, format, Credo and the static steps of `handback: [quick: [STEP]]`, one line per finding, exit 75 for what it could not check; `--tests` adds the test files the ticked tasks name (`gates/FR-2003`).
- `Gatehouse.Unwired` counts the `lib/` modules only tests reach against a ceiling that only falls (`verification/FR-12281`); `unwired: [discovery:]` names the places a product finds modules in another way. Off until a product adds its step.
- `land: [checks_after: [unless: GLOBS]]`: `mix gatehouse.hotfix.land` pushes a range that changed none of `GLOBS` after its build, guards and tests, and leaves the Ash sections, static and OpenSpec checks to the proof of the landed `main` (`landing/FR-015`). The tests of a landing refuse only failures its base does not have; `Gatehouse.Landing.tests/4` (`landing/FR-016`).
- `mix gatehouse.step task_ledger` runs in a project whose gates do not list it (`coding-loop/FR-12492`).
- `mix gatehouse.hotfix.land` runs `guards` right after the merge, before the compile, and a batch that splits prints the line that failed and the last 30 lines of the step (`landing/FR-010`). The commit of regenerated files runs no gate in its hook: a batch holding an approved test removal was refused at a commit of generated files (2026-12-31).
- The landing lock of a live process of another account is kept: `kill -0` fails for one, so a second landing took over its lock and its worktree (`coding-loop/FR-12474`).
- A selection whose planned wall time is longer than the time left before `GATEHOUSE_RERUNS_UNTIL` says so before its first lane and is cut into parts that each fit: one runs here, one on each other host's seat with room (`testing/FR-12281`). Under `GATEHOUSE_LOCAL_ONLY=1` this needs `GATEHOUSE_PARTS=1` in the host's gate row; without it the line is printed and all of it runs here.
- A run stopped at its wall keeps the times and the whole-file skips of the files it finished, not their passes alone, and a `defmodule` inside a string or a `quote` of a test file no longer holds its pass back until the suite ends (`testing/FR-2045`). A pass merged by `GATEHOUSE_SHARED_PASSES` keeps the time its store recorded it, so two hosts reading each other's store still prune it (`testing/FR-2079`).
- `mix gatehouse.hotfix.land` ends with exit 75 when the host had no room for a step, or stopped it: it splits no batch and names no branch red (`landing/FR-014`).
- A selection by function builds its graph in a heap that starts at a size for the files it scans, about 370 MB for 6,900 files, and takes about 8 % less processor time. The result does not change.
- The commit gate removes the variables git sets for its hook, the author of the commit among them, before it starts a step (`testing/FR-12280`): a repository a test made recorded the hook's author, so a test green outside the hook refused the commit.
- The commit gate names the real directory of a linked `deps` to its shadow worktree (`verification/FR-9172`): through the link a dependency with a path dependency was taken for two packages.
- A selection by function loads the test files whose compiler record expired, runs none of them, and selects again, when a record would leave out at least 50 of them (`testing/FR-12278`). `Gatehouse.CodeLinks.load/3` does the load. A gate no longer drops a pass because the test's run wrote its first record.
- The closures and the keys of all test files come from one walk of the graph (`testing/FR-12279`). No key changes.
- A configuration section may answer `lane_changes/2`, the changes the host's lane queue names for a lane (`coding-loop/FR-403`).
- A module marks a function that looks for modules by what they are as a finder: `Module.register_attribute(__MODULE__, :gatehouse_finder, persist: true)` and `@gatehouse_finder {:modules, 1}`. The dependency graph then links each caller with a literal `behaviour:` or `exports:` query to the modules it names (`testing/FR-12204`). A second pair `named:`, the end of the names, is left out of the link.
- A gate's verdict row holds `steal`, the percent of the host's CPU time its provider took over the last ten minutes (`testing/FR-12272`).
- `Gatehouse.Executable.as/3` gives the command that runs an argv as a host account through `lagrange-as`, and `Gatehouse.Clone.copy/3` takes `as:` to copy a tree as one (`testing/FR-12277`).
- `Gatehouse.CodeLinks.Bytecode` is the one reader of the definitions in a module's bytecode; `Gatehouse.PackageSurface.Callers` reads through it, and names on standard error each module whose bytecode holds no definitions (`testing/FR-12208`). `Gatehouse.UiReachability.Calls` takes its call graph from it. `Gatehouse.Doctests` reads through it too: a captured function such as `&File.read!/1` now counts as a call, and a doctest of a module with no definitions is reported (`verification/FR-1251`).
- `package_surface` keeps each call of a file once in its cache: this repository's fell from 201 MB to 7 MB, and `new_exports` no longer passes its heap cap when a change adds a public function (`verification/FR-904`).
- The coverage recorder credits what a test file runs while a reading is taken to that file (`testing/FR-1381`): a file that ended meanwhile lost it.
- `mix gatehouse.reach --against-runs` runs each test file whose coverage record holds a module its closure lacks once more alone, and prints each module that runs again. `--write` adds them to `tests: [recorded_links:]` (default `ops/baselines/recorded_links.tsv`), whose rows the node closure takes as links (`testing/FR-12206`). A row whose whole module another source gives is printed as one to delete.
- A source that creates a module with the last name of one it writes, as a listener of `Ash.Signals` does, gets a compiler record again (`testing/FR-12202`): it was taken for a source traced only in part.
- Tests are selected and keyed by the functions they reach: `GATEHOUSE_CLOSURE=node` is the default, and `GATEHOUSE_CLOSURE=module`, or `tests: [closure: :module]` in `.gatehouse.exs`, is the way back. A product whose resources all reach each other should set it: there the functions select no fewer tests. It takes the links between code from the compiler's records (`testing/FR-12202`) in place of the text, and a selection first compiles each recorded package with a changed source. A file with no record reaches at least what its module closure does (`testing/FR-12205`). Every test runs once after the upgrade. A pass that a test file got before it had a record counts after it has one (`testing/FR-1298`). A `# guards: PATH` line links the files under the path, as in the module mode.
- `mix gatehouse.reach.replay` takes at most 25 minutes (`--minutes`), runs at most 40 test files for a fault (`--tests`) and limits one `mix test` to 5 minutes (`--timeout`). A test file that fails without the fault runs under no later one (`testing/FR-1298`).
- `Gatehouse.Clone.with_checkout/2` gives the commands run on its clone the checkout's real `deps` as `MIX_DEPS_PATH`: through the clone's link a product with the platform as a git dependency saw every Hex package as not locked, so no rehearsal of a runbook with a `mix` step passed (`coding-loop/FR-2163`).
- `source_rules` asks for no compile while each rule module `.gatehouse.exs` names is built from its application's sources as they are (`deployment/FR-9364`).
- `mix gatehouse.reach --stats` prints, for each package, the mean and the median number of tests a changed library file selects, and `--stats --base REF` prints the same at `REF` and exits non-zero when the mean of a package rises by more than 5 % (`testing/FR-12207`).
- `Gatehouse.Executable.seat_built?/1` says whether a `mix` resolves to `lagrange-mix` (`coding-loop/FR-2128`).
- A runbook of `mix gatehouse.person` takes `approve ARG...` and `instruct ARG...`, a person's alone; `--dry-run` runs every step but `push` on a throwaway clone, and a step whose result the tree already holds is `skipped`, so a second run goes on where the first stopped (`coding-loop/FR-2163`). A `commit` with nothing to commit is so `skipped`, where it stopped the run before.
- `Gatehouse.Clone.with_checkout/2` runs a function on a throwaway clone of a checkout: the same refs, index, hooks and uncommitted files, a warm build and no remote that takes a push.
- `Gatehouse.Tests.SuiteChecks.tests/2` lists in `doubled` each tag key given twice at one level, and the tags above a `for` or `if` go to the first test inside it only.
- CPU pressure holds no loop turn any more, only a gate run and a heavy run (`testing/FR-9330`): a turn needs one idle core, and turns waited for hours on a host with 14 of 64 cores idle.
- `source_rules` refuses a recursive `cp` or `File.cp_r` of `deps` or `_build` in shell scripts and Elixir sources: use `Gatehouse.Tree.clone/2` or `priv/bin/gatehouse-clone-tree` (`testing/FR-2058`).
- `Gatehouse.Tree.clone/2` and `priv/bin/gatehouse-clone-tree [-H] FROM TO` copy a tree whole or not at all and keep mtimes; a copied `_build` gets `.gatehouse-clone`, naming its source and the hash of the source's `mix.lock` (`testing/FR-2057`).
- `Gatehouse.Landing.guards/4` first puts the `merge=regenerate` files a branch changed back as main has them (`Gatehouse.MergeDrivers.put_back/3`), and `mix gatehouse.hotfix.land` rewrites them after the guards for a single branch too: a branch that ran a generator no longer needs a person for a protected page, and what it wrote by hand there does not land (`landing/FR-017`).
- The `regenerate` merge driver is `priv/regenerate_merge.exs`: it merges the text outside a generated Ash region, which `cp %O %A` dropped from both sides. Run `mix gatehouse.merge_driver` in each clone; a landing registers it itself (`landing/FR-017`).
- `Gatehouse.MergeDrivers.regenerate/3` writes a file with a generated Ash region by `mix gatehouse.openspec.ash_sync`, so a product declares its `contract.md` files `merge=regenerate` and names no writer (`coding-loop/FR-2691`).
- A gate step that takes the gate's VM over its memory ceiling is killed and red, and the steps after it run; the VM halted with 137 before (`verification/FR-10635`).
- Credo runs in a child VM of at most 8 schedulers, over selected files too (`verification/FR-10636`): beside the tables a compile left in the gate's VM it passed the ceiling, and the gate ended with 137.
- `source_rules` needs the compile step only when the project names or ships rule modules of its own, or a dependency's rule modules are not built (`deployment/FR-9364`).
- `Gatehouse.MergeDrivers.config/1` lists the `bookkeeping` driver too: a loop's checkout did not register it, so ceilings, baselines and the archive index merged as text there and `check/2` did not say so.
- The `pre-commit` hook formats in a merge commit only what the merge itself wrote (`verification/FR-1290`): it formatted every file the other side brought, so a loop's merge of a moved base never ended its commit.
- A step that timed out on a call while the host stalls on CPU or memory runs once more, and a second such end is `environment: host` (exit 75), not a red.

- `mix gatehouse.hotfix.land BRANCH...` lands named branches as one batch (`landing/FR-009`): a conflicting one is skipped and named, generated files are rewritten, landed files formatted, and `land: [prove: COMMAND]` queued after the push. A `main` that moved is merged and proved again, three times in all, for a single fix too.
- A landing registers every merge driver after each fetch and merges nothing without one (`coding-loop/FR-1574`); `Gatehouse.MergeDrivers.check/2` names the missing ones.
- `Gatehouse.MergeDrivers.regenerate/2` also rewrites a generated file two branches changed, which landed stale: the driver keeps the base side, so the diff did not name it.
- `Gatehouse.TempPath` names every temporary path by OS pid and a random part, and `with_path/3` removes it after use, so two processes or accounts never meet at one name.
- `Gatehouse.MergeDrivers.ash_sections/2`, run by every landing (loop lander, `mix gatehouse.hotfix.land`, `mix lagrange.ship`), also runs `mix gatehouse.api --write` when the tree tracks a snapshot and commits what it rewrote as `api: regenerate package snapshots`, so a package's `api.snapshot` never lags the source a landing merged.

- `Gatehouse.SourceRules.DbInLoop` (`testing/FR-12194`, change `flag-database-calls-in-loops`): `db_in_loop` names a database call (an `Ash` read or write, a `Repo` call, a module of `source_rules: [db_in_loop: [modules:]]`, or a function of the same file that makes one) inside an `Enum` callback or a `for` body; `filter_after_read` names an `Enum` filter, count, sum or reduce over a variable bound from such a call in the same function. Seams rows permit a file with its reason; `db_in_loop: [baseline:]` counts existing hits per file, so only new ones fail.

- `Gatehouse.HeavyRun.Room`, one admission decision for every start on a host (`testing/FR-9330`, change `admit-every-start-through-one-measured-room`): CPU pressure, idle cores with steal and IO wait busy, IO pressure `full` and memory, less the swap in use while memory pressure `some` is at or over 5, against the cost of a `turn`, `lane`, `gate` or `heavy` start. `mix gatehouse.heavy room --kind KIND` and the heavy queue ask it; `mix gatehouse.lane.new` waits in a host-wide room ranked by the change's value (`testing/FR-9331`, `testing/FR-9332`). `GATEHOUSE_PROC` and `GATEHOUSE_ROOM` name the readings and the room in tests. A start is also held while the group its work runs in, `lagrange-runs.slice` for a turn and `heavy.slice` for a gate or heavy run, has no room for it under its own `memory.high` or `memory.max`, whichever group asks.
- `Gatehouse.Clone.copy/3` is the one tree copy (`coding-loop/FR-10237`): a clone first (`--reflink=auto` on Linux, `-c` on macOS), else a plain `cp -p -R` after removing a partial target. The lane.new, hand-back, commit-gate, repeat and task-gate copies use it; on Linux they no longer try GNU `cp -c` (a SELinux context, not a clone) first. `Gatehouse.Clone.full_copy/2` probes a root once per process; `mix lagrange.loop doctor` prints `copies: warning: copies are full copies on FSTYPE (ROOT)` from it (`coding-loop/FR-10238`).
- `mix gatehouse.hotfix.land` runs in the `test` environment unless `MIX_ENV` names another, runs no test unless `--run-tests` or `--tests` asks, and runs `mix gatehouse.openspec.tree_check HEAD` before its fast-forward push (exit 15; `landing/FR-008`, change `land-fixes-in-minutes`). A product whose gate code names a test-only module now lands from a shell with no `MIX_ENV`.
- `mix gatehouse.passed precommit` never asks for a whole precommit (`testing/FR-9182`): with no pass on the pushed tree, the pass of the newest passed ancestor (of the last 50) stands when only `openspec/`, `docs/` or `*.md` paths changed since it, else a checkout clean at the commit runs `mix gatehouse.run precommit --since ANCESTOR`, which now scopes `precommit` by the paths changed since the ref.
- Opt into `:credo` with `Gatehouse.Planner.Diff` to lint changed Elixir files with `--strict` after compile. Changes to .credo.exs, .credo-baseline or mix.lock trigger the full check. Both presets remain unchanged (testing/FR-1539).
- Package surface discovers consumer directories once per scan and reuses parsed facts for identical content across worktrees. Consumer membership is computed separately in each tree.

- `Gatehouse.SourceRules.UiReachability`, the UI reachability rule of an Ash and Phoenix product (change `check-ui-reachability-on-the-platform`, `verification/FR-9162` to `verification/FR-9165`): listed in `source_rules: [modules:]` with a `source_rules: [ui_reachability: [routers: [...]]]` section, it walks the app's bytecode from the screen entry points and names each action no screen calls, each LiveView route no navigation path or link reaches and each task, unless a row of `config/ui_reachability/*.txt` lists it with a proven kind. A screen derived from an `sdui` UI declaration reaches every action the declaration targets and its route, with no row.

- The trunk `pre-push` reads `mix gatehouse.passed precommit <sha>`, not the `prepush` pass (`testing/FR-1190`, change `land-on-precommit-and-prove-main-after`): a green `precommit` verdict on the pushed tree passes, and a recorded `prepush` pass still does (`testing/FR-9158`). `mix gatehouse.passed.record precommit` records a verdict on the working tree, dirty or not (`testing/FR-1191`), and `mix gatehouse.alias.check` reads `precommit` beside `prepush` (`testing/FR-1286`).

- Every tree copy keeps mtimes (`cp -p`): the commit gate's shadow tree, the hand-back, `Gatehouse.Tests.Repeat` and `mix gatehouse.worktree.add`. GNU `cp -c` copies a SELinux context, not timestamps, so on Linux each copy left every dependency's `mix.exs` newer than its build manifest and Mix recompiled the dependencies before any step ran (`coding-loop/FR-2026`).
- `deps_own`, `readonly`, `alias_check`, `shebang_mode` and `deps.unlock` declare `load: :steady` (`testing/FR-1378`): their result does not depend on the machine's load, so a red fails at once instead of waiting up to `GATEHOUSE_OVERLOAD_WAIT_MS` for a seat under its ceiling. On a host whose load stays over the ceiling that wait was ten minutes per red precommit and never ended in a rerun.
- `Gatehouse.ProjectKey` takes `dep_filter:`, a predicate keeping only the dependency files a step's key reads (`testing/FR-1125`). Lagrange's `gettext` step keys each package on its own files and on the files of its dependencies that name gettext, so a change elsewhere in the kernel no longer re-extracts every catalogue.
- A source scan reads files and checks that they exist around the node's file server (`:raw`), and `Gatehouse.SourceCache.fetch/5` finds a file's git object id by one table row instead of the root and a copy of the whole listing (`Gatehouse.SourceCache.objects/2`, `verification/FR-1308`). The rules no longer wait in one queue: `source_rules` on Lagrange's own tree drops from about 100 s to 10 s warm.
- An umbrella's `compile` step runs as a child process too, since Mix runs its `compile.all` once per child, and the gate's VM then loads the build's `ebin` paths (`testing/FR-1400`). A cold compile no longer loses its relative paths when a parallel step lands. The gate's VM then counts `compile` and `compile.all` as run, so a later in-VM step whose task runs `compile` (or a task Mix must compile to find) no longer compiles every child inside the VM, moving its working directory under the steps beside it. It loads only the project's apps and deps from the build, so an app the build still holds but the project dropped no longer shadows a module of the same name.
- `Gatehouse.Child` runs a gate's child commands (`testing/FR-1397`): under `priv/heavy_guard.pl`, which relays the child's output and ends its process group when it exits, so a process the child left running no longer holds the caller. A child that printed nothing and used no CPU for `heavy_run: [hang_minutes:]` ends with exit 124 and `hung: printed nothing and used no CPU for N minutes: COMMAND in DIR`. The queue runner, the mutation runner, the overload rerun's local seat and the remote seat streams run through it (`testing/FR-1398`); the precommit offload's stream ends after 30 quiet minutes.
- A gate that printed nothing for 60 s while it waits on steps, on a seat or on an overload rerun prints a heartbeat naming what it waits on (`testing/FR-1399`, `Gatehouse.Heartbeat`, `:heartbeat_ms`); the precommit offload's stream ends at `heavy_run: [hang_minutes:]`; a Mix task Mix runs per umbrella child runs as a child process, and a step that leaves the VM's working directory moved is failed, the directory put back (`testing/FR-1400`). The guard says nothing about a missing seccomp filter off Linux.
- A step blocked by a green overload rerun and by a step that stays red stays blocked by the red one only (`testing/FR-1401`).
- The commit gate judges the orchestrator's tree that changes only loop state by its metadata alone (`coding-loop/FR-791`, `Gatehouse.LoopState`): when `GATEHOUSE_ACTOR` is `orchestrator` and the staged tree differs from HEAD's only in `openspec/changes/<change>/.openspec.yaml` files of open changes, and in each only in `priority`, `hold` and `hold_by`, read through `Gatehouse.OpenSpec.Metadata`, no precommit step runs: it records a green verdict with the reason `loop state only: priority of CHANGE` and prints `precommit: loop state only (priority of CHANGE); no product step runs`. Such a file that does not parse refuses the commit naming it. `gates: [loop_state_commits: :full]` in `.gatehouse.exs` runs the whole gate again; a project without the dialect always does.
- A run's database connection allowance is the lane table's `db_connections/0`, else `GATEHOUSE_DB_CONNECTIONS` (a positive integer; anything else is none), at 2 connections a case. The lane pool, pinned by `GATEHOUSE_TEST_LANES` or not, admits a lane only while the held lanes' cases stay within it, counting a lane it does not size at the plan's cases, and a lane that waits prints `held there by DB connections`. With no allowance a run is as it was (`testing/FR-1525`).

- `mix gatehouse.hotfix.land [--remote REMOTE] [--tests FILE,...] [--skip-tests] [--dry-run]` lands the checked-out hotfix branch on REMOTE's `main` without the gates (`Gatehouse.HotfixLand`): it refuses a dirty tree or `main`, merges REMOTE's main (a conflict aborts the merge and names the files), compiles with warnings as errors, runs the test files the diff from the merge base reaches, rehearses the loop and commits the records when the `loop.rehearsal` step rejects the tree, then pushes `HEAD:main` with `--no-verify` only as a fast-forward, printing `NOT-FF` otherwise and `landed OLD..NEW` after the push. REMOTE defaults to `deploy_remote` in `ops/host.exs`, else the remote `main` tracks, else `origin`.
- A heavy-run queue records its seat count in `seats.json` beside its tickets: a runner whose environment names `GATEHOUSE_HEAVY_RUNS` writes it, one that names none admits on the recorded count (1 without a record), so a head started before a converge takes any free seat of the new count. A busy seat's `waiting` text ends `, N of M seats held` (`testing/FR-1526`).
- `mix gatehouse.heavy room [--running N] [--json]` says whether new work may start on this seat: it reads the five-minute load against the seat's ceiling as every gate does, prints `room: ...` and exits 0, or with N pieces of work running (1 by default) and the load at the ceiling prints `held: load L over ceiling C (one minute O)` and exits 75. It takes, joins and writes nothing (`testing/FR-1433`).
- The alone reruns of a run end by their own budget, `GATEHOUSE_ALONE_WALL_S` (900 s) from their start, or by `GATEHOUSE_RERUNS_UNTIL`, whichever comes first; while a lane's reruns are pending it names them in `GATEHOUSE_PROGRESS_DIR/alone-LANE`, so a lane gate at its wall can end as an overload rather than a red (`testing/FR-1572`).
- `mix gatehouse.deps_drift [--json]` names the bumps the locked dependencies need: each advisory or retired package `deps.accepted` does not name, with its lock, version, first patched version and writer, and each direct dependency whose latest release lies outside its requirement (`testing/FR-1385`, `Gatehouse.DepsDrift`). It exits 0 whatever it finds and non-zero only when an audit or `mix hex.outdated` cannot run. `Gatehouse.DepsAudit` exposes `audits/1`, `findings/1` and `render/1`.
- A lane's hand-back record holds a `landing` section: `mix gatehouse.lane.note` sets `status`, `accept`, `queue` and `supersedes`, and `Gatehouse.LaneReport.tip/4` records the pushed head and the remote's sha (`coding-loop/FR-955`).
- `Gatehouse.ExtensionPoints` checks the extension contract's lifecycle (`platform/FR-269`): a point added since the base needs a raised `@contract_version`, a removed one a raised major and a `Breaking` entry naming it with `Affects:`, and a deprecated point names `replacement`, a `removal` date and a `removal_task` an open change holds.
- `mix gatehouse.tier --ceiling` also reports a product module or file that copies the platform, and each `copies.exemptions` row that lacks a field, is past its date, is not on the base or has no copy left (`platform/FR-264`).
- A gate step over its memory bound runs once more alone after the gate's other steps, with the arguments it ran with, and fails only when that second peak is over too; the line names both peaks, the baseline and the load of each (`gates/FR-024`, `Gatehouse.Memory.confirm/3`). A step within its bound runs once.
- `mix gatehouse.measured HEADING DATE LINE` writes the record under HEADING of `docs/measurements/<year>.md` and replaces the heading's `MEASURED` line on `docs/agents/measurements.md`; `mix docs.rules` names it when that page is over its row (`gates/FR-023`, `Gatehouse.Measured`).
- `Gatehouse.StepAlias.aliases()` also aliases `lagrange.loop`: the dependency compile before the task runs with its output on stderr, so `mix lagrange.loop mcp` writes only protocol frames to stdout (`coding-loop/FR-513`).
- `Gatehouse.GitPins` checks that each git-pinned dependency's locked ref sits on a branch its pin row names; a branch other than the default branch is debt with an owner and an end date (`platform/FR-109`), and that the ref sits in a release tag by ancestry unless the row waives it with `tag: none` as debt (`platform/FR-129`).
- Below the Docker VM's free-disk floor a heavy run first runs `docker container prune -f`, `docker builder prune -f` and `docker image prune -f`, prints one `heavy run:` line with the space each freed, reads again, and refuses only when still below; the refusal names the reclaim, and `heavy_run: [docker_reclaim: false]` in `.gatehouse.exs` refuses without it. Volumes and tagged images stay (`testing/FR-1377`).
- A test lane runs its VM with `GATEHOUSE_LANE_RUN` set to a value of its run. Once the VM has exited, `Gatehouse.Tests.Watch.cmd/3` ends every process that carries the value or was seen in the lane's tree at a sample with the same start time, group first (TERM, KILL 2 s on), then by pid, and hands what it found to a `leftovers:` callback (`testing/FR-1522`). The step fails such a lane and names each process as `LANE: left pid P running: COMMAND (in CWD)` (`testing/FR-1523`).
- `Gatehouse.Lessons.note/5` takes `at:`, the row's date, and `scrub: false` for a signature that is a repository path (`verification/FR-1150`).
- `Gatehouse.Tests.Store.written/2` answers when each row of a tier last took a sample, from its file time (`verification/FR-1150`).
- `Gatehouse.BoundaryOptOuts` scans a package's `test_kit` beside `lib`, `dev` and `test/support`, counting its opt-outs under the package (`verification/FR-057`).
- Depends on `lagrange_boundary` at compile time: the package boundary is `use Lagrange.Boundary` with Boundary's checks on, no longer opted out, and exports the modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`).
- Depends on `lagrange_boundary` (compile time only): the package's boundary is `use Lagrange.Boundary`, whose exports are its modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`).
- A failed suite's summary names each failed lane's first error, its location and first message lines (`first error (lane): ...`), so a red run reads without its lane log.
- `mix gatehouse.durations` prints each file row with its typical time, the median of its raw times and the median load factor of its samples, and `--loaded` lists the rows whose every sample was taken above a factor of 2 (`testing/FR-1364`).
- A step's start line gives its predicted wall time scaled by the load factor at its start and names the factor when it is over 1, and the wall bound scales the same way; the cut and the queue order read typical times. A lane's prediction row is written with the lane's factor and its miss compares the actual time divided by it (`testing/FR-1362`, `Gatehouse.Tests.Lanes.prediction_lines/4`).
- Each recorded time of a test file, a test, a lane and a prediction row carries the load factor at its end, the one-minute load over the seat's CPUs and at least 1 (`Gatehouse.Tests.Store.load_factor/0`). `Store.durations/2` and `samples/2` read each time divided by its factor, `Store.raw/2` the times as recorded, and a row that holds a factored sample ignores its unfactored ones (`testing/FR-1361`).
- A test file whose modules ran and define no test is recorded as skipped, so the next selection with the same key leaves it out (`testing/FR-1510`). A file with no duration row is predicted from the sum of its recorded per-test times, ahead of the directory median and outside the bound of `testing/FR-1303`; an item reads its durations from the tier it runs in; a mixed file's duration is stored under the tier of the part that passed (`testing/FR-1511`).
- A step reruns the failed tests of a partition in one `mix test --repeat-until-failure` boot, then boots again for the tests a red round left unrun, at most `GATEHOUSE_ALONE_RERUNS` boots a partition; a setup_all failure and a boot that names no failed test rerun on their own. With `GATEHOUSE_KEEP_GOING=1` the partitions rerun side by side, within the lane budget (`testing/FR-1471`, `testing/FR-1472`, `testing/FR-1473`).
- A heavy run inside a lane run publishes its lane board beside its seat's record every 5 s (`Gatehouse.HeavyRun.Board`), and the heavy-run queue starts its next run beside a holder with no waiting lane, at most two running ones and at least half the seat's cores idle, under the load ceiling and one guest at a time (`testing/FR-1512`). `mix gatehouse.heavy status` ends the guest's line with `guest of LABEL, pid N`. Under `GATEHOUSE_HOST_HEAVY_RUNS` a guest needs a free host seat, and a guest whose holder ended counts as one of `GATEHOUSE_HEAVY_RUNS`.
- A step's queue starts its long poles, the items predicted at least `tests: [long_pole:]` (one half, 0 off) of the step's predicted wall time, before every item but those of rank 0, longest first, and its start line names each it moved ahead (`testing/FR-1360`). Steps that share one slot pool keep their own orders, and a free slot goes to the step whose next item comes first by the same rule.
- A lane table may export `machine_global_partitions/0`, the machine-global items a rank of the serial lane is cut into and the most that run at once, two without it (`testing/FR-1508`). The items start longest first, whatever their rank, one when another ends, under a `MIX_TEST_PARTITION` of that count handed out at the start. `Gatehouse.Tests.Risk.order/2` keeps the plain lanes in the queue's order.
- A lane table may export `known_failures/1`: given the project root it answers the failed tests its ledger knows, each `file: test name` as the lane log prints it. A step reports such a test as a known failure and does not rerun it alone, and it stays among the lane's failed tests (`testing/FR-1509`).
- A push gate's first failed lane is printed as `red: STEP: lane LANE failed, first in FILE:LINE` and appended as a `lane_red` event when the lane ends. From a blocking lane's or step's failure on, no heavy-tier lane starts in any step and `Gatehouse.HeavyRun.turn/2` answers `:cancelled` without running its function: a caller that ignored the answer must fail on `:cancelled`. `GATEHOUSE_KEEP_GOING=1` keeps every lane and turn, but not after a cheap red (`testing/FR-1123`, `Gatehouse.FailFast`).
- `mix gatehouse.remote GATE --detach` cancels, once its seat has started the new run, the earlier detached run this repository started there for the same gate and branch, and names it superseded (`testing/FR-1506`); runs are recorded in `<git-common-dir>/gatehouse/remote_detached.tsv`.
- `mix gatehouse.deps_audit` reports each retired package or advisory `deps.accepted` does not name, with the writer that clears it, and passes (`testing/FR-297`): a third-party update never blocks a release. `Gatehouse.DepsAudit.report/5` answers them under `advisories`; `failing` keeps only a `deps.accepted` row without a package and a reason.
- `mix gatehouse.ladder --check` reports each `Code.require_file` line of `mix.exs`, which loads gate code before the seat's door can admit the run, and exits 1 naming the `gatehouse.door` alias form (`gates/FR-058`).
- A heavy run's wait for its ports takes its place in the seat's one wait list (`gates/FR-057`, `Gatehouse.Seat.Records.join/3`), ordered among the waiters of its product's ports as before; `Gatehouse.HeavyRun.Arrival` and its `arrivals-PORT` directory are gone. `mix gatehouse.heavy status` ends with the seat's lines: its capacity and what is free, each holder, and each waiter with its place, share, the holders it waits on and what it is short of. `gatehouse` depends on `gatehouse_seat`.
- `mix gatehouse.remote cancel ID` stops a remote run with its heavy run, and the heavy guard passes a stop to every process under it, those in process groups of their own too (a BEAM's port programs), and KILLs what is left of them 10 s on (`testing/FR-1502`). `mix gatehouse.remote attach` reconnects after a dropped connection, with backoff from 1 s to 30 s for up to ten minutes, printing only the log it has not printed yet; it exits with the run's exit code, 69 when the seat names the run lost or holds none, and 255 only once ten minutes passed without a connection.
- The root `mix.lock` leaves every test key (`testing/FR-1501`, `Gatehouse.Tests.Locks.keys/2`): in its place a key holds the git blob, at the locked revision in `deps/NAME`, of each dependency `.ex` file defining a module its closure names, hashed over every dependency file it reaches through its own references (`use` and `quote` bodies included), the `.heex` and `.eex` templates beside or embedded in it and the files its strings name, such as an `@external_resource`; the `priv/repo/migrations/**` of each git dependency its app reaches; and the lock entry of each Hex dependency, or git one whose revision `deps/NAME` lacks, that its app reaches. A pin bump re-runs only the tests that load a changed file; the first unpassed run after the upgrade rebuilds every key once. `Gatehouse.Tests.Settings.keyed?/2` is gone.
- `mix.lock` is no longer a global of the affected run, whether `tests: [globals:]` lists it or not (`testing/FR-1494`, `Gatehouse.Tests.Locks`): `--since` compares the two locks, and a changed git entry whose two revisions `deps/NAME` holds selects the test files whose closure names a module defined in a `.ex` file the range changed (`--explain`: `mix.lock NAME: FILE`); a Hex entry, an added or removed one or a revision the checkout lacks selects every test of each app whose `mix.exs` reaches it. The root `mix.lock` stays in every key, so a recorded pass still ends with a pin bump. `Gatehouse.Tests.Settings.lock?/1` and `keyed?/2` are new; a lock change still runs every gate step whole.
- A heavy run's log, `wait`, a followed run, a settled run and a remote run's relayed lines carry the bytes the command printed: the runner no longer encodes UTF-8 output a second time, and a byte that is not whole UTF-8 neither stops a reader nor empties a settled log (`testing/FR-1239`, `testing/FR-1240`).
- The `record` merge driver (`Gatehouse.MergeDrivers.Record`, `priv/record_merge.exs`), registered with the others by `mix gatehouse.merge_driver`: of two rewritten generated records it keeps the side whose `tree:` line names the merged tree of the path the `record-tree` attribute gives, else ours, and never leaves a conflict (`coding-loop/FR-961`).
- The `pre-commit` hook passes an actor's commit only on a green `precommit` verdict recorded on the staged tree (`priv/githooks/verdict-green.exs`): a gate VM stopped by SIGTERM, which the BEAM ends with exit 0, a KILL or OOM kill, or a timeout refuses the commit with exit 75 and one line naming the end (`testing/FR-1344`, `testing/FR-1217`).
- `Gatehouse.SourceRules.TestIntegrity` reads `integrity: [kits: globs]`: an assertion line a test file loses and a test kit file adds counts as moved, and a kit file is never judged as a test (`verification/FR-1401`).
- An overload rerun of a precommit step on a remote seat asks `lagrange-lane-gate` for `precommit-step:NAME`, which runs as `mix gatehouse.step NAME --all` outside the heavy queue, with the precommit's idle-core floor and wall time; a heavy gate's step still reruns as `step:NAME`, and a seat that refuses the rerun leaves it to the local seat (`testing/FR-1476`, `Gatehouse.Gates.Overload.start/2` takes the gate). `Gatehouse.HeavyRun.wait_note/1` prints the heavy run's wait notes on stderr; inside a holder they pass through `Gatehouse.HeavyRun.Bound` as notes, not output, so a holder that only waits ends at `hang_minutes`, its hung line naming the last note (`testing/FR-1477`).

- Without `GATEHOUSE_HEAVY_SEATS` and with no `/etc/lagrange/heavy-seats.exs`, the heavy-run seats come from the user's `$XDG_CONFIG_HOME/lagrange/heavy-seats.exs` (else `~/.config/...`), which `mix host.fleet seats` writes (`testing/FR-1444`). The test helper sets `GATEHOUSE_HEAVY_SEATS=/dev/null`, so no suite run takes a real seats file.
- A heavy run whose remote seats tie on the expected finish goes to the one with the most free cores (`cpus` less `load` in its report); the local seat still wins a tie (`testing/FR-1445`).
- A full run (mix gatehouse.lanes with no arguments) splits each `:partitioned` lane into `tests: [partitions:]` partitions (`:auto` by default: the seat's CPUs over the host's heavy seats, held between 2 and 8; the lane table's `partitions/0` and `GATEHOUSE_TEST_PARTITIONS` come first), not into the lanes the start reading admits at once; the affected queue keeps its own count, and the key changes no pass digest (`testing/FR-1418`). Every lane starts with `GATEHOUSE_LANE_CASES`, the `--max-cases` it runs after its admission, so a product sizes its database pool from it, and a pinned `cases/0` total is spread over the partitions (`testing/FR-1419`). The lane pool, pinned or live, holds a further lane while the seat's five-minute load is at or over its ceiling, naming it in the progress line (`held by load 25 over ceiling 24`), and always starts the first lane (`testing/FR-1420`). A full run prints each lane's totals line whatever the gate, a partition counting only its own files with `(async A s, sync S s)`, one line per partitioned lane once its last partition ends or is stopped (`lane test: 8 partitions, T tests, F failures, K stopped, sum W s, slowest ..., fastest ...`), and a red partition's `rerun: MIX_TEST_PARTITION=I mix test --partitions N` (`testing/FR-1421`). The product steps are in the moduledoc of the `tests:` settings.
- The heavy-run seat and the gate-slot pool compare the five-minute load average with the ceiling, the second figure of `/proc/loadavg` or `vm.loadavg`, so a one-minute dip no longer admits a run and a short spike no longer holds one; the overload sampler keeps the one-minute figure, and the waiting line and `seat --json` show both (`testing/FR-1409`). A queued run at the head with a seat free that the load keeps back is aged after `heavy: [starve_after_s:]` (900 s by default, `nil` turns it off) and admitted over the ceiling at twice that, logging `admitted over the ceiling after N s`; while it is aged the queue publishes `queue-PORT/aged.json`, `Gatehouse.HeavyRun.Queue.aged/1` reads it, a new gate slot waits while another is held, and status shows the aging (`testing/FR-1408`). A queued ticket whose waiters all ended is cancelled after `heavy: [abandon_after_s:]` (300 s, `nil` turns it off) with `abandoned: no live waiter within N s`; a ticket nobody ever waited on stays, and status names each queued ticket's waiters (`testing/FR-1410`). Both settings are read when the run is enqueued.
- Every `ssh` to `lagrange-lane-gate`, the precommit offload's and the remote seat's (report, heavy verbs and runs), passes `-o ServerAliveInterval=15 -o ServerAliveCountMax=4`, so a host that stops answering ends the call within about a minute and the host sees the session close. A run the host started whose `ssh` then exits 255 ends non-zero with a line naming the host and the lost connection, and records no pass (`testing/FR-1405`).
- A run that holds a heavy seat through `Gatehouse.HeavyRun.hold/3` ends itself past `heavy_run: [hold_max_minutes:]` (180 by default, `0` turns it off) or after `hang_minutes` in which it and its processes printed nothing and used no CPU: it stops its OS processes with TERM then KILL, removes its seat records, exits 124 and appends `heavy_end` with `end: wall_time` or `hung` (`testing/FR-1416`, `Gatehouse.HeavyRun.Bound`). A seat record names its `account` and `repo` (`testing/FR-1417`); a queued run's `waiting` names the seat's holder in place of a stale load text (`testing/FR-1414`), and `mix gatehouse.heavy status` lists every held seat, a holder outside the queue and a seat with no record included (`testing/FR-1415`, `Gatehouse.HeavyRun.Records.held/0`). `Gatehouse.HeavyRun.admit/1` answers `{:busy, port}`.

- `Gatehouse.SourceRules.BespokeDate` names each `Calendar.strftime(` in a product's web `lib/` and points at `LagrangeWeb.Format` (`verification/FR-1339`). `mix gatehouse.kit` prints the UI kit `kit: [paths:]` names, read from source, and `Gatehouse.Kit` as a check fails a kit module that states no purpose (`verification/FR-1340`, `FR-1341`).
- A base lane filtered by `--only TAG` takes into a step's items only the selected files that can hold a TAG test, read from the source and its closure (`Gatehouse.Tests.OnlyTags`), and an item whose filter selected no test passes with zero tests instead of failing on ExUnit's "no test was executed" (`testing/FR-1380`).
- A suite's `time.ceiling`, a keyed ceiling beside `test.ceiling`, holds `wall:<tier>` and `median:<path>` rows; `Gatehouse.Tests.Speed.budget/2` reads a tier's row, `file_budget/2` a file's (two seconds with none), and `speed/2` takes `medians:`. `mix gatehouse.time --seed` adds a row per file over two seconds and `--write` lowers rows, never raising one. A time row merges as a ceiling, not as a count (`testing/FR-1102`).
- The gate step `time_budget` (`Gatehouse.Steps.step(:time_budget)`) compares each test file's recorded median with its budget times 1.2. A file the diff selects that is over it at hand-back is rerun alone once; over again, it refuses with the `fix:` line of `time_budget.slower` and counts the refusal in the friction ledger when `GATEHOUSE_TIME_BUDGET=enforce`, and only reports in the default report mode. `Gatehouse.Handback` runs its gate with `GATEHOUSE_HANDBACK=1` (`testing/FR-1103`).
- The built-in steps `compile`, `deps.unlock`, `format`, `readonly`, `shebang_mode`, `complexity`, `doc_links` and `alias_check` are in the cheap tier (`tier: :cheap`, `testing/FR-1292`): each had a median of at most 15 s over three idle `--all` runs, so a product preset that names them runs them before its other steps; `GATEHOUSE_TIERS=off` runs every step as before.

- One gate run's steps share one `Gatehouse.SourceCache` memo, joined in each step's process, so a file the steps read is read once per run; `Gatehouse.SourceCache.read/1` reads through it, and `Gatehouse.Text` and `Gatehouse.PromptNames` read with it (`testing/FR-1293`).

- `Gatehouse.Step` takes `tier: :cheap`: within one gate run every other step needs every cheap step, so a cheap red skips the rest, naming the cheap steps that failed, while each cheap step still reports. `GATEHOUSE_TIERS=off` adds no `needs` (`testing/FR-1292`).

- `mix gatehouse.table` prints the cheap tier, each cheap step with its median over its last 20 ledger rows (`Gatehouse.Catches.medians/2`), and warns naming a cheap step whose median exceeds 45 s (`testing/FR-1292`).

- `Gatehouse.Environment.fingerprint/1` hashes what a gate run depends on besides the tree: the OTP release, the Elixir version, the architecture, the PATH, each PATH directory's time and entry count, and the gate environment less its per-run names (`coding-loop/FR-526`).

- A step result carries `owner`, `agent` or `person`, and each `mix gatehouse.run --json` line prints it; a step fix `{:person, command}` makes its red a person's, printed as "a person runs `command`". A step the memory hold turns red is owned by a person with the fix `mix gatehouse.memory --write`, and `--json` prints its line again after the hold (`gates/FR-035`).

- `account_name_literal` reads the account names it refuses from `shell: [account_names: [...]]` in `.gatehouse.exs`; with none set it refuses nothing.

- `source_rules: [integrity: [code: globs]]` names the implementation files
  of the rewrite check (`verification/FR-1303`); the finding names the globs it
  read. Without the key the rule is unchanged.
- `mix gatehouse.reach.replay` refuses a tree with a changed or untracked
  file and names each path, and each fault it writes has a `/bin/sh` guard
  that writes the original back when the replay's process ends in any way,
  `SIGKILL` included, if the file still holds the fault (`testing/FR-1357`,
  `Gatehouse.Tests.ReachReplay.run/4`).
- The heavy-run queue stops a running run that printed nothing and used no
  CPU, with every process it started, for `heavy_run: [hang_minutes:]`
  minutes, 30 by default and read at enqueue; it ends 124 as `hung` and
  appends a `heavy_end` event, as each stop and signal does (`testing/FR-1356`,
  `Gatehouse.HeavyRun.Queue.Watch`). `0` turns the check off.
- `mix gatehouse.heavy cancel ID` stops a running queue run too: the run's
  runner reads the request in its ticket within a second and stops the run
  as a timeout does, TERM to its command and every process it started and
  KILL 10 seconds on; the run ends 130, and its log and `wait` name the
  cancelling process's pid, command line and directory, and the note. The
  cancel returns once the run ended (`testing/FR-1354`,
  `Gatehouse.HeavyRun.Queue.cancel/2`).
- A queued heavy run's command runs under a guard, `priv/heavy_guard.pl`, whose
  command line holds the command's words. A run that gets TERM, INT, HUP or
  QUIT ends with 128 plus the signal even when its command exits 0, and its
  log and `wait` name the sender's pid, command line and directory; a command
  that printed the BEAM's `SIGTERM received` notice and exited 0 ends 143
  (`testing/FR-1355`, `Gatehouse.HeavyRun.Queue.Runner.execute/3`). Without
  `perl` the command runs as before.
- A gate run that held a gate slot and ends with exit 0 or 1 appends its
  gate, wall seconds and the peak resident memory of its process tree to
  `gate-peaks` beside the slot records (`testing/FR-1310`,
  `Gatehouse.GateSlot.Peak`).
- A gate slot reserves 1.5 times the median peak of its gate's last 5 rows,
  rounded up to 0.5 GiB, and 6 GiB until 3 rows exist;
  `GATEHOUSE_GATE_SLOT_GIB` sets it, and a waiting run prints it with its
  source (`testing/FR-1311`, `Gatehouse.GateSlot.reservation/3`, `count/4`).
- Gate runs waiting for a gate slot take a freed slot in the order they began
  to wait, among the waiters whose kind can use that port; a dead waiter's
  ticket is dropped, a waiter that moves to the loop host leaves the line,
  and where tickets cannot be written a waiter says so once and waits
  unordered (`testing/FR-1317`, `Gatehouse.GateSlot.Arrival`).

- `mix gatehouse.passed GATE COMMIT` with no recorded pass names a `mix.exs`
  alias of `GATE` that records no pass, by its line, and the step to append
  (`testing/FR-1226`, `Gatehouse.AliasFinding`).
- `priv/mix/gate_alias.exs` defines `Gatehouse.GateAlias.wrap/2`, which a
  product's `mix.exs` uses to end its own gate alias with
  `gatehouse.passed.record GATE`, so a green run records its pass
  (`testing/FR-1227`). On a dirty tree that step says the steps passed and
  nothing was recorded.
- `mix gatehouse.githooks`, and so `mix gatehouse.install`, warns about a
  `precommit` or `prepush` alias in `mix.exs` that records no pass and still
  exits 0 (`testing/FR-1228`).
- `mix gatehouse.ceiling.raise NAME VALUE --reason TEXT` raises a ceiling
  by a person's commit (`Gatehouse.Ceilings`, `verification/FR-1277`);
  `.gatehouse.exs` accepts `persons:` and `ceilings:`, the product preset's
  `ceilings` `precommit` step reports any other raise in the base..HEAD
  range, and `readonly` lets a person's raise through. `Gatehouse.Person`
  names the git user a raise and an approval record.
- `mix gatehouse.alias.check` and the product preset's `alias_check`
  `precommit` step fail when a gate the pre-push hook reads is a mix alias
  that does not end with `gatehouse.passed.record GATE`; the hook's refusal
  names that step (`testing/FR-1286`).
- `Gatehouse.SourceRules.listed/3` and `files/2` in a checkout no longer
  `stat` every listed path through the VM's one file server: a tracked entry
  git does not report as modified is a regular file by its index mode, and
  only links, modified and untracked paths are checked on disk. The listing
  is the same, now sorted; one listing of a 9,607-file checkout went from
  507 ms to 171 ms (MEASURED 2026-11-15, `docs/measurements/2026.md`).
- The shipped `pre-commit` hook formats, checks and stages only the staged
  files the project's formatter inputs match (`verification/FR-1290`): the
  files `mix format` with no argument would format, by the root
  `.formatter.exs` and its `subdirectories`. Every other staged file, in a
  merge commit too, is committed as staged, without a refusal or a line of
  output. `priv/githooks/format-inputs.exs` decides membership with
  `elixir` alone, loading no Mix project, and a `.formatter.exs` it cannot
  evaluate refuses the commit with `pre_commit.format_failed`. A tree with
  no `.formatter.exs` has no inputs, so nothing is formatted there.
- The shipped `pre-commit` hook (`verification/FR-1101`) runs `mix format
  --no-compile`, so a commit never compiles the project or its path
  dependencies. A file it cannot format because a formatter plugin is not
  compiled is committed as it is and named.
- `Gatehouse.Step` gains `npm`, the package directories whose
  `node_modules` the step runs; a prepush preflight requires an unlocked
  Playwright `package.json` only when a step of the run lists its directory
  (`testing/FR-1236`).
- `.gatehouse.exs` accepts `skills:`, read by `mix
  gatehouse.openspec.skills` (`coding-loop/FR-380`).
- `priv/mix/gate_slot.exs` moves a plain `mix precommit` to the loop host
  (`testing/FR-1247`, `Gatehouse.GateSlot.Offload`). With `handback:
  [host:, path:, remote:]` in `.gatehouse.exs`, a run that waited `tests:
  [offload_wait:]` seconds (60) for a local slot, or that finds the
  one-minute load above the cores, commits its working tree through a copy
  of the index (no branch, index or stash entry changes), bundles it over
  the newest commit the `remote:` mirror holds and pipes it to `ssh HOST
  lagrange-lane-gate REPO` (`REPO` is `handback: [repo:]` or the last
  segment of `path:`). The host's output streams and its status is the
  command's; a pass is recorded as the tree's `precommit` verdict, so the
  next local run reports it passed. A busy host (exit 75), one that does not
  answer (255) or one that refuses prints one line and the run waits for
  its local slot; each run asks once. `GATEHOUSE_LOCAL_ONLY=1` keeps every
  run local.

- `mix gatehouse.handback` hands the heavy tiers to a loop host
  (`testing/FR-1210`, `testing/FR-1211`). With `handback: [host:, path:,
  remote:, fast:]` in `.gatehouse.exs` the trial-merge worktree runs only
  `fast:` (by default `mix gatehouse.run precommit --all --json`, which
  takes no heavy-run slot) and prints the prepush steps left to the host;
  `Gatehouse.Handback.Host` then checks the `remote:` mirror holds the
  lane's head, runs `lagrange-prepush BRANCH SHA` and `lagrange-prepush
  --wait SHORTSHA` over ssh and imports the pass through
  `Gatehouse.PassImport`. The verdict is `ok` only when both halves
  passed; an unreachable host, a refused start or a missing commit records
  `pending-heavy` with the commands that finish the run. With no host the
  hand-back runs the whole prepush gate locally, as before, and says so.

- `mix gatehouse.review` (`verification/FR-906`) prints one report per
  diff: each source of `review: [sources:]` in `.gatehouse.exs` runs on the
  working tree against `--base`, and the report, Markdown or `--format
  json`, holds its findings (`Gatehouse.Review.Finding`) and names each
  source that did not run with its reason. A source implements
  `Gatehouse.Review.Source`. The command exits 0 whatever it finds.
  `Gatehouse.Review.Blast` names each file still calling a published
  function the diff removes or changes the arity of.
  `Gatehouse.Review.Affected` names each test `mix gatehouse.affected
  --since BASE` selects, through `Gatehouse.Tests.Affected.since/2`, now
  public. `Gatehouse.Review.Mutants` (`verification/FR-907`) names each
  mutant of a changed clause no test killed, file by file within
  `review: [mutant_budget:]` milliseconds (default 600000), and lists the
  functions past the budget as unchecked. Each run appends yield rows to
  `.git/gatehouse/review.tsv` (or `review: [yield:]`), a finding keyed by
  rule, file and normalized line text (`verification/FR-908`), and
  `mix gatehouse.review --yield` lists each rule's firings and acted-on
  count, naming for removal a rule with 20 or more firings of which fewer
  than half were acted on. `mix gatehouse.review.benchmark`
  (`verification/FR-909`) replays each defect of a corpus TSV in a scratch
  clone, prints per source the defects caught and the false alarms on clean
  commits, and prints `warned` naming each defect the baseline caught that a
  source now misses; `--write-baseline` records the catches.
  `review: [judge: {cmd, env: [name]}]` (`verification/FR-910`) runs an
  outside judge with only `PATH` and the named variables, the report and
  diff as JSON on stdin; its findings join the report as comments, those
  citing lines outside the diff and the blast callers are dropped and
  counted, and a failing judge is listed as not run. Markdown shows 20 findings per
  source and counts the rest. `Gatehouse.Mutation.Scope.changed/2` and
  `clauses_in/2` are public.

- `Gatehouse.Lessons` (`verification/FR-1013`): with `openspec/lessons.tsv`
  committed, each failed gate step appends a scrubbed row to a journal in the
  user cache directory that a checkout's worktrees share.
- `priv/mix/gate_slot.exs` defines `Gatehouse.GateSlot` (`testing/FR-1181`):
  a project's `mix.exs` loads it before its dependencies compile and wraps
  a gate alias with `Gatehouse.GateSlot.alias(command, heavy: boolean)`, so
  the command holds one slot of a machine-wide pool of loopback ports
  before Mix compiles. `GATEHOUSE_GATE_SLOTS` sets the pool, else the
  larger of 1 and the smaller of the schedulers over 4 and the free GiB
  over 6. A heavy command leaves the last slot to light ones.

- `Gatehouse.Tests.SuiteChecks.failures/1` reads a failed property and a
  failed doctest as it reads a failed test, so a seed whose only failure is
  a property fails `package_repeat`, and `mix gatehouse.flake` names it.
- `Gatehouse.Tests.Repeat.packages/4` and `product/3` diff against the
  gate's base (`:base`, else `Gatehouse.Base.ref/1`) from where HEAD left
  it, not against `origin/main`. `:deadline` (30 minutes by default)
  bounds each wait for a lane slot (`Lanes.with_slot/4`) and each seed's
  run (`SuiteChecks.seeded_runs/3`); past it the seed's process tree is
  killed and the step fails, naming the package. The step's failure
  heading is now `package_repeat failed:`.
- A `failed` row of the catch ledger ends with the first 500 characters
  of the step's message, as `warned` and `skipped` rows end with theirs.
- `Gatehouse.Tests.TmpDir.run/0` is a `:tmp_dir` tag value of one suite
  run's own, so two runs of a suite in one checkout keep apart; seeded
  repeats run `:tmp_dir` tests again, and `shared_tags` no longer holds
  `:tmp_dir` by default.
- `mix gatehouse.flake --load` takes a fraction of the schedulers, such as
  `0.5`.

- `Gatehouse.Base.fork/2` (`verification/FR-1003`): during a merge it
  counts `MERGE_HEAD` as HEAD's parent, so a merged base's commits are not
  the work's before the merge commit; and with an upstream it takes the
  nearer of the ref's and the upstream's fork, also when the local ref
  diverged from its upstream.
- `Gatehouse.HeavyRun.turn/2` inside a run takes one of the run's turn
  slots (`testing/FR-1094`): the port after its seat, then ports above the
  lane slots. The count is `GATEHOUSE_DOCKER_TURNS`, else the smaller of the
  Docker VM's memory over `GATEHOUSE_DOCKER_SCENARIO_GIB` and half its CPUs
  (`docker info`), at least one; with neither set it stays one. Every turn
  now checks the Docker VM's free-disk floor, inside a run too.
- `Gatehouse.Signal.group/2` signals a process group through the shell's
  builtin `kill`, and refuses a group below 2 and the caller's own group.
  The mutation runner ends a mutant's suite with it: procps-ng 4.0.4
  `/usr/bin/kill -TERM -<pgid>` sent `kill(-1, SIGTERM)` and ended every
  process of the user. `Gatehouse.Mutation.Runner.group_target/1`
  (`@doc false`) is gone.
- The four test seams read from the `:gatehouse` application env, `:root`,
  `:base`, `:cache_dir` and `:docker_free_bytes`, are now keys of the one
  `:gatehouse, :overrides` keyword. A test sets one with
  `Gatehouse.Config.put_override/2` (`@doc false`); a project that set
  `config :gatehouse, root: ...` sets `overrides: [root: ...]` instead.
- `Gatehouse.DocRules` ignores a rule word inside a code span, so a
  paragraph that only names `never-block` or `SHALL` in backticks is not
  a rule paragraph (`verification/FR-048`).
- `Gatehouse.Refusal` reads `priv/refusal_fixes.tsv`, compiled in:
  `fix/1` gives a key's `fix:` line, or one naming the missing row,
  `lines/1` the lines of several keys once each, `keys/0` every key,
  `friction/1` a key's friction ledger row (`verification/FR-1102`,
  `verification/FR-1106`). The table gains the rows of `mix
  gatehouse.openspec.approve`, `status` and `ids`.
- The shipped hooks gain `pre-commit` (`verification/FR-1101`): it runs
  `mix format` once over the staged Elixir source files whose working
  copy equals their staged copy and stages the result. A file with
  unstaged edits is never formatted or staged; if its staged copy is not
  formatted, the commit is refused with the commands that format and
  stage it. With no Elixir file staged it starts no `mix`.
- `priv/githooks/commit-msg-repair` repairs a commit message's layout in
  place before a `commit-msg` hook judges it (`verification/FR-1100`):
  it capitalises the subject, drops one final period from it and
  rewraps at 72 columns each body paragraph with a longer line, keeping
  trailers, indented lines, one-token overflows, comments and the
  `commit --verbose` diff as typed, and names each repair.
  `priv/githooks/fix-line KEY...` prints the `fix:` line of each refusal
  key from the new `priv/refusal_fixes.tsv` (`verification/FR-1102`).
- `Gatehouse.Tests.Repeat.packages/4` reports each seed that ran no tests
  with its seed and the tail of its output, where it said only "a seed
  ran no tests"; `package_reports/4` takes those lines.
- `package_surface` parses and walks each file once, keeps the facts in
  the content-keyed source cache and reads them back while the file is
  unchanged; its findings are as before (`testing/FR-1052`).

- `mix gatehouse.brief --change <id>` prints a lane's brief
  (`testing/FR-1036`): the brief of each context whose files the change's
  `tasks.md` and the Impact section of its proposal name, the rule
  paragraphs of the docs whose front matter `paths:` globs hold those
  files, and the gate verdict format, and nothing about other contexts.
  `Gatehouse.Brief.main/3` takes setting overrides.
- `mix gatehouse.step readonly` and `mix gatehouse.step test_integrity`
  run the shipped guard steps when no gate lists them, so the plugin's
  commit hook can run them in front of every agent commit
  (`testing/FR-1033`).
- `mix gatehouse.handback` ends a lane (`testing/FR-1034`): it refuses
  uncommitted or untracked work naming the paths, merges the base into a
  throwaway worktree of the lane's head, runs the prepush gate there with
  the lane's `deps/` and a clone of its `_build/`, and records the verdict
  under the merged tree's hash in `Gatehouse.Verdicts`. The lane's
  worktree is left as it was.
- `mix gatehouse.api` lets a deprecated row go only once it has been
  deprecated for 30 days and the latest `Removed after` date its
  deprecation names has passed, whichever is later (`platform/FR-101`).
- `Gatehouse.Friction` keeps a friction ledger, `gatehouse/friction.tsv`
  beside the catch ledger: one row per refusal outside a gate run, with
  time, source, key, branch, head and fix line, never the refused text
  (`verification/FR-1106`). Shell hooks append through
  `priv/githooks/friction-record`, which never fails the hook.
- `mix gatehouse.report --friction [--since 7] [--transcripts DIR]` ranks
  the friction ledger's keys and the catch ledger's failed steps by count,
  with branches, repeats on one head and fix lines, and counts the
  harness's own refusals in session files by `priv/harness_refusals.tsv`
  (`verification/FR-1107`).
- A ratchets entry may carry `band: {pct, floor}` (`headroom: n` reads as
  `{0, n}`): a row lowers only when the measure falls more than two bands
  below it, and then to measure plus one band (`verification/FR-1090`).
- Doc rows may be globs, read as one pooled limit; a file two rows match
  fails (`verification/FR-1091`). Docs matched by `cold:` are not
  measured, and the rule count and `rules.count` are gone
  (`verification/FR-056`). A doc matched by `hot:` over its row fails the
  diff that touches it (`verification/FR-1094`).
- A limit finding counts only when the diff touched a file its row
  measures; a run with no base counts all (`verification/FR-1092`).
  `mix gatehouse.limits` lists each ratchets entry with its band, and
  every row over its limit with its size and owner.
- The `bookkeeping.raises` step fails a limit row raised above its base
  value without a `# change: <id>` tail (`verification/FR-1093`).
- A hygiene count over its row is reported, not failed
  (`testing/FR-053`).
- The gate and codemap tables leave git: `mix gatehouse.brief --gates`
  and `--codemap` print them and write `_build/docs/`, and a doc holding
  a table marker fails `docs.rules` (`testing/FR-1039`,
  `verification/FR-046`). `mix gatehouse.lower --commit` lowers every
  row after a green run in a commit holding only ratchet files
  (`testing/FR-1038`).

- The recorder counts each test's runs per week beside the pass store,
  and `mix gatehouse.flake.rate [--days N]` prints each flaky test: 2
  flake events in 28 days, or 1% over at least 20 runs, set by
  `tests: [flake:]` (`testing/FR-1085`).
- `mix gatehouse.quarantine` appends a `quarantine_run` event per
  quarantined test it runs, a `quarantine_lane` `flake` event per
  failure, and prints each test's owner, expiry, days left, flakes and
  passes in a row, naming it `releasable` after 10 (`testing/FR-1084`).
- The quarantine check refuses a tag whose owner names an archived
  change, appends one `quarantined` event per new tag with its test key,
  owner and expiry, and warns on a tag whose test has no `flake` event
  (`testing/FR-1084`).
- Each `gate_step` event carries `tree`, the hash of the tracked content
  it ran on, and a step that failed and then passes in the next run of
  its gate on the same tree is a `step_flake` event
  (`testing/FR-1083`).
- The seed-repeat appends a `seed_repeat` `flake` event for each test
  whose outcome follows the seed, with the seeds it failed under and the
  seeds run, before the step fails (`testing/FR-1083`).
- `Gatehouse.Tests.Recorder` appends a `recorder` `flake` event for each
  test that fails in a file whose closure key has a recorded pass, keyed
  by the test key of `Gatehouse.Tests.Flake.key/3`, without changing the
  run's outcome (`testing/FR-1083`).
- A test key that does not fit 80 bytes with no whitespace hashes its
  path, then its app name (`~<hash>/~<hash>:<hash>`), so a test in an app
  directory whose name holds a space keeps its `flake` event;
  `mix gatehouse.flake.rate` names it through `Gatehouse.Tests.Flake.app?/2`
  (`testing/FR-1083`, SCR-001).
- `Gatehouse.HeavyRun.hold/3` takes `root:`, `clock:` and `sleep:` and,
  given a root, appends a `wait` event on `heavy_run` with the time from
  the first attempt to the lock taken and the holder's label
  (`coding-loop/FR-169`). The gate, the test lanes and
  `mix gatehouse.heavy` pass the root.
- `Gatehouse.Events.context/2` maps the diff checks' actors into the
  envelope's: `GATEHOUSE_ACTOR=agent` is `loop` under `GATEHOUSE_LOOP=1`
  and `subagent` otherwise, and `runner` is `loop` (`verification/FR-1127`).

- Every gate run appends `gate_step` and `gate_run` events to
  `gatehouse/events.jsonl` beside the catch ledger, each carrying the
  lane, change, task, actor, model and effort from `GATEHOUSE_*`, the
  lane context file or git (`verification/FR-1127`). `Gatehouse.Events`
  is the writer; `mix gatehouse.events context` writes the lane file.
  `Gatehouse.Catches.record/4` takes `env:` and `seconds:`. `.gatehouse.exs`
  accepts `repo:`, `events:`, `sessions:`, `prices:` and `prices_as_of:`.
- An event holds no text: a finding is its signature, test events are
  marked, `mix gatehouse.events exclude` appends an exclusion, `compact`
  folds rows past the retention into weekly aggregates and `import` brings
  in the catch ledger, friction ledger and verdict record once
  (`verification/FR-1128`, `FR-1129`).
- `mix gatehouse.prompt_names` and the `:prompt_names` step fail when a
  shipped prompt, usage rule or installer text names a mix task the
  workspace does not define, alias or conventionally have, or a backticked
  repository path that does not exist (`platform/FR-213`). An `allow:`
  entry needs a reason.
- A lane whose table's `compiled/1` passes `--warnings-as-errors` retries
  its failed tests with the same flag, and does not retry at all once its
  log holds a compiler warning, so a flaky test passing alone no longer
  turns a warning into a green lane (`testing/FR-1025`).
- `Gatehouse.Graph.References.walk/2` over a list of namespaces reads and
  parses the file once and walks it per namespace, where it parsed once
  per namespace; its result is the same list.
- `priv/mix/step_alias.exs` defines `Gatehouse.StepAlias`: a host
  project that requires it and adds `Gatehouse.StepAlias.aliases()` to its
  aliases gets `mix gatehouse.step NAME --format json` with only the JSON
  on stdout on a cold build, the dependency compile on stderr.

- `mix gatehouse.step` run by name reruns in the environment the project's
  `cli/0` prefers for `precommit`, as `mix gatehouse.fix` does, so a step
  run alone reads the same config as inside the gate. With `--format json`
  the rerun's own output, its compile included, goes to stderr, and the
  JSON line is written to stdout directly, without Mix's app header.
- `Gatehouse.Graph.References.tiers/1` gives a text moduledoc with no
  `tier:` tag the tier `:untagged`, which `mix gatehouse.tier` counts as an
  internal reference; `mix gatehouse.tier --surface` prints each package's
  public and extension modules (`platform/FR-088`).
- `mix gatehouse.api` takes one `<package>/*` entry naming
  `state-the-public-surface` under `### Breaking` for every dropped row,
  until 2026-12-05 (`platform/FR-088`).
- `Gatehouse.Finding` has `advisory:`: such a finding never fails its step,
  so a blocking check that read no input reports `warned`
  (`Gatehouse.Finding.blocks?/2`). `SuiteChecks` reports a test tree with
  no test, and `DocRules` docs with no rule paragraph, as read 0
  (`verification/FR-1001`).
- `docs: [rule_words:]` names the words that make a paragraph a rule, as
  a regex alternation matched as whole Unicode words, or a `Regex`; unset,
  the English words (`verification/FR-1001`).
- `tests: [key_tags:]` names the tags that key a test, the first present
  winning; unset, `[:subject, :scenario]` (`verification/FR-999`).
- The `sobelow` step skips a finding only when a row of the project's `.sobelow-skips.tsv` names its check, its file and its flagged line's trimmed text, with a reason, so moving code keeps a skip and editing the line ends it. A non-empty `.sobelow-skips` fails the step; `mix gatehouse.sobelow.migrate` moves its rows, taking reasons from `SOBELOW-SKIPS.md` (`testing/FR-946`).
- A heavy run holding the machine's turn reads the Docker VM's free disk first and refuses below `heavy_run: [docker_free_floor:]` in `.gatehouse.exs` (3 GB by default, `0` turns it off), naming the free space, the floor and `docker system df`; with Docker unreachable it prints that the check was skipped (`testing/FR-945`).
- `mix prepush` that passes on a clean tree records `prepush<TAB>commit<TAB>tree` in `_build/prepush.passed`, and says so when a tracked file kept it from recording. The shipped `pre-push` hook runs `mix gatehouse.passed prepush <sha>` for each head pushed to `main` instead of `mix prepush`, so a push runs no suite and refuses a head with no recorded pass, naming `mix prepush` (`testing/FR-940`).
- `mix gates.check` fails a push gate whose static step needs another static step, naming both, so one run reports every static failure (`testing/FR-939`).
- `mix deps.audit` reads every tracked `mix.lock` with a `mix.exs` beside it, and each finding names its lock and the command that rewrites that lock: `mix lagrange_gen.prewarm.lock --write --update <package>` for `docker/sandbox-prewarm/mix.lock`, a project's own under `deps_audit: [writers: ...]` (`testing/FR-941`, `FR-938`). `mix gatehouse.maintain`'s `deps.update` rewrites the prebuilt lock after it.
- A package's test code lives under `test_kit/`, beside `lib/`, and
  `mix gatehouse.api` lists it in `test_kit.snapshot`; a row that moves
  between a package's two listings is moved, not dropped. The tier, the
  graph surface, `package_surface`, the test registries and the `openspec`
  source dirs read both directories, and the source rule
  `Gatehouse.SourceRules.TestCodeInLib` fails a `lib/` module that compiles
  only in test (`testing/FR-928`).
- `mix gatehouse.mutate` runs an app with no `deps` directory of its own on the root's, whatever `MIX_DEPS_PATH` the caller has, so a package's baseline no longer goes red on missing dependencies. The `mutation:` key `shared_deps:` is gone; no project set it.
- The test closure resolves a route's module against its router `scope`'s alias, as Phoenix does, so `mix gatehouse.mutate` and the diff selection pick a test that mounts a routed LiveView through the router.
- `mix gatehouse.fix` run by name reruns itself in the environment the project's `cli/0` prefers for `precommit`, and its `{:run, command}` fixes get that `MIX_ENV`. In `dev` its `deps.unlock --unused` dropped the locks of dependencies only the test environment resolves.
- `Gatehouse.HeavyRun` is one lock per machine: `mix prepush`, `mix test.lanes` over every suite and `mix gatehouse.heavy -- COMMAND` wait their turn and print who holds it, and a dead holder frees it at once (`testing/FR-935`).
- `mix gatehouse.fix` exits non-zero when a fix fails, after running the others (`verification/FR-911`).
- A keyword `gates:` names `:usage_rules`: `mix usage_rules.sync --check` in a `dev` subprocess, scoped to `mix.{exs,lock}` and `.claude/skills/**`, fixed by `mix usage_rules.sync --yes` (`verification/FR-990`). It needs `:usage_rules` in the project's dependencies, so it is not a default.
- `mix gatehouse.connection` holds a product's framework keys under the ceiling in its Gatehouse config, and a graph's contexts may be inline in that config (`platform/FR-079`).
- `Gatehouse.SourceRules.Templates` fails a heredoc in `lib:` that opens
  `defmodule MyApp`. `Gatehouse.Tests.Golden` compares a generator's output
  with a recorded file, and `GOLDEN_RECORD=1` records it.
- `package_surface` judges its failing rows from the tree alone: a row only a
  checkout under `products:` contradicts is reported, and `--write` still
  records it (`testing/FR-305`).
- `mix gatehouse.step NAME [--format json]` runs one gate step alone and
  prints each finding's `rule`, `file`, `line`, `message`, `fix` and `blocks`;
  it exits 0 when the step passes or only reports and 1 when it blocks.
  `Gatehouse.Step` gains `check:`, the check behind the step.
- `mix igniter.install gatehouse` (`mix gatehouse.install`) gives a Mix project
  `.gatehouse.exs`, the `precommit` and `prepush` aliases, a `.gitattributes`
  line per bookkeeping glob and the merge driver. A `precommit` alias already
  there is replaced. `mix gatehouse.merge_driver` registers the driver in a
  clone from `priv/bookkeeping_merge.exs`.
- `priv/runners/` ships `lefthook.yml`, `.check.exs` (ex_check) and
  `.pre-commit-config.yaml`, each calling `mix gatehouse.step` per default step.
- A keyword `gates:` names `:ash_codegen`, `:sobelow` and `:source_rules`,
  each configured in `.gatehouse.exs` and checking nothing until it is:
  `ash_codegen: [projects: [{dir, app | [app]}]]` (`Gatehouse.AshCodegen`),
  `sobelow: [projects: glob | [glob]]` (`Gatehouse.Sobelow`) and
  `source_rules: [modules: [rule_module], exclude: [regex]]`
  (`Gatehouse.SourceRules.run/1`).
- `Gatehouse.SourceRules.listed/2` outside a git checkout walks the tree
  without following links and with the scan exclusions, instead of raising.

### Breaking

- A product whose `precommit` is a plain mix alias appends `"gatehouse.passed.record precommit"` to it, or its pushes to `main` need a recorded `prepush` pass as before (`testing/FR-1190`, `testing/FR-1286`).

- `gatehouse/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `Gatehouse.BoundaryOptOuts.lowered/2` and `Gatehouse.Memory.merged/2`
  are removed: `--write` rewrites each baseline in place, lowering or
  replacing counts, dropping stale rows and keeping each row's owner and
  end date (`testing/FR-930`). `Gatehouse.BoundaryOptOuts.main/1` and
  `main/2` are internal; `mix gatehouse.boundary_opt_outs` runs them.
- `Gatehouse.DepsAudit.report/4` is internal; `mix deps.audit` is the way to run the audit.
- `Gatehouse.PackageSurface.Api.rows/1` and `Gatehouse.PackageSurface.exports/1`
  are internal: `rows/2` takes the listing and `exports/2` the directory, and
  only Gatehouse calls them.
- `Gatehouse.Tests.Lanes.with_slot/2` is internal: lanes, repeat runs and
  compiles share one budget (`Gatehouse.Budget`) sized from the machine at
  run time, and a lane table's `at_once/0`, `partitions/0` and `cases/0`
  return a pin or `nil`.
- `package_surface` no longer counts old names: the `old_name:` and
  `old_name_allowed:` settings, each package's `old-names.ceiling`, and
  `Gatehouse.PackageSurface.old_name_rule/1`, `old_names/2` and
  `old_name_problems/2` are removed; a source rule with an allowlist
  replaces them (`testing/FR-309`).

- Every source rule and gate step runs under a heap cap
  (`GATEHOUSE_HEAP_CAP`, MB; 1 GB a rule, 4 GB a step); one killed by it
  fails naming itself and the cap (`verification/FR-904`).
- The gate summary shows each step's peak memory; a `memory: [baseline:]`
  section fails a step past double its baseline plus 100 MB, and `mix
  gatehouse.memory --write` records the last run (`verification/FR-905`).
- The lane runner kills a lane whose process tree passes
  `GATEHOUSE_LANE_RSS_CAP` (MB, default 4096), and fails a run that leaves
  new files or a link back into the checkout (`testing/FR-904`, `FR-905`).
- The budget's CPU bound counts idle schedulers, not the load average; gate
  and lane child VMs start with busy-wait off and a dependency compile
  partition count from the budget (`testing/FR-901`, `FR-908`).
- `mix gatehouse.brief` runs, with the context's own tests, the live tests
  `openspec/promoted.tsv` lists that name one of its modules
  (`Gatehouse.Brief.promoted_tests/2`).
- A keyword `gates:` names `:deprecations`, which runs `mix
  gatehouse.deprecations`: each `@deprecated`, `@doc deprecated:` or
  `@moduledoc deprecated:` past its `Removed after YYYY-MM-DD.` date is
  reported by its function, and one with no date is reported.
  `--fail-after DAYS` fails on one more than that many days past
  (`testing/FR-300`).
- `mix gatehouse.deps_audit` audits only the git-tracked `mix.lock` and
  `apps/**/mix.lock` (`Gatehouse.DepsAudit.lockfiles/1`), so a lockfile a
  test left in the tree no longer fails the step. It runs both audits with
  a unicode `standard_io`, so mix_audit's JSON parses under any locale; a
  report that still does not parse is reported naming the command and the
  parse error. A step that prints invalid UTF-8 beside another step no
  longer ends the gate run.
- `mix gatehouse.tier --ceiling <file>` counts the framework modules a
  product names that are neither public nor extension tier, reading each
  module's tier from the resolved dependencies that hold an `api.snapshot`,
  so a `LAGRANGE_PATH` checkout is the one read. It fails past the count the
  ceiling file holds, naming each module the files at `HEAD` did not name
  and its file, or when the file is missing; a lower count passes and prints
  the ceiling to commit. `Gatehouse.Tier.framework/1`, `references/2` and
  `verdict/3` are its parts.
- `Gatehouse.SourceRules.AshWay`, `OutsideCalls`, `StageKills`, `Telemetry`,
  `OwnerLookup` and `TestHygiene` ship the source rules a project kept its
  own copy of. Each reads `source_rules:` in `.gatehouse.exs` (`lib:`,
  `tests:`, `seams:`, and `http:`, `stages:`, `owner:`, `hygiene:` for the
  rules that name a project's modules); a rule whose key is absent checks
  nothing. `Gatehouse.SourceRules.config/0` reads the section and `seam/2`
  a rule's row of the `seams:` file.
- `mix gatehouse.codemap [--write]` writes or checks the table between
  `<!-- codemap:start -->` and `<!-- codemap:end -->` in the doc
  `codemap: [doc:, packages:, layers:]` names: a row per package (path,
  layer, `mix.exs` description) and per `brief:` context (directory, layer,
  moduledoc), each with its first sentence. A keyword `gates:` names
  `:codemap`.
- `mix gatehouse.brief <Context> [--json]` prints a context's layer, rank,
  callees, exports, Ash domains with their resources and actions, the
  requirements naming its modules, its test command and the `precommit`
  steps on its files (`Gatehouse.Brief`). `.gatehouse.exs` takes a
  `brief: [trees:, tests:, contexts:, namespace:]` section.
- A keyword `gates:` names `:tier`, which runs `mix gatehouse.tier --ceiling
  openspec/internal-framework-references.ceiling`.
- A keyword `gates:` names `:registries`, which runs `mix
  gatehouse.registries`: Oban queues, config keys, env vars and test
  subjects declared against used, a worker on another extension's queue,
  each against `registries.baseline`. `--write` baselines the first run
  and afterwards only drops stale rows.
- A keyword `gates:` names `:"deps.audit"`, which runs `mix
  gatehouse.deps_audit`: `mix hex.audit` and `mix deps.audit` against the
  committed `deps.accepted`. An unaccepted retired package or advisory
  fails, named with its patched versions; a stale row and an unreachable
  feed are reported.
- A keyword `gates:` names `:complexity`, which reports each package's
  measures above its `complexity.ceiling`.
- `package_surface:` takes `old_name:` (a regex) and `old_name_allowed:`
  (prefixes that stay), and the check reports a package whose `lib` holds
  more matches than its `old-names.ceiling` (`testing/FR-292`).
- A keyword `gates:` names `:graph`, which runs `mix gatehouse.graph --check`
  after `compile`.
- `mix gatehouse.githooks` points `core.hooksPath` at the hooks this
  package ships: a `pre-push` that runs `mix prepush` for the trunk and
  `mix openspec.check` otherwise. A repository's own hooks path is kept.
  The hooks directory is the one the current project resolved, read at run
  time, and is written relative to the checkout's top level when it lies
  under it, so each linked worktree runs its own.
- A project whose `.gatehouse.exs` names no `tests: [lanes:]` table runs
  its one suite at its root, so the default `prepush` gate's
  `test.affected` works without a table.
- `Gatehouse.Planner.run_on/1`, `narrow/2`, `captures/2`, `existing/2` and
  `reader/0` build a planner's `plan/2`; `Gatehouse.Gates.check!/2` and
  `script!/3` are the step bodies around a check and a script.
- `graph: [root:, namespace:, contexts:, callers:, ceilings:]` measures a
  product's context graph with `Gatehouse.Graph.Tree`, and
  `Gatehouse.Graph.Surface` limits the framework modules it names to those
  a resolved dependency's `api.snapshot` lists. `Gatehouse.Graph.violations/2`
  adds the `listed export`, `ceiling` and `surface` rules;
  `mix gatehouse.graph --check` fails on all but `baseline` and `ceiling`,
  and `--write-baseline [--allow-raise]` re-measures the baseline.

### Breaking

- Removed, as nothing in Lagrange or its products calls them:
  `Gatehouse.Config.keys/0`, `Gatehouse.Mutation.Operators.operators/0`,
  `Gatehouse.Tests.Closure.index/1`, `Gatehouse.Tests.Closure.tests/1`,
  `Gatehouse.config/0` and `Gatehouse.version/0`.

## 0.1.0

- First release: gates, source rules, test selection and lanes, mutation
  runs, bookkeeping merges, doc rules, Boundary opt-out counts and
  package surface checks, extracted from the Axonn repository's `ops/` tools.
- `mix gatehouse.boundary.adopt` puts every module of a Mix project in a
  boundary.

### Breaking

- `Gatehouse.Tests.Lanes.partitioned/2` is private; a lane's cases come
  from `max_cases/1`, the table's `cases/0` shared by the lanes at once.
