# Test tiers

Read this when a test needs something this machine may lack (Docker, a
browser, the agent CLI, the network, a Linux host, time), when a test is slow,
or when adding or moving a tier. The tier table is in
[`testing.md`](testing.md).

A tier is one registry entry with one switch or probe: the kit's
`tiers.exs`, or `ops/tiers.exs` for this product's tiers and where each
runs. A suite names its tiers in `LagrangeTestKit.start(tiers: ...)`.

In Axonn, `:soak` holds `AxonnWeb.Browser.StudioPreviewCanvasTest`'s two
36-stream cases, 25.1 s of a 285.2 s `apps/axonn_web` run: load-sensitive. It is earned by a workload with no
shorter equivalent, not by slowness: measure what the long run buys before
reaching for it. A soak test that fails only under the gate's own load is
recorded as a finding.

`:a11y` holds tab order and keyboard and ARIA exposure; rendered-appearance
checks were withdrawn.

`:playwright` needs the driver (`npm ci` against `package-lock.json`) and
the Chromium revision its `browsers.json` pins, installed in the
machine-wide registry. `mix assets.setup` installs both, and a browser
probe (Axonn's `AxonnWeb.PlaywrightBrowsers`) names a mismatch (revisions
wanted and present, registry path, install command) in the exclusion
banner. With `LAGRANGE_REQUIRE_BROWSER` set, the mismatch raises.

