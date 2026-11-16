## Context

See proposal.md for the motivation. This section records the baseline and
the code it comes from.

**Baseline.** MEASURED 2026-11-06 from the owner's prepush log (host and
load not recorded in it):

| Item | Measured |
|---|---|
| `tier-integration_docker-host` lane | 1287 s, 9 tests |
| `host_cohost_molecule_test.exs` | 733 s to 1238 s over runs |
| `host_kernel_only_molecule_test.exs` | 813 s to 1130 s over runs |
| Turn waits | 13 lines of `molecule kernel_only is waiting for molecule cohost` |

Task 1.1 reruns the lane once with a log of every container start, so the
design rests on a count of converges per scenario and a split of wait and
run time, not on the spread above alone.

**How a scenario runs today.** `LagrangeHost.Molecule.run/4` takes a turn
(`molecule.ex:48` to `:56`) and then, inside `converge/5` (`:64`), writes
an ssh key, checks the `lagrange-molecule-host` image, starts a
`--privileged` systemd container, waits for ssh (30 tries, one second
apart), installs collections and runs `molecule test -s NAME`
(`:117` to `:140`). The scenario's `molecule.yml` sets the sequence
destroy, prepare, converge, verify, destroy. `host_cohost_molecule_test.exs`
is one test tagged with eleven scenario ids. A failure anywhere fails that
one test.

**What the image holds.** `Dockerfile.molecule` is Ubuntu 24.04 pinned by
digest, with systemd, sshd, sudo, python3 and a few tools from one
`apt-get install` layer. The roles install the rest at converge, onto a
container with no apt cache.

**How turns work today.** `Gatehouse.HeavyRun.turn/2` inside a run locks
loopback port `port() + 1` (`heavy_run.ex:57` to `:59`), so scenarios and
image builds take turns on one lock. Lane slots (`testing/FR-901`) take the
ports after the first two.

**What the checks are.** A scenario's `verify.yml` (15.5 KB for `cohost`)
holds many named assertions. Some read the container's state after the
converge (a service is active, a port answers). Others read what the
converge wrote to a file or what a task would have done with a variable,
which a render holds already.

### The rest of the prepush wall

Folded in from the withdrawn `cut-the-prepush-wall-time`. Its from-scratch run is `testing/FR-1131` of `block-the-next-landing-on-a-red-full-run`.

The figures below come from the server's log `~/loops/logs/prepush-fef32648.log` and the pass store `/srv/git/lagrange.passes`, read on 2026-11-09.

MEASURED 2026-11-09, server prepush of `fef32648`, 2577 s in all:

| Where | Wall |
|---|---|
| `affected` step | 2351 s, starting about 226 s late, waiting on `boundary.packages` (`stage_needs/2` in `ops/lib/gates.ex`) |
| `cohost` scenario | about 998 s; its converge runs 7 nested playbooks, 3 of them `-again` replays (`single-demo-tree-again`, `owner-again`, `guest-again`) |
| `loop_host` | about 425 s |
| `loop_host_adopt` | about 157 s, rerun by a `loop_host` change although it reaches only `databases` |
| `pg_upgrade` | about 74 s |
| backups container drill | about 147 s, after waiting about 27 min for its turn |
| `products` | about 182 s |
| `kernel_only` and `names` | about 247 s |
| Docker scenarios, serial sum | about 2230 s (one turn at a time, `Gatehouse.HeavyRun.turn/2`) |
| `loop_host_prepush_test.exs`, `loop_host_checkouts_test.exs` | 624 s and 522 s (`async: false`, a real converge per test) |
| `boundary.packages` | 43 to 373 s (once 1059 s); compiles every package in `MIX_ENV=test`; `seed_builds` seeds hex deps only |
| `sobelow` | 75 to 524 s; every project on every prepush, no skip |
| failed server prepush runs | about 10 of 22, failing in `affected`, reported after 1500 to 3200 s |

MEASURED 2026-11-09, the owner's Mac (14 cores, other lanes running),
`mix test --warnings-as-errors test/loop_host_checkouts_test.exs
test/loop_host_prepush_test.exs` in `packages/lagrange_host` at
`a1962e3d8`, 79 tests, all passing:

| Modules | Wall | Load average, start to end |
|---|---|---|
| both `async: false` (`main`) | 1228.9 s (1227.7 s sync) | 18.4 to 45.5 |
| both `async: true` (`person-test-edits.patch`) | 640.5 s (638.0 s async) | 41.7 to 16.9 |

