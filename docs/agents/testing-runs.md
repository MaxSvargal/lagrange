# Running tests

Read this when choosing which tests to run, when two runs collide, when a
run hangs, or before recording a speed. The run table is in
[`testing.md`](testing.md).

## What reruns

**A test file runs when what it loads changed** (`testing/FR-001` to
`FR-004`). `Ops.TestClosure` gives each test file a closure: the test, every
file defining a module it names (transitively), `mix.lock`, `config/`, the
migrations and the test helpers. A port in `ops/ports.exs` is crossed only to
the implementation `config/test.exs` names. A pass is recorded under the hash
of the closure in `$(git rev-parse --git-common-dir)/axonn-test-passes`,
shared by every worktree, and a file whose key has a pass does not rerun. A
failure and a `machine_global` file are never recorded; a file whose every
test was excluded is recorded as a skip and not rerun;
`machine_global` files run when their closure changed since the upstream
base. A module named only at run time is outside the closure: `mix
test.lanes --full` reports a file that fails under a key that had passed;
name the module where the parse sees it. A grader that scans a source tree
declares `@moduletag closure: :tree`. `mix test.affected --prune` drops keys
older than 30 days. (unenforced)

`.githooks/pre-push` runs `prepush` only for a push to `refs/heads/main` (or
`master`); every other push gets `mix openspec.check`. `mix setup` installs
the hook. Nothing runs the suite at commit time or on a merge.

## Servers and collisions

**Every run clones its own database on the one tuned server**
(`testing/FR-019`, `FR-020`, `FR-063`): `axonn-test-pg`, data on tmpfs,
durability off, stopping after 30 idle minutes. `AxonnTestKit.Database`
runs it for every suite: the apps through `mix axonn.test.container`, the
packages and generated apps through `AxonnTestKit.start(migrations: ...)`
in their `test_helper.exs`. The migrations and roles file
name a template (`template_name/1`), built once under a lock.
Each run clones it with `STRATEGY FILE_COPY`, runs on the clone through
`AXONN_TEST_DB_NAME` and drops it after; dead runs' databases and templates
unused for three days are reaped.

**A run gets its own server only when it reaches the cluster**:
`:machine_global` files not excluded, or `AXONN_MACHINE_GLOBAL=1` or
`AXONN_TEST_FRESH_SERVER=1` (`run_mode/3`). `AXONN_TEST_FRESH_DB=1`, which
`mix prepush` sets, keeps the shared server; `mix axonn.test.db --stop`
removes it.

**Concurrent runs do not collide**: no two share a database, so the
`:real_schemas` sweep truncates only its own. Setting `AXONN_DB_HOST`, to
any value, opts out onto that server's one database; set it only on
purpose. (check: apps/axonn/test/promoted/share_one_tuned_test_database/run_databases_test.exs)

**Every run prints the database cases that ran no query** (`FR-021`); move
them to `ExUnit.Case`. A full run writes them to `_build/test/idle_db.tsv`,
graded against `idle_db` in `test.ceiling`.

⚠️ **The database is not the only shared resource.** `apps/axonn_web`'s
endpoint port is hashed from the checkout and `MIX_TEST_PARTITION`
(`config/test.exs`) unless `AXONN_WEB_TEST_PORT` sets it; two suites on
one port fail with `:eaddrinuse` or in unrelated modules. (unenforced)

⚠️ **A worktree needs its own `_build`, cloned, not symlinked.** Mix's
build lock is keyed on the build path string, symlinks unresolved, so
checkouts sharing one physical `_build` write the same beams. `mkdir _build
&& cp -Rc <main>/_build/test _build/test` is copy-on-write on APFS. A
symlinked `_build` also serves the main checkout's `priv`, so asset and
browser tests see its JS.

⚠️ Write `--exclude machine_global:true`, with the value. A bare `--exclude
machine_global` matches tag presence, so a test tagged `machine_global:
false` would run in no shard at all.

## Measure; never assert a speed

* Record numbers as `MEASURED <date>` with the host, next to the code they
  justify.
* Baseline in a detached worktree at the commit you compare to when your
  branch already touches what is measured.
* **Never lower a timeout to lock in a speedup.** `@timeout 900_000` is a
  ceiling for a pathological run, not a target. (unenforced)
* Concurrency is measured like everything else: browser cases are capped at
  `max_cases: 6` (11 failures at 28, none at 6). A partition is safe only as
  its own `mix test` with its own database (`mix test.lanes`).

## What bounds a hung test

* **The default ceiling is 60 000 ms and nothing here changes it.** No
  `test_helper.exs` passes `timeout:`; the only `@tag timeout:` is `900_000`
  on six `:integration_docker` modules. The slowest untiered test is 8.7 s in
  `apps/axonn` and 14.9 s in `apps/axonn_web`, so the headroom is a ceiling
  working as intended ("Measure; never assert a speed"). (unenforced)
* **`setup_all` is not bounded by the tag.** The tag bounds the test body
  only.
* **`trace: true` sets the timeout to `:infinity`**, and `--slowest N`
  implies `--trace`. Profile with an external wall clock.
* **CI jobs declare `timeout-minutes`**, set several times above the
  measurement.
* **`Axonn.TestSupport.Watchdog`** is an ExUnit formatter in both
  `test_helper.exs` files: a run that stops making progress prints what last
  started and halts. Its ceiling is 900 000 ms, or 1 800 000 ms under
  `AXONN_INTEGRATION_CLI=1`; `AXONN_TEST_SILENCE_MS` overrides it for one
  run, and `0` turns it off.

## Tracing is a switch, not a tier

`AXONN_TRACING=1` turns OpenTelemetry on (`trace-through-ash`, D45): the Ash
tracer, the Ecto and Oban handlers, and context carried across the stage job
and task. `config/runtime.exs` reads it once and `Axonn.Tracing.setup/0`
attaches everything or nothing. No test is excluded without it. The tracing
tests (`Axonn.TracingTest`, `Axonn.Tracing.RunTraceTest`) attach tracing for
their own module through `Axonn.Tracing.Egress` and restore the starting
state on exit; `Axonn.TracingWiredTest` fails if the wiring is removed. All
three are `async: false`.