A smoke journey (a product's `test/<app>_web/journeys/*_smoke_test.exs`)
holds only the journey kit's verbs, no `def` (`verification/FR-061`), and
passes both under LiveViewTest and in the browser; `smoke.ceiling` counts
them. A flow the verbs cannot express, such as a canvas drag, a frame or a
live reload, is not a smoke journey. A core one goes to the browser tier, the
product's `test/<app>_web/browser/`, as a `use LagrangeWeb.Journey,
browser: true` module whose acts drive the page. Any other goes to a module
test of its context.

A generated app's tests (`Lagrange.TestKit.GeneratedApp`) resolve their
dependencies offline from the run's cache (`testing/FR-042`): one directory
per lockfile hash under `$LAGRANGE_GENERATED_DEPS` (default
`$TMPDIR/lagrange-generated-deps`), copied into each app with `HEX_OFFLINE=1`.
`mix check` fills it before the machine-global lanes start;
Axonn's `mix test.generated_deps` fills it by hand, network up. A lockfile
with no cache gets one built from this checkout's `deps`, fetching only what
they lack; a fill that fails names the lockfile hash and that task. Only
`test_support/generated_app_registry_test.exs` fetches from the registry
(`deps: :fetch`), in `:integration_reference`. `mix ash.codegen` inside an
app runs under the `:ash_codegen` share in `test/shares.exs`. The hosting
docker tests build on `MaterializedSandbox.offline_image/0`, built once per
bake digest; each file keeps one `:cold_image` test that builds it fresh.

A tier changes no key: a pass is keyed over the test's closure under
`GATEHOUSE_CLOSURE` (`module`, the default, or `node`; gates.md).

The nightly whole proof records which modules each test file ran and pushes
that map to the mirror's `refs/gatehouse/coverage` (`deployment/FR-430`).

## Where a test's links come from

Under `GATEHOUSE_CLOSURE=node` a test is selected when a chain of links
leads from it to a changed function or body. Each link says its source
(`testing/FR-12203`):

| source | the link comes from |
|---|---|
| `compiler` | the calls, macros, structs and modules the compiler recorded for the file |
| `config` | a module named in the evaluated configuration of a loaded application, or the module `ports:` gives a port |
| `declared` | a call to a finder |
| `source` | the text alone: a string that names a file, a Mix task, a gate step, a module or a template |
| `module` | a file with no compiler record, which reaches all of its module closure |
| `recorded` | `ops/baselines/recorded_links.tsv`: a module the test ran and no other source links |

`GATEHOUSE_CLOSURE=node mix gatehouse.affected --since REF --dry-run
--explain` runs no test. It prints `test  <- cause` for each selected test,
then the shortest chain to the cause, a link a line with its sources:

```
test/a_test.exs  <- lib/b.ex: B.run
  test/a_test.exs -> test/a_test.exs: ATest.run  compiler
  test/a_test.exs: ATest.run -> lib/a.ex: A.one  compiler
  lib/a.ex: A.one -> lib/b.ex: B  declared
  lib/b.ex: B -> lib/b.ex: B.run  compiler
```

A line that ends `module (no compiler record)` names a file that selects
more than it has to. The lanes of `mix gatehouse.affected` and the gate step
`boundary.packages` write the records; a plain `mix compile` writes none. A
cause with no chain under it is one the present tree has no link to, such as
a removed function.

Code that looks for modules by what they are calls a finder with a literal
query, `Lagrange.Discovery.modules(behaviour: B)` or `(exports: {:name, 0})`,
and is linked to each module that has it (`testing/FR-12204`). A module
marks its own function as a finder:

```elixir
Module.register_attribute(__MODULE__, :gatehouse_finder, persist: true)
@gatehouse_finder {:modules, 1}
```

`mix gatehouse.reach --unresolved` lists the places no link can follow: code
that lists loaded modules outside a finder, or evaluates a text that is no
literal. `--against-runs` names each module a test ran that its closure
lacks, and `--write` adds the rows. It prints a row as one to delete only
when another source gives all of its module (`testing/FR-12206`).

## Writing a tier's switch

* **Probe, do not assume.** Probe the dependency and exclude the tier, so a
  run without it reports honestly instead of failing on an absence it never
  claimed to test. (unenforced)
* **Call `System.find_executable/1` first.** `System.cmd/3` raises
  `ErlangError :enoent` for a missing binary, and from `test_helper.exs`
  that stops every test in the app.
* **A missing dependency takes down only the runs that use it.** The
  agent-CLI guard is off only in `config/test.exs`, and only when the run has
  not asked for the tier; tests that need the binary call
  `System.find_executable/1` themselves. (unenforced)
* **Probe what runs, not what launches it.** When a dependency is pinned in
  two files, probe both.


## Speed

A test stays fast by how it is written (`testing/FR-1098` to
`testing/FR-1103`). Five kit helpers cover the usual causes of a slow file:

* **Wait with `LagrangeTestKit.Within.until/2`, not a sleep.** It calls the
  function until it returns a truthy value other than `{:waiting, detail}`,
  pausing 10, 20, 40 ... ms up to `timeout:` (default 1000 ms), then fails
  naming `label:` and the last value. A state that emits an event is waited
  for with `Events.assert_event/2`. (check: ceilings)
* **Build an expensive fixture once with `LagrangeTestKit.Fixtures.once/2`.**
  Called from `setup_all`, it puts the value in every test's context and
  runs `teardown:` after the module's last test. The fixture is shared, so a
  test that writes to it copies it first. Builders named in
  `tests: [fixture_builders:]` and called from `setup` are counted by the
  `setup_rebuilds` rule. (unenforced)
* **Build a module's database rows once with
  `LagrangeTestKit.Fixtures.world/2`** (`testing/FR-1534`). In `setup_all`
  of a data case module, `world(:name, repo: Repo, build: fun)` checks out
  one sandbox connection for the module and runs `build:` on it. Each test
  runs on that connection inside a savepoint rolled back after it, so every
  test starts from the world's rows; processes the test starts reach the
  same connection. The world is the starting state: a test that needs an
  empty table does not use it. A module tagged `:committing` or
  `:real_schemas` is refused. (unenforced)
* **Run async.** A module that uses a kit case and passes no `async:` runs
  async; one that opts out says `async: false, reason: "..."`, and the
  `hygiene_sync_no_reason` row of `test.ceiling` counts those with no
  reason. (check: ceilings)
* **Open one converged container per module with
  `LagrangeTestKit.Converged`.** `open/2` in `setup_all` takes the heavy-run
  turn, brings the container up and converges it once; each test calls
  `check/3`, and the teardown runs `down` and releases the turn. (unenforced)

Each suite's `time.ceiling`, beside its `test.ceiling`, holds the budgets:
`wall:<tier> <seconds>` for a tier's total and `median:<path> <ms>` for each
test file over two seconds. A row only falls: one that rises ends with
`# change: <id>`, the change that raises it. `mix gatehouse.time` prints each
row against its measured median, `--seed` adds the missing rows and
`--write` lowers the rows whose median fell by a tenth. A file with no row
has a two second budget. (check: ceilings)

The `time_budget` gate step compares each file's median in the durations
store with its budget plus a fifth. A file the diff selects and that is over
it is rerun alone: still over, it is refused at a hand-back
(`GATEHOUSE_HANDBACK=1`, which `mix gatehouse.handback` sets); under, it is
reported as load. Files the diff does not select, and every file outside a
hand-back, are only reported. `GATEHOUSE_TIME_BUDGET=report`, the first
mode, says "would refuse" instead of refusing; `GATEHOUSE_TIME_BUDGET=enforce`
refuses. A refusal is counted in the friction ledger under
`time_budget.slower`, and its fix is to make the test faster with the four
helpers above, or to raise its `time.ceiling` row with `# change: <id>`.
(check: time_budget)