The two modules then run beside each other, so the pair costs about
the slower module rather than the sum. Each test already has its own
`tmp_dir`, stubs on its own `PATH` and its own env; no test sets
global state. The edit is outside this change's tasks (proposal.md,
Non-Goals), and an agent may not make it (`test_integrity`).

MEASURED 2026-11-09, same Mac, load 4.1 to 4.3, `mix test
test/loop_host_mirrors_test.exs test/loop_host_accounts_test.exs`,
7 tests over `-c local` plays, runs alternated:

| `ANSIBLE_PIPELINING` | Wall, two runs |
|---|---|
| unset | 11.56 s, 11.70 s |
| `True` | 10.17 s, 10.87 s |

About 9 % off over a local connection. ControlPersist has no effect
there; a Molecule scenario, which goes over SSH, needs Docker and was
not measured.

Fixed waits found in the harness: `LagrangeHost.Molecule` waits for ssh with `Process.sleep(1000)` up to 30 times; the cohost `nodes.yml` retries 10 times at a 2 s delay; `backups-scenario.sh` sleeps 2 s twice around the recovery target and polls Garage at 0.5 s.

Selection today: the `ops` entry of `ops/tiers.exs` keys the backups drill over `roles/**`; `Ops.TierLanes.scenarios/1` returns `nil` for `host_loop_molecule_test.exs`, whose helper takes the scenario as a variable, so the file is keyed over the whole `fallback` and both of its scenarios rerun together.

The evidence note proposed narrowing the backups drill to `roles/backups`. The script also renders `databases/templates/cluster.conf.j2` (line 173 of `backups-scenario.sh`), so that narrowing would have missed a `databases` template fault. Decision 9 derives the inputs from the script instead.

