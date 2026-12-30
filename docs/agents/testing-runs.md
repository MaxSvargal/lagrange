# Running tests

Read this when choosing which tests to run, when two runs collide, when a
run hangs, or before recording a speed. The run table is in
[`testing.md`](testing.md).

## Which run, and when

**Lines code in parallel; heavy runs take turns** (`testing/FR-935`). While
iterating run the failing tests, then `mix test.affected`, then the
steps you touched with `mix gatehouse.step NAME`; the commit runs the
cheap gates on the staged tree. [`mix check`](gates.md#push) runs the full suite.

**A machine runs `GATEHOUSE_HEAVY_RUNS` heavy runs at a time, one unless set**
(`testing/FR-935`; a loop host sets 2). `mix test.lanes`, `mix test.lanes
--full`, `mix check`, a Molecule scenario and an image-building test hold a
seat, a loopback port from 47047 down in steps of two; one beyond the count
waits and prints who holds the first. A light run, `mix test`, `mix
precommit` or the commit's own gate, takes no whole-run seat. A
light run stays light on another seat: a precommit step's overload rerun goes
to a check host as `precommit-step:NAME`, which `lagrange-lane-gate` runs
outside its heavy queue (`testing/FR-1476`). A dead holder frees its seat, so
nobody kills anything. Run other heavy work under `mix gatehouse.heavy --
COMMAND`, never a process that only sleeps on the port.
`GATEHOUSE_HOST_HEAVY_RUNS` adds host seats from 47000 down, shared by a host's
products (`testing/FR-1231`). `enqueue [--after ID] -- CMD` queues in turn,
prints an id; `wait ID` and `status` read it (`testing/FR-1239`, `FR-1240`).
`cancel ID` stops your own run, queued or running (`testing/FR-1354`); never
`pkill` or `killall` a run by name.
Inside a run, its
container scenarios take `GATEHOUSE_DOCKER_TURNS` turns at once, else the
Docker VM's memory over `GATEHOUSE_DOCKER_SCENARIO_GIB` and half its CPUs,
one when neither is set (`testing/FR-1094`). Container tests stay out of a
plain `mix test` and `mix test.affected` (`testing/FR-936`).
(check: ops/test/tier_lanes_test.exs)

**A local agent with independent work can detach precommit** (`testing/FR-9181`).
For a build that records a Gatehouse verdict, run
`MIX_ENV=test mix gatehouse.quiet precommit --detach` once. Keep this
worktree unchanged, work on another tree or review independent inputs,
then run the printed wait command with the same environment. For example,
`MIX_ENV=test mix do deps.loadpaths --no-deps-check + gatehouse.quiet wait precommit ID --timeout 0`
checks once without compiling. To keep coding here, add `--snapshot`
when submitting. The worker checks the submitted files in a disposable
checkout. Linked worktrees with identical inputs can share it. Keep
dependencies fixed and recheck after edits before claiming a pass.
A lane that waited adds `on=machine_slot`, `ms` and `port` to a wait event. The dependency flag applies to reading
status only. The worker runs the original `mix precommit` alias.

A repeat on the same tree joins the job. Submission is pending. On exit
75, a running job can be collected again, a lost or stale one needs fresh
proof. A failed job returns its exit and the tail of its log. Only a
green result for that id, tree and current inputs counts. Commit hooks
and loop-owned gates retain their existing protocol.
(check: packages/gatehouse/test/mix/tasks/gatehouse_quiet_test.exs)

**An affected-test lane still needs a machine slot** (`testing/FR-9180`).
The local pool reserves CPU and database capacity first. The machine
then shares test ports across runners. The plan sizes its pool once.
A queued lane gets first choice of one free port in its range. The
unpinned head may use recovered capacity if both load averages are
below the ceiling and a fresh memory reading supports that port.

For example, `running: none; waiting: focus; machine slots: focus`
means the child has yet to start. `mix gatehouse.heavy status` lists
the request under seat waiters. For the default first port,
`lsof -nP -iTCP:47049 -sTCP:LISTEN` identifies its holder on macOS.
Keep the original job, do independent work on another tree, then collect
its exit status. An interrupted job proves nothing. Pinning
`GATEHOUSE_MACHINE_SLOTS` disables the memory check.
(check: packages/gatehouse/test/gatehouse/machine_slots_memory_test.exs)

**A lane-gate seat runs on its share of the loop cluster's connections**
(`deployment/FR-581`). The `loop_host` role writes `GATEHOUSE_DB_CONNECTIONS`
into every lane-gate row's settings and `LANE_GATE_ENV`, so the run's unit has
it: the inventory's `lagrange_loop_lane_gate_db_connections` when set, else the
cluster's `max_connections` less its reserve, the loop database's limit and the
stagings' pools, over the host's lane-gate seats (at least the heavy runs),
rounded down. The defaults give two seats 66 each. A row whose `env` names
`GATEHOUSE_DB_CONNECTIONS` keeps its own. A computed share under one gate's
need is refused at load, beside the cluster budget (`deployment/FR-376`),
naming every figure; an inventory share is the operator's and is not checked.
(check: packages/lagrange_host/test/loop_connections_test.exs,
packages/lagrange_host/test/loop_host_lane_gate_env_test.exs)

**A lane-gate entry's wall time will count from its start**
(`deployment/FR-582`, planned: task 3.1 of
`bound-a-gate-runs-connections-by-its-cluster`, after
`end-a-lane-gate-entry-within-its-wall-and-grace`). Today the clock starts with
the unit, so a hung fetch or a client that never closes standard input is not
bounded by it. Once built, the entry takes its deadline and arms its watchdog
before it reads the bundle, the unit gets `RuntimeMaxSec` of the time left plus
the grace, and an entry that reaches its deadline before its unit exits 124
with the wall time line. (unenforced)

**Gate commands take a gate slot before they compile** (`testing/FR-1181`).
`mix precommit`, `mix test.affected`, the lane sets and `mix openspec.check`
take any slot of the machine's pool; `mix check`, `mix test.lanes` and `mix
gatehouse.handback` take all but the last, so a light run always has one. The
pool is `GATEHOUSE_GATE_SLOTS`, else the larger of 1 and the smaller of the
schedulers over 4 and the free GiB over 6. A slot is a loopback port from 46947
down; a waiter prints each holder's label, pid and directory once and waits.
A command started inside a holder or a heavy run takes none. A plain `mix test`
in a package takes none. A gate command stopped by `SIGTERM`, waiting or
holding, exits 143, never 0; a stopped hand-back also writes a `crashed`
report.
(check: packages/gatehouse/test/gatehouse/gate_slot_test.exs)

**A push gate's first failure is said at once and stops the heavy work that
has not started** (`testing/FR-1123`). A failed lane prints `red: STEP: lane
LANE failed, first in FILE:LINE` and appends a `lane_red` event as it ends, a
failed step prints `red: STEP failed` and appends `step_red`. From then on no
heavy-tier lane starts in any step, and a container scenario waiting for its
turn leaves the queue and is named as not run; what runs finishes and records.
`GATEHOUSE_KEEP_GOING=1` (`lagrange-prepush --keep-going`) runs every lane and
turn, except after a red of the prepush's cheap stage (`testing/FR-1308`).
(check: packages/gatehouse/test/gatehouse/tests/fail_fast_test.exs)

## What reruns

**A test file runs when what it loads changed** (`testing/FR-001` to
`FR-004`). `Gatehouse.Tests.Closure` gives each test file a closure: the
test, every file defining a module it names (transitively), `mix.lock`,
`config/`, the migrations and the test helpers; a port in
`ops/engine_ports.exs` is crossed only to the implementation `config/test.exs`
names. A pass is recorded under the closure's hash in
`$(git rev-parse --git-common-dir)/axonn-test-passes`, shared by every
worktree, and skips the file next time. A `tests: [store:]` starting with
`/` or `~` is that directory itself, so every clone of one user on a host
shares it, e.g. `"~/.cache/gatehouse/axonn-test-passes"`
(`testing/FR-1533`); `mix gatehouse.durations --store` prints the one in
use. A failure is never recorded; a file
mixing `machine_global` and plain tests is recorded once both lanes pass; an
all-excluded file is recorded as a skip. A module named only at run time is outside the closure
(`mix test.lanes --full` reports it); name it where the parse sees it. A
grader that scans a source tree declares `@moduletag closure: :tree`.
`mix test.affected --prune` drops keys older than 30 days.
(unenforced)

**A static step skips a project whose inputs passed** (`testing/FR-1125`,
`FR-1289`, `FR-1290`, `FR-1306`). `boundary.packages`, `sobelow`,
`packages compile alone` and `gettext` record each project's pass in the
pass store under a hash of its inputs: its files outside `test/`, `deps/` and
`_build/`, the step's configuration and tool version, and for
`boundary.packages` the lock and its in-repo runtime path dependencies. A
path dependency declared `only:` within `[:dev, :test]` enters only through
the files its `mix.exs` evaluates from it and the modules its `lib` names.
A project whose inputs cannot be hashed always runs, a failure records no
pass, and a step whose every project passed ends before its tool starts,
counted as passed earlier. `mix check --all` ignores the skip and runs
every project.
(check: ops/test/gates/static_skip_test.exs)

**`mix precommit` runs the whole-tree guards a diff can break**
(`testing/FR-1119`): an `ops/test` file declaring `@moduletag closure: :tree`
is keyed by every source file, and the `tree_guards` step runs those with no
recorded pass when the diff touches a package, ops or config source. A guard
that scans the package trees declares the tag.
(check: ops/test/gates/tree_guards_test.exs)

Which hook runs what on a push: [`gates.md`](gates.md) "Push"; `mix setup`
installs them. Nothing runs the suite at commit time or on a merge.

## Servers and collisions

**Every run clones its own database on the one tuned server**
(`testing/FR-019`, `FR-020`, `FR-063`): `lagrange-test-pg`, data on tmpfs,
durability off, idle-stopped after `LAGRANGE_TEST_PG_IDLE_MINUTES` (30 when
unset; a loop account sets `0`, which keeps it up, `testing/FR-1498`), run for every suite by
`LagrangeTestKit.Database`. The migrations name a template, built once under
a lock; each run clones it, runs on the clone through
`LAGRANGE_TEST_DB_NAME` and drops it; stale databases, what a
killed template build left and templates idle for three hours, but the three
last used, are reaped, and the least recently used templates go
before a clone when space is short. A full server that refuses connections
and has no run connected is replaced by the next run (`testing/FR-12196`).
Where Docker does not answer, the server is the installed PostgreSQL of the
image's major version (`testing/FR-12209`): `brew install postgresql@18`.

**A run gets its own server only when it reaches the cluster**:
`:machine_global` files not excluded, or `LAGRANGE_MACHINE_GLOBAL=1` or
`LAGRANGE_TEST_FRESH_SERVER=1` (`run_mode/3`). It claims a free pooled server
of its size before it starts one and hands it back with its templates at its
end; a pooled server idle for 30 minutes stops, and the account keeps at most
`LAGRANGE_TEST_SERVER_POOL` of them, 2 when unset (`testing/FR-1498`).

**Concurrent runs do not collide**: no two share a database, so the
`:real_schemas` sweep truncates only its own. Setting `LAGRANGE_DB_HOST`, to
any value, opts out onto that server's one database; set it only on
purpose. (unenforced)

**A run's lanes stay within its database connection allowance**
(`testing/FR-1525`). The lane budget reads the allowance from the lane table's
`db_connections/0`, else `GATEHOUSE_DB_CONNECTIONS` (a positive integer;
anything else is no allowance), and counts 2 connections a case. The pool,
pinned by `GATEHOUSE_TEST_LANES` or not, admits a lane only while the held
lanes' cases stay within the allowance over 2, counting a lane it does not size
at the plan's cases; a lane that waits prints `held there by DB connections`.
With no allowance the run is as it was. MEASURED 2026-11-24 on 178: 31 lanes of
a pool of 10 asked for 310 connections of 200 and the run failed with
`53300` ([`measurements.md`](measurements.md)).
(check: packages/gatehouse/test/gatehouse/tests/db_allowance_test.exs)

**Every run prints the database cases that ran no query** (`FR-021`); move
them to `ExUnit.Case`. A full run writes them to `_build/test/idle_db.tsv`,
graded against `idle_db` in `test.ceiling`.

⚠️ **The database is not the only shared resource.** A product's test
endpoint port is hashed from the checkout and `MIX_TEST_PARTITION`
(`config/test.exs`); two suites on one port fail with `:eaddrinuse` or in unrelated modules.

**Make every worktree with `mix gatehouse.lane.new NAME [--base REF] [--dir PATH] [--branch BRANCH] [--change CHANGE] [--account ACCOUNT]`**
(`testing/FR-1109`; `--account` when another host account works in it), lanes and the orchestrator's fix trees alike: it adds
`lane/NAME` (or `--branch`) under `<repo>-wt/`, clones `deps/` and `_build/`
from the invoking checkout, prepares it once per lock and installs the
githooks. Do not run `git worktree add` and copy by hand: an empty `_build`
compiles every dependency again. MEASURED 2026-11-09 on the owner's Mac (load
average 19 to 29): first `MIX_ENV=test mix compile` 370 s from an empty
`_build`; the whole command 73 s, its compile only the workspace's packages.
`--change` first claims the change for the lane, so the loop does not start it
too (`coding-loop/FR-241`). Below the prepush disk floor it first prunes the
finished worktrees (`testing/FR-1341`). Finished lane worktrees also go when a
landing lands their branch (`testing/FR-1340`) and each day from the seat's
agent: run `mix gatehouse.seat.install` once on each Mac seat (`testing/FR-1342`);
dev1 gets the same daily run from the `loop_host` role's `lagrange-seat-prune`
timer. Land branches with `mix lagrange.land`
([`gates.md`](gates.md), "Push").
(check: packages/gatehouse_openspec/test/lane_new_test.exs)

**A lane worktree's `deps/` comes from the gates' preparation**
(`testing/FR-1045`): `Ops.Lanes.prepare/2` clones each missing dependency
from the main checkout, runs `mix deps.get` and stamps
`_build/gatehouse_prepared` against `mix.lock`. Do not copy `deps/` by hand.
A worktree with no `deps/` needs one `mix deps.get` first, which the session
hook runs (`testing/FR-1003`). (check: ops/test/seed_builds_test.exs)

**A hand-back's trial tree keeps its builds between runs.** `mix
gatehouse.handback` puts the trial merge at one path per lane,
`_build/gatehouse_handback/trial`, and parks each ignored `_build/` of it in
`_build/gatehouse_handback/builds` for the next run, so an unchanged lock
compiles no dependency again. Mix's manifests hold the tree's path, so a
clone at a new path compiles every path dependency. A second hand-back of
the same lane at once takes a throwaway path. Deleting
`_build/gatehouse_handback` frees the disk and costs one full compile.
(check: packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs)

⚠️ **A worktree needs its own `deps` and `_build`, cloned, not symlinked.**
Mix keys its build lock on the path string, symlinks unresolved, so
checkouts sharing one `_build` write the same beams, and a `mix deps.get`
in one rewrites a shared `deps` under the others. `mix gatehouse.worktree
add PATH BRANCH` clones both from the main checkout (copy-on-write on APFS)
and runs `mix deps.get` in the worktree; precommit's first step,
`deps_own`, refuses a linked `deps` or one behind `mix.lock`
(`testing/FR-1024`). A symlinked `_build` also serves the main checkout's
`priv`, so asset and browser tests see its JS.
(check: ops/test/gates/deps_own_test.exs)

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

* **A recorded time carries the load it ran under.** The duration store keeps each
  file, test, lane and prediction time with the host's load factor at its end
  (the one-minute load over the seat's CPUs, at least 1) and reads it divided by
  that factor, so a file timed on a busy host is remembered at its work.
  `mix gatehouse.durations` prints each file's typical time, its raw median and
  the median factor of its samples; `mix gatehouse.durations --loaded` lists the
  rows whose every sample ran above a factor of 2. A step's start line gives
  its wall time at the current factor and names it. (unenforced)

## What bounds a hung test

* **The ceiling is 180 000 ms.** `LagrangeTestKit.start/1` sets it, with
  `assert_receive_timeout: 3_000`, and the helpers of `gatehouse`,
  `gatehouse_openspec`, `ops` and `lagrange_host` pass it, so a test slowed
  by a loaded machine still finishes (the owner's decision of 2026-11-28).
  A suite's `exunit:` option overrides either.
* **The tag bounds the test body only**, not `setup_all`.
* **`trace: true` sets the timeout to `:infinity`**, and `--slowest N`
  implies `--trace`. Profile with an external wall clock.
* **CI jobs declare `timeout-minutes`**, set several times above the
  measurement.
* **`LagrangeTestKit.Watchdog`** (a suite's `watchdog:` formatter) prints
  what is running and halts a run that stops making progress. Its ceiling is 900 000 ms, or 1 800 000 ms under
  `LAGRANGE_INTEGRATION_CLI=1`; `LAGRANGE_TEST_SILENCE_MS` overrides it for one
  run, and `0` turns it off.
* **A heavy seat's holder ends after `hang_minutes` of silence, and waiting
  is not activity** (`testing/FR-1416`, `FR-1477`). Its own wait notes,
  `heavy run: LABEL is waiting for HOLDER` and `machine slots: LABEL waits`,
  do not count as output; a holder that only waits ends as hung, and its
  last line names what it last waited for.
  (check: packages/gatehouse/test/gatehouse/heavy_hold_bound_test.exs)
* **A gate's child that printed nothing and used no CPU for `hang_minutes` ends with a `hung:` line** (`testing/FR-1397`). Every child the queue runner, the mutation runner, the overload rerun and the remote streams start runs under `Gatehouse.Child`: exit 124 and `hung: printed nothing and used no CPU for N minutes: COMMAND in DIR`, its process group ended with it. `heavy_run: [hang_minutes: 0]` turns the quiet bound off.
  (check: packages/gatehouse/test/gatehouse/child_test.exs)
* **A quiet gate prints a heartbeat** (`testing/FR-1399`). A gate that printed nothing for 60 s while it waits on running steps, on a seat for an overload rerun or on that rerun prints `gate: 12m30s; waiting on STEP 9m (last output 4m ago)`, one entry per step it waits on; a busy gate prints none. The heartbeat is output, so an outer `hang_minutes` watch counts it: the inner bound of `Gatehouse.Child` ends an inner hang. The precommit offload and the remote streams end a seat that goes quiet for `hang_minutes` as well.
  (check: packages/gatehouse/test/gatehouse/gates_heartbeat_test.exs)
* **No gate code moves the VM's working directory** (`testing/FR-1400`). A Mix task Mix runs once per umbrella child runs as a child process; when a step lands with the VM's working directory moved, the gate puts it back and fails that step with `moved the VM's working directory to DIR`.
  (check: packages/gatehouse/test/gatehouse/gates_working_directory_test.exs)

## A browser step that failed

* **Read the server errors under the message first.** In Axonn,
  every `AxonnWeb.BrowserCase` failure lists the error reports
  logged since its test began (`AxonnWeb.TestSupport.ServerCrashes`): a
  LiveView that crash-loops on mount looks, from the page, like a predicate that never
  comes true. (unenforced)
* **A nested LiveView sees only its `:session` once connected**: the
  [web kit's usage rules](../../packages/lagrange_web_kit/usage-rules.md).
* **`document.documentElement.lang` does not follow live navigation**;
  assert on the control's own state, such as `aria-checked`.

A browser log holds NUL bytes: send it to a file and read it with
`LC_ALL=C grep -a`. The browser serves `priv/static`, so `mix assets.build`
follows a CSS or JS change. The reference-parity step writes its
screenshots to `${TMPDIR}reference-parity`.

## Tracing is a switch, not a tier

A product's tracing switch turns OpenTelemetry on (`trace-through-ash`, D45);
`config/runtime.exs` reads it once and `Lagrange.Tracing.setup/0` attaches
the Ash tracer, the Ecto and Oban handlers and cross-job context, or nothing. No test is excluded without it. A tracing
test attaches for its own module through `Lagrange.Tracing.Egress`, restores
the starting state on exit and is `async: false`; Axonn's:
[`2026.md`](../measurements/2026.md).
