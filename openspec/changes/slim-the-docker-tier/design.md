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
Group 7 lands. The order puts the measure before every landing task, and
no move waits on the turn change.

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

## Open Questions

None blocking. Noted for the orchestrator:

- The per-scenario memory (Decision 6) is a measurement. Task 6.1 sets it
  from `docker stats` of one cohost run, and the count of turns follows.
- The wall-row values are measured in task 5.1 on a quiet machine. A row set
  from a loaded run would be too loose, and the task says to read the load
  average and wait for it to drop.