Sources cited below: Google TAP (research.google/pubs/taming-google-scale-continuous-testing); Meta predictive test selection (arxiv.org/pdf/1810.05286); Ekstazi file-level regression test selection (Gligoric, PhD thesis; -32 % average and -54 % on long suites); STARTS (Legunsen et al., FSE'16); Microsoft Test Impact Analysis (learn.microsoft.com, test-impact-analysis), which runs every test when its analysis fails; PostgreSQL non-durable settings (postgresql.org/docs/current/non-durability.html); Bazel's `--flaky_test_attempts` and FLAKY status (bazel.build flag reference); DeFlaker (Bell et al., ICSE'18); Luo et al., FSE'14, flaky-test taxonomy; Elbaum et al., FSE'14, history-based prioritisation in continuous integration.

## Goals / Non-Goals

**Goals:**

- A scenario converges once per landing, and every check of it is a named
  test that reports on its own.
- The slow, repeated apt work happens once per package list, not per run.
- A check runs in the cheapest tier that catches its fault, and a move is
  proven, not argued.
- A heavy tier's time has a budget a regression crosses visibly.
- A bigger machine finishes the heavy tier sooner than a smaller one.

**Non-Goals:**

- Dropping a scenario, or running the heavy tier on fewer landings.
- Changing a role's behavior on a host.

For Decisions 8 to 18: Goals: a lower wall for a green prepush, a much earlier verdict for a red one, and the same catch rate. Every decision names the fault a shortcut could miss and what closes it.

The design adds no new gate, store or report format: it reuses the pass store, the tier registry, the timing record of `testing/FR-1093`, the flake event of `testing/FR-1083` and the keyless full run of `gates/FR-010`.

## Decisions

### 1. One session per scenario module

`LagrangeHost.Molecule.open/3` returns a session: the container, the ssh
port, the key and the scenario path. It does the work of `converge/5` up to
and including `molecule converge -s NAME` twice, with the second converge
graded for no change. `verify/3` runs `molecule verify -s NAME -- --tags
ID` for one check. `close/1` runs `docker rm -f -v`. A scenario module
calls `open/3` in `setup_all` through `LagrangeTestKit.Converged`
(`make-tests-fast-by-construction`, which owns the generic helper: the
turn, the teardown on exit and the per-check reporting), and each `test`
calls `verify/3`. `run/4` stays, built from the three, for `mix
host.rehearse` and for a caller that wants the whole sequence.

Each `verify.yml` task carries the tag of the scenario id it grades.
`ansible-playbook --tags` runs only the tagged tasks, so a check costs its
own tasks and an ssh round trip, not a converge.

The turn spans `open/3` to `close/1`. A check holds nothing extra. That is
the reason waits drop: a module asks for its turn once, and the 13 waits
of the log become, at most, one per module.

Considered: keeping `molecule test` and tagging only the report. Rejected,
because it still converges once per file and names no failing id until the
end of 12 minutes.

### 2. A second image stage, tagged by a digest

`Dockerfile.molecule` gains a stage `pkgs` after the current layer. It runs
`apt-get install` over the package list the roles declare. Each role declares its list in
`defaults/main.yml` under one key, and a generator step writes the union
into `priv/molecule/packages.list`, which the stage copies and installs
from. Task 2.1 first reads how the roles name their packages today; a
role that installs from an inline task list gets the key added. The image tag is
`lagrange-molecule-host:pkgs-<digest>`, the digest over the Dockerfile and
`packages.list`. `image/2` inspects the tag and builds
only when it is missing, under a turn, like the image build today.

A drift gate compares `packages.list` with the union of the roles' lists
and fails on a difference. It reads two files and starts no container.

A role's smoke scenario (`smoke: true`) starts from the first-stage tag,
the bare image, so its apt installs run for real. Every other scenario
starts from the baked tag, where those installs are already satisfied and
the role's tasks report no change. The role's install path stays tested
once per landing, by the smoke scenario.

Considered: caching apt `.deb` files in a Docker volume. Rejected, because
a volume carries state between runs and a stale cache hides a package that
the mirror dropped. A baked layer is keyed by its inputs and rebuilt when
they move.

### 3. Which checks move, and where

A check moves only if its outcome is decided by something other than the
running host. Two kinds qualify.

| Kind | Moves to | Example |
|---|---|---|
| A value a template renders from the scenario's vars | A render test over `mix host.scenarios render` (`spend-fewer-heavy-runs`, `testing/FR-1004`) | the cookie file's contents, a unit's `ExecStart` |
| The order and arguments of the calls `LagrangeHost.Molecule` makes | A fake-runner test (`opts[:runner]`) | key, image, container, port, ssh, collections, converge |

A check that needs a running systemd, a socket, a firewall rule or a
second converge stays in Docker. Task 3.1 lists every check of every
scenario with its kind before any move, and records the count of each kind
in this design. The list is what makes "keep one smoke scenario per role"
checkable: a smoke scenario is the role's converge plus the checks that
need the host.

### 4. The proof of a move is a replay

`moved_checks.tsv` has one row per moved check:

| Column | Meaning |
|---|---|
| `scenario` | the scenario the check left |
| `check` | its scenario id, such as `deployment/FR-206/S3` |
| `fault` | a unified diff under `priv/molecule/faults/`, applied to a copy of the roles tree |
| `caught_by` | `test/file.exs` and the test's name |

`LagrangeHost.MovedChecks` replays each row. It copies `priv/ansible` to a
scratch directory, applies the diff, points the lower-tier test at the
scratch tree through `LAGRANGE_ROLES_PATH` (the variable the converge
already takes) and requires the named test to fail. A test that stays
green means the check was moved without proof and the replay fails the row.

The same replay refuses a row whose test carries `integration_docker`,
and a gate step compares each scenario's check ids with the base's and
with the ledger. A check removed with no row fails.

A row prints as the `Fault-injection:` and `Caught-by:` lines
(`docs/agents/testing-evidence.md`), so the task that moves a check ticks
with the same pair its row holds, and `mix mutate --record` can write
either.

The replay is container-free and takes seconds per row, so it runs in the
default `ops` suite, not in the heavy tier.

Considered: running the real Docker check against the fault, to show the
Docker test would also have failed. Rejected, because it spends the
minutes this change removes. The rule is that the cheaper test catches the
fault, and the replay proves that alone.

### 5. A heavy tier's budget excludes the wait

The recorder (`Gatehouse.Tests.Recorder`) writes, for each heavy test, its
run time and the time it spent in `HeavyRun.turn/2` before starting. The
turn API returns the waited milliseconds to the caller, and
`LagrangeTestKit.Converged` puts them in the test's tags for the
recorder. The wall row counts run time only, so a lane that waited behind a
cohost scenario is not called slow, and a lane that ran fast but waited
long is visible in the report as waiting, not as speed.

The ceiling file and its ratchet are `make-tests-fast-by-construction`
(`time.ceiling`). This change adds the heavy tiers' wall rows and the rule
above. The first values come from task 5.1's measurement and are set
about a fifth over it.

### 6. Turn slots follow the machine

`turn/2` takes one of `n` loopback ports in a range of its own, starting
above the lane slots, and the first free one wins. `n` is
`min(div(vm_mem_gib, per_scenario_gib), div(vm_cpus, 2))`, at least one.
The Docker VM's memory and CPUs come from `docker info` (the same call
`DockerDisk` makes for free disk), cached for the run. The per-scenario
memory sits in the tier's registry entry (`ops/tiers.exs`,
`integration_docker`), where task 6.1's measurement puts it. With `n = 1`
the code path is `testing/FR-935`'s as it is today, including its print of
the holder.

