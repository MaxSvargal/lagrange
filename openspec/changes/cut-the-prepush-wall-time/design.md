## Context

See proposal.md, Why. The figures below come from the server's log `~/loops/logs/prepush-fef32648.log` and the pass store `/srv/git/lagrange.passes`, read on 2026-11-09.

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

The evidence note proposed narrowing the backups drill to `roles/backups`. The script also renders `databases/templates/cluster.conf.j2` (line 173 of `backups-scenario.sh`), so that narrowing would have missed a `databases` template fault. Decision 2 derives the inputs from the script instead.

Sources cited below: Google TAP (research.google/pubs/taming-google-scale-continuous-testing); Meta predictive test selection (arxiv.org/pdf/1810.05286); Ekstazi file-level regression test selection (Gligoric, PhD thesis; -32 % average and -54 % on long suites); STARTS (Legunsen et al., FSE'16); Microsoft Test Impact Analysis (learn.microsoft.com, test-impact-analysis), which runs every test when its analysis fails; PostgreSQL non-durable settings (postgresql.org/docs/current/non-durability.html); Bazel's `--flaky_test_attempts` and FLAKY status (bazel.build flag reference); DeFlaker (Bell et al., ICSE'18); Luo et al., FSE'14, flaky-test taxonomy; Elbaum et al., FSE'14, history-based prioritisation in continuous integration.

## Goals / Non-Goals

Goals: a lower wall for a green prepush, a much earlier verdict for a red one, and the same catch rate. Every decision names the fault a shortcut could miss and what closes it.

Non-Goals: see proposal.md. The design adds no new gate, store or report format: it reuses the pass store, the tier registry, the timing record of `testing/FR-1093`, the flake event of `testing/FR-1083` and the periodic full run of `gates/FR-005`.

## Decisions

Savings are per server prepush on the measured run, ESTIMATED until tasks 1.1 and 13.1 measure them. "Could miss" is the fault a shortcut could let through; "closed by" is what still catches it.

### D1. Key each test on its own scenario (`testing/FR-1120`)

`Ops.TierLanes.scenarios/1` learns one step: a call to a function defined in the same file, whose argument flows into the scenario name of `LagrangeHost.Molecule.run/4`, counts as a literal when called with a literal. Each test then gets its own key (closure plus `LagrangeHost.Molecule.inputs/2` for its scenario), and the lane runs only due tests by `file:line`. `LagrangeHost.Molecule.Reach` adds a scan of the scenario folder for paths into a roles directory (`roles/<name>/...`, including those built from `MOLECULE_PROJECT_DIRECTORY`), as the cohost `nodes.yml` does for `roles/platform/templates`. An `include_tasks`, `import_tasks`, `include_role` or path with a Jinja expression in the target already reaches every role for role names; it now does so for task files and paths too, and the plan prints the unresolved line.

- Saving: 157 s (`loop_host_adopt`) on a `loop_host`-only change; across role edits that reach one of two scenarios in a file, 150 to 400 s. Ekstazi reports -32 % on average for file-level selection.
- Could miss: a role read by a path the scan does not recognise, or by an Ansible lookup of a file outside the scenario.
- Closed by: an unresolved include or path keys over every role, as Microsoft TIA runs all tests when its analysis fails; files under no role are in every key (`testing/FR-1072/S3`); the periodic full run (`gates/FR-005`) contradicts any keyed pass a missed edge produced, and prints the key's inputs so the scan is fixed.
- Alternative rejected: one test file per scenario. It works today with no code, but it moves the burden to every author and the next shared helper reopens the gap.

### D2. Key a container drill over what it mounts and reads (`testing/FR-1121`)

A tagged test that runs `docker run` with `-v <repo path>:<target>` and builds from a repository Dockerfile is parsed the same way: the Dockerfile, each mounted file, and for a mounted roles tree the role files the mounted script names by a literal path (`render backups/...`, `/roles/backups/defaults/main.yml`, `databases/templates/cluster.conf.j2`). A path with a shell expansion in its role part keys over the whole mounted tree. The `ops` entry of `ops/tiers.exs` becomes `{:scenario, fallback}`-like for container tests, keeping today's `roles/**` as its fallback.

- Saving: about 147 s, plus its share of the 27 min turn queue, on every run whose role edits miss `backups` and `databases`.
- Could miss: a role file the script reads through a helper (`render_script` builds `backups/templates/product-${1#demo-}.j2`).
- Closed by: an expansion in the role path keys over the mounted tree; the `backups` role directory is in the key whenever any of its files is named, so a helper inside it is covered; the from-scratch run runs the drill (`testing/FR-1131/S2`).

### D3. One replay per play (`testing/FR-1122`)

The cohost converge replays `single`, `owner` and `guest`. `single-shop-tree` converges a different tree and is a check of its own, not a replay. A replay audit (`LagrangeHost.MovedChecks` from `slim-the-docker-tier`) lists replays per play; dropping `single-demo-tree-again` and `owner-again` needs a moved-check row each, whose fault patch adds an always-changed task to that play and must be caught by `guest-again` (which runs the owner's roles too) or by a render test. A row that nothing catches keeps its replay. Dropped replays run in the from-scratch run.

- Saving: 2 of 7 nested converges, about 280 s of cohost's 998 s (each nested converge about 140 s, ESTIMATED as the mean).
- Could miss: a task that is idempotent under `guest` but not under `owner` or `single` (a `when:` branch only one play takes).
- Closed by: the moved-check row must prove the kept replay or a lower tier catches an injected non-idempotent task in that play (`testing/FR-1092`); the daily from-scratch run replays every play.

### D4. Stop waiting heavy work at the first failure and say so at once (`testing/FR-1123`)

`testing/FR-1073` stops new lanes inside one step. The gate runner holds one run-wide "failed" flag, set by any blocking lane or step. While it is set, `Gatehouse.HeavyRun.turn/2` returns `:cancelled` to a waiter instead of a turn, and the tier lane marks that scenario not run. The failure line is written to stdout and appended to the run's record (the ledger row the server loop reads) as the lane ends, with step, lane, file and first failing test, so `lagrange-prepush` and the loop see red within seconds.

- Saving: on a red run, the verdict arrives when the first failing lane ends instead of after the turn queue drains: about 1000 to 2000 s per red run on the measured mix, and about 45 % of server runs are red. Elbaum et al. (FSE'14) report most of the gain of prioritisation comes from reaching the first failure sooner.
- Could miss: nothing in the verdict, which is red either way. A second, independent fault in a cancelled scenario is found one round later.
- Closed by: cancelled scenarios are named and record no pass, so the next run selects them; `GATEHOUSE_KEEP_GOING=1` runs everything when a full list of failures is worth the wait.

### D5. Per-package edges for the suites (`testing/FR-1124`)

`affected` needs every build writer today (`stage_needs/2`, `testing/FR-1115`) because `boundary.packages` compiles into the same `packages/<p>/_build/test` the lanes read. `boundary.packages` already compiles packages side by side; it now publishes "package P done" as each finishes, and a lane for package P starts once `compile` and the writers' work on P and its in-repo path dependencies are done. Two processes never compile the same build at once, which is what the whole-step edge protected.

- Saving: most of the 226 s late start, on the critical path (ESTIMATED 150 to 200 s; the remaining wait is the slowest package the first lanes need).
- Could miss: a lane reading a dependency's build that is still being written (a race, seen as a spurious compile error or a stale beam).
- Closed by: the edge covers path dependencies; a lane whose package graph cannot be read waits for the whole step, as today; the scenario test runs a dependent package against a slow fake writer.

### D6. Skip a static step on a passed input hash (`testing/FR-1125`)

Both steps get the pass store's existing key form (`testing/FR-003`) over a project's inputs: its files outside `test/`, `deps/`, `_build/`, `mix.lock`, the files of in-repo path dependencies (Boundary checks calls into them), the step's config (`.boundary.exs`, `.sobelow-skips.tsv`, the step's `.gatehouse.exs` entry) and the tool version from `mix.lock`. `gates/FR-006` already plans sobelow by changed paths at precommit; this adds the prepush skip.

- Saving: `boundary.packages` 43 to 373 s and `sobelow` 75 to 524 s, mostly skipped on a run touching one to three packages (ESTIMATED 70 to 85 % of each). Sobelow runs beside the suites, so its saving is machine time; boundary's is on the critical path.
- Could miss: an input outside the hash (an environment variable a project reads at compile time, a config file outside the project).
- Closed by: a project with an input the step cannot hash (a path dependency outside the repository, an umbrella) is run; `mix prepush --all` and the periodic full run ignore the skip; a failure or finding never records a pass, as `testing/FR-003` and `testing/FR-924` require.

### D7. Readiness, not sleeps (`testing/FR-1126`)

The Molecule ssh wait polls with a growing pause (25 ms doubling to 1 s) up to its 30 s deadline, the same shape as `LagrangeTestKit.Within.until/2` (`testing/FR-1099`), which `lagrange_host` cannot call from `lib`. `nodes.yml` keeps its `until:` and swaps the constant delay for a short one with a deadline. In `backups-scenario.sh`, the two `sleep 2` that separate the recovery target from the two commits become a loop on `SELECT clock_timestamp() > <ts>` with 10 ms pauses, and the Garage poll keeps its check with a growing pause. A scan over the harness files (allowlist with reasons) keeps new fixed waits out.

- Saving: 10 to 20 s per full Docker run (mostly the 4 s of `sleep 2` and partial seconds of each ssh and node wait). Small; its main gain is that a busy machine waits longer instead of failing at a fixed count.
- Could miss: a readiness check that tests the wrong state passes early and the next step fails as a flake.
- Closed by: each check reads the exact state the next step needs (ssh `true`, the node's name in `epmd -names`, the bucket created, the clock past the commit); `testing/FR-1128` records any flake it causes.

### D8. Stage times in the timing record (`testing/FR-1127`)

`LagrangeHost.Molecule` already runs each Molecule stage as its own command; it writes a row per stage (start, end, scenario, stage) next to the waited time `testing/FR-1093` records. `backups-scenario.sh` prints `stage <name> start|end <epoch ms>` lines, which the drill test turns into rows.

- Saving: none directly. It turns the next speed work into a measurement: it is how D3's 140 s per nested converge and D10's converge saving get measured.
- Could miss: nothing; recording never changes an outcome.

### D9. Classify, then retry once (`testing/FR-1128`)

Today `retry_failures/6` in `Gatehouse.Tests.Lanes` retries up to 10 failed tests of any lane. For a heavy tier the retry reads the lane log first: a signature from a short list (registry or pull errors, `connection reset`, `Temporary failure in name resolution` outside the test's own output, `Conflict. The container name`, `port is already allocated`) allows one retry; an `environment` failure ends as `testing/FR-1059` says (a full disk is not retried: the disk floor of `testing/FR-945` decides); anything else is a code failure and is not retried. A pass on retry writes a `flake` event (`testing/FR-1083`) and records no pass, so the next gate runs the file again. This follows Bazel's FLAKY status and DeFlaker: a pass after a fail is evidence, not a pass. Google reports about 16 % of its tests show some flakiness, so the retry stays, but only where the cause is outside the code.

- Saving: an infrastructure failure costs one scenario retry (150 to 1000 s) instead of a whole rerun of the gate (about 2577 s); a code failure no longer spends a retry before going red.
- Could miss: a code fault whose output happens to hold an infrastructure signature, retried and passing.
- Closed by: a pass on retry is never a pass in the store, and two flake events in 28 days make the test flaky in the ledger (`testing/FR-1085`).

### D10. Ansible connection reuse and facts (`testing/FR-1129`)

`LagrangeHost.Molecule.run/4` sets `ANSIBLE_PIPELINING=True` and `ANSIBLE_SSH_ARGS` with `ControlMaster=auto`, `ControlPersist=<scenario life>` and a control path in the scenario's ephemeral directory, in the environment every nested `ansible-playbook` inherits (the cohost `step.yml` passes its own `environment:` on top). Facts: `ANSIBLE_CACHE_PLUGIN=jsonfile` with its directory in the ephemeral directory and `gathering: smart`, so nested runs read the first run's facts; the cache dies with the scenario. The preflight (`testing/FR-1074`) gets a check that a play with `gather_facts: false` reads no `ansible_facts` key or `ansible_<fact>` variable.

- Saving: ESTIMATED 15 to 30 % of converge time, 300 to 600 s of the 2230 s serial Docker sum; pipelining removes the per-task file transfer round trips, and persistent connections remove a handshake per task. Measured by D8 before and after.
- Could miss: a fault that shows only without pipelining (a `become_user` to an unprivileged account needing a readable temp file, a `requiretty` sudoers line) or only with fresh facts (a fact a converge changes, read from the cache by a later nested run).
- Closed by: the from-scratch run uses the production host converge's own settings and no fact cache (`testing/FR-1131`), so a pass that holds only with the fast settings is contradicted within a day; a play that reads facts a converge changes sets `gather_facts: true`, which refreshes the cache.

### D11. Non-durable scratch clusters, one durability drill (`testing/FR-1130`)

PostgreSQL documents `fsync=off`, `synchronous_commit=off` and `full_page_writes=off` on a memory file system as safe when losing the data on an OS crash is acceptable, which it is for a scratch restore target. `Dockerfile.backups` runs `pg_createcluster` with the options the `databases` role passes, rendered from the role's defaults at build time; the image tag is a digest of the Dockerfile and those options, as `testing/FR-1090` does for apt. The drill's restore into `/var/tmp/pitr` stays on disk with the role's rendered settings and checks them with `SHOW` and the committed marker row; the other restore targets move to `tmpfs`.

- Saving: ESTIMATED 40 to 70 s of the drill's 147 s (two cluster creations and the writes of the restores).
- Could miss: a fault in the role's durability settings (a rendered `fsync` or `full_page_writes` the drill no longer runs with), or a cluster the role creates with options the image's cluster lacks (locale, checksums, WAL segment size).
- Closed by: the durability drill runs with the role's settings in every run; the image's cluster options come from the role and change the tag; the from-scratch run creates every cluster at run time (`testing/FR-1131/S2`).

### D12. The periodic full run runs from scratch (`testing/FR-1131`)

`gates/FR-005` already runs every Molecule file once a day or every 10 heads, ignoring passes, and reports contradicted passes. This change widens it to every `integration_docker` file (the container drills) and runs it with every shortcut of this change and `slim-the-docker-tier` off: `docker build --no-cache` on the bare stage, clusters created at run time, no fact cache, the host converge's SSH settings, and the replays D3 moved out. It is the single place where every snapshot this design adds meets the real thing, so it is the one gate on the reliability of D1, D2, D3, D10 and D11.

- Saving: none; it costs one full Docker pass a day (about 2230 s serial, less with `testing/FR-1094` turns) on the loop host, off the push path.

## Reuse record

| Candidate | Verdict |
|---|---|
| `Ops.TierLanes.scenarios/1`, `LagrangeHost.Molecule.inputs/2` and `Reach` | Reused; D1 adds one call level and the path scan. |
| `ops/tiers.exs` `inputs:` and `{:scenario, fallback}` | Reused; D2 adds the container-mount form beside it. |
| `LagrangeHost.MovedChecks` and `moved_checks.tsv` (`slim-the-docker-tier`) | Reused for D3's replay rows. |
| `testing/FR-1073` stop and `GATEHOUSE_KEEP_GOING` | Reused; D4 extends the stop to other steps and the turn queue. |
| `Gatehouse.HeavyRun.turn/2` | Reused; D4 adds a cancelled answer for waiters. |
| `stage_needs/2` in `ops/lib/gates.ex` | Narrowed by D5 for the suites step. |
| The pass store and its key (`testing/FR-003`) | Reused for D6. |
| `gates/FR-006` changed-project sobelow planning | Kept for precommit; D6 adds the prepush skip. |
| `LagrangeTestKit.Within.until/2` (`testing/FR-1099`) | Not callable from `lagrange_host` `lib`; D7 copies its pause shape, not its code. |
| `testing/FR-1093` timing record | Reused for D8's stage rows. |
| `retry_failures/6`, the flake event (`testing/FR-1083`) and the environment outcome (`testing/FR-1059`) | Reused by D9; only the retry gate is new. |
| `LagrangeHost.Proxy` (sets `ANSIBLE_SSH_COMMON_ARGS` and a control path dir) | Pattern reused for D10's env. |
| Mitogen | Not adopted now; a later toggle. |
| The baked-image digest tag (`testing/FR-1090`) | Reused for D11's image tag. |
| `gates/FR-005` periodic full run | Reused and widened by D12, not duplicated. |
| `key-tests-over-the-lock-rows-they-reach` | Unrelated to these inputs; its lock-row keys stay in D6's hash through `mix.lock`. |

## Enforcement

Each requirement's scenarios run in the test files `proposed/contract.yaml` names, through fakes (`docker`, `ssh`, `ansible-playbook`, fixture packages and scripts), so none needs a real Docker except `testing/FR-1130`, graded by the backups drill itself. The no-fixed-wait scan (`testing/FR-1126/S3`) and the facts check (`testing/FR-1129/S2`) run in precommit and the tier preflight. The catch-rate guard is `testing/FR-1131`, through `gates/FR-005`'s contradicted-pass report.

## Risks / Trade-offs

- [The evidence's own narrowing was wrong for the backups drill] → D2 derives inputs from the script, and its scenario S2 pins the `databases` template.
- [A keyed pass is wrong for up to a day] → the full run removes the pass and reports it; the next gate reruns the file (`gates/FR-005/S2`).
- [Fail-fast hides a second fault for one round] → cancelled work is named and unrecorded; `GATEHOUSE_KEEP_GOING=1`.
- [The fast Ansible settings diverge from production] → the from-scratch run uses production's; a contradiction names the setting.
- [Dependency order] → D3 needs `slim-the-docker-tier`'s moved-check machinery, D12 needs `gates/FR-005`; tasks name the order.

## Migration Plan

Every piece lands behind its own task and is reversible by reverting it: the keys fall back to today's wider keys, the replays come back by deleting their rows, the Ansible env is one map. No store format changes: per-test keys and project hashes are new rows in the existing pass store.

## Open Questions

- The exact signature list of D9 is filled from the server logs of the last 30 days in task 9.1; it can grow without changing the requirement.
