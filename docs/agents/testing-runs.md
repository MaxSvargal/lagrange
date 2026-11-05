# Running tests

Read this when choosing which tests to run, when two runs collide, when a
run hangs, or before recording a speed. The run table is in
[`testing.md`](testing.md).

## Which run, and when

**Lines code in parallel; heavy runs take turns** (`testing/FR-935`). While
iterating run the failing tests, then `mix test.affected`, then the cheap
gates. The full suite runs once, on the final head. (unenforced)

**A machine runs one heavy run at a time** (`testing/FR-935`). `mix
test.lanes`, `mix test.lanes --full`, `mix prepush`, a Molecule scenario and an
image-building test hold loopback port 47047; a second waits and prints who
holds it. A dead holder frees it, so nobody kills anything. Run other heavy
work under `mix gatehouse.heavy -- COMMAND`, never a process that only sleeps
on the port. Container tests stay out of a plain `mix test` and `mix
test.affected` (`testing/FR-936`). (check: ops/test/tier_lanes_test.exs)

## What reruns

**A test file runs when what it loads changed** (`testing/FR-001` to
`FR-004`). `Gatehouse.Tests.Closure` gives each test file a closure: the
test, every file defining a module it names (transitively), `mix.lock`,
`config/`, the migrations and the test helpers. A port in `ops/engine_ports.exs` is
crossed only to the implementation `config/test.exs` names. A pass is
recorded under the hash of the closure in
`$(git rev-parse --git-common-dir)/axonn-test-passes`, shared by every
worktree, and a file whose key has a pass does not rerun. A failure is never
recorded; a file holding `machine_global` and plain tests is recorded once
both its lanes passed; a file whose every test was excluded is recorded as a
skip. A module named only at run time is outside the closure
(`mix test.lanes --full` reports it); name it where the parse sees it. A
grader that scans a source tree declares `@moduletag closure: :tree`.
`mix test.affected --prune` drops keys older than 30 days.
(unenforced)

`.githooks/pre-push` runs `prepush` only for a push to `refs/heads/main` (or
`master`); every other push gets `mix openspec.check`. `mix setup` installs
the hook. Nothing runs the suite at commit time or on a merge.

## Servers and collisions

**Every run clones its own database on the one tuned server**
(`testing/FR-019`, `FR-020`, `FR-063`): `lagrange-test-pg`, data on tmpfs,
durability off, idle-stopped after 30 minutes, run for every suite by
`LagrangeTestKit.Database`. The migrations name a template, built once under
a lock; each run clones it, runs on the clone through
`LAGRANGE_TEST_DB_NAME` and drops it; stale databases and templates
idle for three days are reaped.

**A run gets its own server only when it reaches the cluster**:
`:machine_global` files not excluded, or `LAGRANGE_MACHINE_GLOBAL=1` or
`LAGRANGE_TEST_FRESH_SERVER=1` (`run_mode/3`).

**Concurrent runs do not collide**: no two share a database, so the
`:real_schemas` sweep truncates only its own. Setting `LAGRANGE_DB_HOST`, to
any value, opts out onto that server's one database; set it only on
purpose. (unenforced)

**Every run prints the database cases that ran no query** (`FR-021`); move
them to `ExUnit.Case`. A full run writes them to `_build/test/idle_db.tsv`,
graded against `idle_db` in `test.ceiling`.

⚠️ **The database is not the only shared resource.** A product's test
endpoint port is hashed from the checkout and `MIX_TEST_PARTITION`
(`config/test.exs`); two suites on one port fail with `:eaddrinuse` or in unrelated modules.

**A lane worktree's `deps/` comes from the gates' preparation**
(`testing/FR-1028`): before a package lane runs in a linked worktree,
`Ops.Lanes.prepare/2` clones each dependency the worktree lacks from the
main checkout, runs `mix deps.get` and writes `_build/gatehouse_prepared`;
a stamp that matches `mix.lock` fetches nothing. Do not copy `deps/` by
hand. A worktree with no `deps/` at all needs one `mix deps.get` before any
`mix` task loads, which the session hook runs (`testing/FR-1003`). (check: ops/test/seed_builds_test.exs)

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
  `test_helper.exs` passes `timeout:`. MEASURED in the Axonn product: the
  only `@tag timeout:` is `900_000` on six `:integration_docker` modules,
  and the slowest untiered test is 8.7 s in `apps/axonn` and 14.9 s in
  `apps/axonn_web`, so the headroom is a ceiling
  working as intended (the section above).
* **`setup_all` is not bounded by the tag.** The tag bounds the test body
  only.
* **`trace: true` sets the timeout to `:infinity`**, and `--slowest N`
  implies `--trace`. Profile with an external wall clock.
* **CI jobs declare `timeout-minutes`**, set several times above the
  measurement.
* **`LagrangeTestKit.Watchdog`** is an ExUnit formatter, a suite's `watchdog:`:
  a run that stops making progress prints what is
  running and halts. Its ceiling is 900 000 ms, or 1 800 000 ms under
  `LAGRANGE_INTEGRATION_CLI=1`; `LAGRANGE_TEST_SILENCE_MS` overrides it for one
  run, and `0` turns it off.

## A browser step that failed

* **Read the server errors under the message first.** In the Axonn
  product every `AxonnWeb.BrowserCase` failure lists the error reports
  logged since its test began (`AxonnWeb.TestSupport.ServerCrashes`): a
  LiveView that crash-loops on mount looks, from the page, like a predicate that never
  comes true. (unenforced)
* **A nested LiveView gets its parent's assigns on the dead render only.**
  `assign_new` shares them once; the connected mount sees only `:session`,
  and a page reached by live navigation never had a dead render. Pass what
  the child rebinds in `:session`, as
  `OrganizationSettingsLive.Embedded.session/1` does.
  (unenforced)
* **`document.documentElement.lang` does not follow live navigation**;
  assert on the control's own state, such as `aria-checked`.

A browser log holds NUL bytes: send it to a file and read it with
`LC_ALL=C grep -a`. The browser serves `priv/static`, so `mix assets.build`
follows a CSS or JS change. The reference-parity step writes its
screenshots to `${TMPDIR}reference-parity`.

## Tracing is a switch, not a tier

A product's tracing switch turns OpenTelemetry on (`trace-through-ash`, D45): the Ash
tracer, the Ecto and Oban handlers, and context carried across the stage job
and task. `config/runtime.exs` reads it once and `Lagrange.Tracing.setup/0`
attaches everything or nothing. No test is excluded without it. The Axonn
product's tracing tests (`Axonn.TracingTest`, `Axonn.Tracing.RunTraceTest`)
attach tracing for their own module through `Lagrange.Tracing.Egress` and
restore the starting state on exit; `Axonn.TracingWiredTest` fails if the
wiring is removed. All three are `async: false`.