MEASURED 2026-11-09, dev server (Docker VM 31.3 GiB, 16 CPUs), prepush
of 4b3eeca24, `docker stats` every ~60 s: peaks of 439 MiB
(`loop_host`), 389 MiB (`loop_host_adopt`), 256 MiB (`lagrange-test-pg`),
100 MiB (`cohost`), 96 MiB (`escrow`). `kernel_only` was not in that run's
affected set. The entry declares 2 GiB a scenario, over four times the
peak, since a 60 s sample can miss a short spike; the server then gets
`min(15, 8) = 8` turns.

The disk floor check runs on every turn. Two turns share one VM's disk,
and a build that would drop below the floor is refused before it starts.

Considered: one turn per scenario with no cap. Rejected, because a
`--privileged` systemd container with Postgres and an image build can use
several GiB, and the Docker VM's peak then becomes the sum of them, the
thing `testing/FR-935` exists to bound.

### 7. Land in an order that proves itself

Group 1 measures. Groups 2 to 4 change the harness first (session, image),
then move checks one scenario at a time, each with its replay row. Group 5
measures again and sets the budget rows. Group 6 raises the turn count.
Groups 7 to 16 cut the rest of the prepush wall (Decisions 8 to 18).
Group 17 measures again and lands. The order puts the measure before every landing task, and
no move waits on the turn change.

For Decisions 8 to 18, savings are per server prepush on the measured run, ESTIMATED until tasks 1.2 and 17.2 measure them. "Could miss" is the fault a shortcut could let through; "closed by" is what still catches it.

### 8. Key each test on its own scenario (`testing/FR-1120`)

`Ops.TierLanes.scenarios/1` learns one step: a call to a function defined in the same file, whose argument flows into the scenario name of `LagrangeHost.Molecule.run/4`, counts as a literal when called with a literal. Each test then gets its own key (closure plus `LagrangeHost.Molecule.inputs/2` for its scenario), and the lane runs only due tests by `file:line`. `LagrangeHost.Molecule.Reach` adds a scan of the scenario folder for paths into a roles directory (`roles/<name>/...`, including those built from `MOLECULE_PROJECT_DIRECTORY`), as the cohost `nodes.yml` does for `roles/platform/templates`. An `include_tasks`, `import_tasks`, `include_role` or path with a Jinja expression in the target already reaches every role for role names; it now does so for task files and paths too, and the plan prints the unresolved line.

- Saving: 157 s (`loop_host_adopt`) on a `loop_host`-only change; across role edits that reach one of two scenarios in a file, 150 to 400 s. Ekstazi reports -32 % on average for file-level selection.
- Could miss: a role read by a path the scan does not recognise, or by an Ansible lookup of a file outside the scenario.
- Closed by: an unresolved include or path keys over every role, as Microsoft TIA runs all tests when its analysis fails; files under no role are in every key (`testing/FR-1072/S3`); the keyless full run (`gates/FR-010`) contradicts any keyed pass a missed edge produced (`gates/FR-013`), and prints the key's inputs so the scan is fixed.
- Alternative rejected: one test file per scenario. It works today with no code, but it moves the burden to every author and the next shared helper reopens the gap.

### 9. Key a container drill over what it mounts and reads (`testing/FR-1121`)

A tagged test that runs `docker run` with `-v <repo path>:<target>` and builds from a repository Dockerfile is parsed the same way: the Dockerfile, each mounted file, and for a mounted roles tree the role files the mounted script names by a literal path (`render backups/...`, `/roles/backups/defaults/main.yml`, `databases/templates/cluster.conf.j2`). A path with a shell expansion in its role part keys over the whole mounted tree. The `ops` entry of `ops/tiers.exs` becomes `{:scenario, fallback}`-like for container tests, keeping today's `roles/**` as its fallback.

- Saving: about 147 s, plus its share of the 27 min turn queue, on every run whose role edits miss `backups` and `databases`.
- Could miss: a role file the script reads through a helper (`render_script` builds `backups/templates/product-${1#demo-}.j2`).
- Closed by: an expansion in the role path keys over the mounted tree; the `backups` role directory is in the key whenever any of its files is named, so a helper inside it is covered; the from-scratch run runs the drill (`testing/FR-1131/S2`).

### 10. One replay per play (`testing/FR-1122`)

The cohost converge replays `single`, `owner` and `guest`. `single-shop-tree` converges a different tree and is a check of its own, not a replay. A replay audit (`LagrangeHost.MovedChecks`, Decision 4 above) lists replays per play; dropping `single-demo-tree-again` and `owner-again` needs a moved-check row each, whose fault patch adds an always-changed task to that play and must be caught by `guest-again` (which runs the owner's roles too) or by a render test. A row that nothing catches keeps its replay. Dropped replays run in the from-scratch run.

- Saving: 2 of 7 nested converges, about 280 s of cohost's 998 s (each nested converge about 140 s, ESTIMATED as the mean).
- Could miss: a task that is idempotent under `guest` but not under `owner` or `single` (a `when:` branch only one play takes).
- Closed by: the moved-check row must prove the kept replay or a lower tier catches an injected non-idempotent task in that play (`testing/FR-1092`); the from-scratch run (`testing/FR-1131`) replays every play.

### 11. Stop waiting heavy work at the first failure and say so at once (`testing/FR-1123`)

`testing/FR-1073` stops new lanes inside one step. The gate runner holds one run-wide "failed" flag, set by any blocking lane or step. While it is set, `Gatehouse.HeavyRun.turn/2` returns `:cancelled` to a waiter instead of a turn, and the tier lane marks that scenario not run. The failure line is written to stdout and appended to the run's record (the ledger row the server loop reads) as the lane ends, with step, lane, file and first failing test, so `lagrange-prepush` and the loop see red within seconds.

- Saving: on a red run, the verdict arrives when the first failing lane ends instead of after the turn queue drains: about 1000 to 2000 s per red run on the measured mix, and about 45 % of server runs are red. Elbaum et al. (FSE'14) report most of the gain of prioritisation comes from reaching the first failure sooner.
- Could miss: nothing in the verdict, which is red either way. A second, independent fault in a cancelled scenario is found one round later.
- Closed by: cancelled scenarios are named and record no pass, so the next run selects them; `GATEHOUSE_KEEP_GOING=1` runs everything when a full list of failures is worth the wait.
- After a red of the prepush cheap stage the flag does not apply: `testing/FR-1308` of `stop-a-prepush-at-its-first-cheap-red` owns the stop of unit lanes and running steps, and a keep-going run still starts none (SCR-003).

### 12. Per-package edges for the suites (`testing/FR-1124`)

`affected` needs every build writer today (`stage_needs/2`, `testing/FR-1115`) because `boundary.packages` compiles into the same `packages/<p>/_build/test` the lanes read. `boundary.packages` already compiles packages side by side; it now publishes "package P done" as each finishes, and a lane for package P starts once `compile` and the writers' work on P and its in-repo path dependencies are done. Two processes never compile the same build at once, which is what the whole-step edge protected.

- Saving: most of the 226 s late start, on the critical path (ESTIMATED 150 to 200 s; the remaining wait is the slowest package the first lanes need).
- Could miss: a lane reading a dependency's build that is still being written (a race, seen as a spurious compile error or a stale beam).
- Closed by: the edge covers path dependencies; a lane whose package graph cannot be read waits for the whole step, as today; the scenario test runs a dependent package against a slow fake writer.

### 13. Skip a static step on a passed input hash (`testing/FR-1125`)

Both steps get the pass store's existing key form (`testing/FR-003`) over a project's inputs. For `sobelow`: its files outside `test/`, `deps/`, `_build/`, the step's config (`.sobelow-skips.tsv`, the step's `.gatehouse.exs` entry) and the tool version from `mix.lock`, since Sobelow scans only the project's own source. For `boundary.packages`: the same, `mix.lock`, `.boundary.exs` and the files of in-repo path dependencies the project compiles against at runtime (Boundary checks calls into them). A path dependency declared `only: [:dev, :test]` with `runtime: false` enters only through the files the project's `mix.exs` evaluates from it (for example `deps/gatehouse/priv/mix/gate_slot.exs`) and the files of its modules the project's `lib` names, so a gatehouse `lib` change no longer reruns 25 projects (SCR-002). A project whose dependency declarations cannot be read is run. `gates/FR-006` already plans sobelow by changed paths at precommit; this adds the prepush skip.

- Saving: `boundary.packages` 43 to 373 s and `sobelow` 75 to 524 s, mostly skipped on a run touching one to three packages (ESTIMATED 70 to 85 % of each). Sobelow runs beside the suites, so its saving is machine time; boundary's is on the critical path.
- Could miss: an input outside the hash (an environment variable a project reads at compile time, a config file outside the project).
- Closed by: a project with an input the step cannot hash (a path dependency outside the repository, an umbrella) is run; `mix prepush --all` and the keyless full run ignore the skip; a failure or finding never records a pass, as `testing/FR-003` and `testing/FR-924` require.

### 14. Readiness, not sleeps (`testing/FR-1126`)

The Molecule ssh wait polls with a growing pause (25 ms doubling to 1 s) up to its 30 s deadline, the same shape as `LagrangeTestKit.Within.until/2` (`testing/FR-1099`), which `lagrange_host` cannot call from `lib`. `nodes.yml` keeps its `until:` and swaps the constant delay for a short one with a deadline. In `backups-scenario.sh`, the two `sleep 2` that separate the recovery target from the two commits become a loop on `SELECT clock_timestamp() > <ts>` with 10 ms pauses, and the Garage poll keeps its check with a growing pause. A scan over the harness files (allowlist with reasons) keeps new fixed waits out.

- Saving: 10 to 20 s per full Docker run (mostly the 4 s of `sleep 2` and partial seconds of each ssh and node wait). Small; its main gain is that a busy machine waits longer instead of failing at a fixed count.
- Could miss: a readiness check that tests the wrong state passes early and the next step fails as a flake.
- Closed by: each check reads the exact state the next step needs (ssh `true`, the node's name in `epmd -names`, the bucket created, the clock past the commit); `testing/FR-1128` records any flake it causes.

### 15. Stage times in the timing record (`testing/FR-1127`)

`LagrangeHost.Molecule` already runs each Molecule stage as its own command; it writes a row per stage (start, end, scenario, stage) next to the waited time `testing/FR-1093` records. `backups-scenario.sh` prints `stage <name> start|end <epoch ms>` lines, which the drill test turns into rows.

- Saving: none directly. It turns the next speed work into a measurement: it is how Decision 10's 140 s per nested converge and Decision 17's converge saving get measured.
- Could miss: nothing; recording never changes an outcome.

### 16. Classify, then retry once (`testing/FR-1128`)

Today `retry_failures/6` in `Gatehouse.Tests.Lanes` retries up to 10 failed tests of any lane. For a heavy tier the retry reads the lane log first: a signature from a short list (registry or pull errors, `connection reset`, `Temporary failure in name resolution` outside the test's own output, `Conflict. The container name`, `port is already allocated`) allows one retry; an `environment` failure ends as `testing/FR-1059` says (a full disk is not retried: the disk floor of `testing/FR-945` decides); anything else is a code failure and is not retried. A pass on retry writes a `flake` event (`testing/FR-1083`) and records no pass, so the next gate runs the file again. This follows Bazel's FLAKY status and DeFlaker: a pass after a fail is evidence, not a pass. Google reports about 16 % of its tests show some flakiness, so the retry stays, but only where the cause is outside the code.

- Saving: an infrastructure failure costs one scenario retry (150 to 1000 s) instead of a whole rerun of the gate (about 2577 s); a code failure no longer spends a retry before going red.
- Could miss: a code fault whose output happens to hold an infrastructure signature, retried and passing.
- Closed by: a pass on retry is never a pass in the store, and two flake events in 28 days make the test flaky in the ledger (`testing/FR-1085`).

### 17. Ansible connection reuse and facts (`testing/FR-1129`)

`LagrangeHost.Molecule.run/4` sets `ANSIBLE_PIPELINING=True` and `ANSIBLE_SSH_ARGS` with `ControlMaster=auto`, `ControlPersist=<scenario life>` and a control path in the scenario's ephemeral directory, in the environment every nested `ansible-playbook` inherits (the cohost `step.yml` passes its own `environment:` on top). Facts: `ANSIBLE_CACHE_PLUGIN=jsonfile` with its directory in the ephemeral directory and `gathering: smart`, so nested runs read the first run's facts; the cache dies with the scenario. The preflight (`testing/FR-1074`) gets a check that a play with `gather_facts: false` reads no `ansible_facts` key or `ansible_<fact>` variable.

- Saving: ESTIMATED 15 to 30 % of converge time, 300 to 600 s of the 2230 s serial Docker sum; pipelining removes the per-task file transfer round trips, and persistent connections remove a handshake per task. Measured by Decision 15 before and after.
- Could miss: a fault that shows only without pipelining (a `become_user` to an unprivileged account needing a readable temp file, a `requiretty` sudoers line) or only with fresh facts (a fact a converge changes, read from the cache by a later nested run).
- Closed by: the from-scratch run uses the production host converge's own settings and no fact cache (`testing/FR-1131`), so a pass that holds only with the fast settings is contradicted by the next full run; a play that reads facts a converge changes sets `gather_facts: true`, which refreshes the cache.

### 18. Non-durable scratch clusters, one durability drill (`testing/FR-1130`)

PostgreSQL documents `fsync=off`, `synchronous_commit=off` and `full_page_writes=off` on a memory file system as safe when losing the data on an OS crash is acceptable, which it is for a scratch restore target. `Dockerfile.backups` runs `pg_createcluster` with the options the `databases` role passes, rendered from the role's defaults at build time; the image tag is a digest of the Dockerfile and those options, as `testing/FR-1090` does for apt. The drill's restore into `/var/tmp/pitr` stays on disk with the role's rendered settings and checks them with `SHOW` and the committed marker row; the other restore targets move to `tmpfs`.

- Saving: ESTIMATED 40 to 70 s of the drill's 147 s (two cluster creations and the writes of the restores).
- Could miss: a fault in the role's durability settings (a rendered `fsync` or `full_page_writes` the drill no longer runs with), or a cluster the role creates with options the image's cluster lacks (locale, checksums, WAL segment size).
- Closed by: the durability drill runs with the role's settings in every run; the image's cluster options come from the role and change the tag; the from-scratch run creates every cluster at run time (`testing/FR-1131/S2`).

## Reuse record

| Candidate | Use |
|---|---|
| `LagrangeHost.Molecule.run/4`, `converge/5` and its steps | adopted; `open/3`, `verify/3` and `close/1` are its steps split, and `run/4` is built from them |
| `LagrangeHost.Molecule` `opts[:runner]` | adopted for the fake-runner tests |
| `LagrangeTestKit.Converged` in `make-tests-fast-by-construction` | adopted as the helper; this change does not build a second one |
| `LagrangeHost.Molecule.reaches/3` in `spend-fewer-heavy-runs` | adopted for the scenario-to-role map when listing checks |
| `role_render` and `mix host.scenarios render` in `spend-fewer-heavy-runs` | adopted as the render tier a check moves to |
| `testing/FR-1072` in `speed-up-the-dev-loop` | not changed; it decides when a scenario is due, this change decides what it costs |
| `Gatehouse.HeavyRun.turn/2` and `DockerDisk` | adopted; the turn takes a count and keeps its disk check |
| `Gatehouse.Tests.Speed` and `test.ceiling`'s `wall` row (`testing/FR-014`) | adopted as the model; the heavy tiers' rows sit in `time.ceiling` |
| `Gatehouse.Tests.Recorder` timing report | adopted; it gains the waited time |
| `Gatehouse.Bookkeeping` `# change:` rule | adopted for a raised row |
| `docs/agents/testing-evidence.md` pair grammar | adopted as the ledger row's text |
| `mix mutate --record` | adopted as an optional writer of the pair |
| `LagrangeHost.Molecule.scenarios/2` | adopted to enumerate scenarios for the smoke gate |
| `Ops.Tiers.entries/0` | adopted as the home of the per-scenario memory |
| `Ops.TierLanes.scenarios/1`, `LagrangeHost.Molecule.inputs/2` and `Reach` | Reused; Decision 8 adds one call level and the path scan. |
| `ops/tiers.exs` `inputs:` and `{:scenario, fallback}` | Reused; Decision 9 adds the container-mount form beside it. |
| `LagrangeHost.MovedChecks` and `moved_checks.tsv` (Decision 4) | Reused for Decision 10's replay rows. |
| `testing/FR-1073` stop and `GATEHOUSE_KEEP_GOING` | Reused; Decision 11 extends the stop to other steps and the turn queue. |
| `Gatehouse.HeavyRun.turn/2` | Reused; Decision 11 adds a cancelled answer for waiters. |
| `stage_needs/2` in `ops/lib/gates.ex` | Narrowed by Decision 12 for the suites step. |
| The pass store and its key (`testing/FR-003`) | Reused for Decision 13. |
| `gates/FR-006` changed-project sobelow planning | Kept for precommit; Decision 13 adds the prepush skip. |
| `LagrangeTestKit.Within.until/2` (`testing/FR-1099`) | Not callable from `lagrange_host` `lib`; Decision 14 copies its pause shape, not its code. |
| `testing/FR-1093` timing record | Reused for Decision 15's stage rows. |
| `retry_failures/6`, the flake event (`testing/FR-1083`) and the environment outcome (`testing/FR-1059`) | Reused by Decision 16; only the retry gate is new. |
| `LagrangeHost.Proxy` (sets `ANSIBLE_SSH_COMMON_ARGS` and a control path dir) | Pattern reused for Decision 17's env. |
| Mitogen | Not adopted now; a later toggle. |
| The baked-image digest tag (`testing/FR-1090`) | Reused for Decision 18's image tag. |
| The keyless full run (`gates/FR-010`) and its from-scratch form (`testing/FR-1131`) in `block-the-next-landing-on-a-red-full-run` | Reused as the catch-rate guard of Decisions 8 to 18; not built here. |
| `key-tests-over-the-lock-rows-they-reach` | Unrelated to these inputs; its lock-row keys stay in Decision 13's hash through `mix.lock`. |

## Risks / Trade-offs

- **A baked image hides a missing package in a role.** A non-smoke scenario
  starts with the package already present, so a role that forgets to
  install it passes there. The role's smoke scenario starts bare and fails.
  That is why every role keeps one, and why the smoke gate fails a role
  without one.
- **A shared container lets one check disturb the next.** Checks run in a
  fixed order, each only reads, and a check that changes state is not
  tagged separately. The scenario's own verify tasks already assume one
  host. A check that must mutate stays in the converge or in a scenario of
  its own.
- **The replay proves one fault, not every fault.** It shows that the
  cheaper test catches the injected fault the Docker check was written
  for, which is the equivalence the rule asks. A second fault the Docker
  check would have caught is covered only if the move names it in a second
  row. Task 3.1 states one row per distinct assertion in the moved check.
- **More turns raise the Docker VM's peak.** The count is capped by memory
  and CPU, defaults to one on a small VM, and keeps the disk floor.
- **Balancing the heavy tier by tags changes the report.** A module of
  eleven checks reports eleven results, so the test count of the lane
  rises while its time falls. The docs table is regenerated.
- [The evidence's own narrowing was wrong for the backups drill] → Decision 9 derives inputs from the script, and its scenario S2 pins the `databases` template.
- [A keyed pass is wrong until the next full run] → the full run removes the pass and reports it; the next gate reruns the file (`gates/FR-013/S1`).
- [Fail-fast hides a second fault for one round] → cancelled work is named and unrecorded; `GATEHOUSE_KEEP_GOING=1`.
- [The fast Ansible settings diverge from production] → the from-scratch run uses production's; a contradiction names the setting.
- [Dependency order] → Decision 10 needs the moved-check machinery of Decision 4, and the from-scratch run is `block-the-next-landing-on-a-red-full-run`'s; tasks name the order.

## Enforcement

The rules are enforced by these, each a test that starts no container:

- `testing/FR-1089`: `packages/lagrange_host/test/molecule_converged_test.exs`
  over a fake runner that counts calls.
- `testing/FR-1090`: `molecule_image_test.exs` over a fake `docker` and two
  fixture roles trees.
- `testing/FR-1091`: `molecule_smoke_gate_test.exs` over fixture trees.
- `testing/FR-1092`: `moved_checks_test.exs`, which replays every row of the
  real ledger as well as fixture rows, so a real regression of a lower test
  fails the default `ops`-level run.
- `testing/FR-1093` and `testing/FR-1094`: tests under
  `packages/gatehouse/test/gatehouse/` over fake lanes and a fake
  `docker info`.

Each requirement's scenarios run in the test files `proposed/contract.yaml` names, through fakes (`docker`, `ssh`, `ansible-playbook`, fixture packages and scripts), so none needs a real Docker except `testing/FR-1130`, graded by the backups drill itself. The no-fixed-wait scan (`testing/FR-1126/S3`) and the facts check (`testing/FR-1129/S2`) run in precommit and the tier preflight. The catch-rate guard is `testing/FR-1131` in `block-the-next-landing-on-a-red-full-run`, through the contradicted-pass rule of `gates/FR-013`.

## Migration Plan

Every piece lands behind its own task and is reversible by reverting it: the keys fall back to today's wider keys, the replays come back by deleting their rows, the Ansible env is one map. No store format changes: per-test keys and project hashes are new rows in the existing pass store.

## Open Questions

None blocking. Noted for the orchestrator:

- The per-scenario memory (Decision 6) is a measurement. Task 6.1 sets it
  from `docker stats` of one cohost run, and the count of turns follows.
- The wall-row values are measured in task 5.1 on a quiet machine. A row set
  from a loaded run would be too loose, and the task says to read the load
  average and wait for it to drop.
- The exact signature list of Decision 16 is filled from the server logs of the last 30 days in task 14.1; it can grow without changing the requirement.
