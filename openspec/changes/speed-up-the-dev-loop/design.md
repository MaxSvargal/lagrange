## Context

See proposal.md for the motivation. This section records the measured baseline and the code it comes from.

**Baseline.** The landing of `0ade5fcc` (`land-131554.log`) took about 92 minutes.

| Phase | Measured |
|---|---|
| Static steps | 25 printed as passed earlier on this tree (`gatehouse/gates.ex:621`, `:449`) |
| `packages compile alone` | 100.5 s, the starter product inside it |
| `affected` step | 5516.8 s |
| Selection | `1020 of 1020 test files selected` |
| Plain and machine-global lanes | predicted about 230 s in sum; done by about 1806 to 1866 s at one unit of budget |
| Tier lanes | docker-host 9 tests, browser 2, ops 15, gateway_wire 4 |
| docker-host tier | alone from about 1866 s to 5260 s; the run ended about 5450 s |

**Why every file was selected.** The prepush suite step runs `test.affected --gate` with no `--since` (`ops/lib/gates.ex:74` to `:84`), so it selects each file whose key has no recorded pass (`affected.ex:235` to `:246`, `closure.ex:253` to `:259`). Every key is a digest over the closure, and every closure holds the globals (`closure.ex:180` to `:184`, `:199` to `:205`; `.gatehouse.exs` `tests: [globals:]`). `931fcb4a` moved `mix.lock` through the ex_sandbox bump `6583c863` and landed through a path that ran no suite step: its log holds static steps and `test.quarantine` only, and the store holds no pass from that hour. No key of the next tree had a pass.

**Why the host tier runs every time.** Four test helpers never attach the recorder, which the kit attaches only for its own users (`lagrange_test_kit.ex:571` to `:572`).

| Helper | Line |
|---|---|
| `packages/lagrange_host/test/test_helper.exs` | 1, `ExUnit.start(exclude: [:integration_docker])` |
| `ops/test/test_helper.exs` | 2, after `Mix.shell(Mix.Shell.Process)` |
| `packages/gatehouse/test/test_helper.exs` | 7, `ExUnit.start(` |
| `packages/gatehouse_openspec/test/test_helper.exs` | 2, `ExUnit.start()` |

Their 178 test files never record. A tier lane's store, `lagrange-test-tiers/<tag>` (`ops/lib/lanes.ex:339` to `:360`), holds only browser keys, so `due_tiers/0` (`lanes.ex:288`) returns the host and ops lanes on every landing.

**Why recording alone would be unsound.** A closure follows a string literal only to a regular file (`closure.ex:472` to `:499`). `host_cohost_molecule_test.exs` names a scenario, not its roles, and `backups_container_test.exs:46` mounts `packages/lagrange_host/priv/ansible/roles` through an interpolated string. No role file is in either key.

**The second baseline.** One `mix prepush` run on 2026-11-06 took 37 minutes.

| Phase | Measured |
|---|---|
| `affected` step | 26.6 min, mostly the Docker and Molecule tiers |
| `canary` step | 9.6 min, after `affected`, one step after the other |
| Load average with agents' runs beside it | up to 87 |
| Axonn's product and platform partitions side by side | about 20 test processes |
| `land.sh` ops-partition preflight | caught 10 of 13 `affected` failures |

**How a tier pass is keyed today.** A tier lane's store is `lagrange-test-tiers/<tag>` beside the pass store (`ops/lib/lanes.ex:378`). `due_tier/4` keys each tagged file over its closure with the tier's `inputs:` globs for its directory added to `globals` (`lanes.ex:352`, `:371` to `:374`). When every key holds a pass it prints `<lane>: N tagged files, every one recorded passing` and runs nothing (`lanes.ex:357`). The tier lane sets `GATEHOUSE_TEST_PASSES` for `mix test.tiers` as well as for the gate (`lanes.ex:270`, `:361`), so a lane worktree's tier run already records into the shared store. The key is the obstacle. Every Molecule file of `lagrange_host` keys over all of `priv/ansible/**`, so a role edit anywhere reselects every scenario.

**How the canary runs today.** `canary` is the last step of `mix prepush` (`ops/lib/gates.ex:105` to `:116`). `Ops.Canary.report/2` returns `:warned` for a failed product and `:error` only for a product the canary file marks `blocking: true` (`ops/lib/canary.ex:68` to `:103`). No product is blocking (`ops/canary.exs`). The pre-push hook reads the recorded prepush pass and runs no suite (`.githooks/pre-push`).

**How lanes start today.** `Gatehouse.Tests.Lanes` starts lanes longest first, serial lanes first (`lanes.ex:778`, `:809`). Each lane takes a slot from a per-run server, `:gatehouse_lane_slots` (`lanes.ex:548`). The slot count is the run's own `Gatehouse.Budget.plan/2` (`lanes.ex:653` to `:662`), so two runners on one machine each count the same idle cores. `Gatehouse.HeavyRun` locks heavy runs on loopback port 47047 and lets light runs through (`heavy_run.ex:1` to `:60`). The recorder notes a failed file and records nothing for it (`recorder.ex:60`, `:136` to `:157`).

**How often the tiers would be due.** Over the 168 first-parent landings on `main` from 2026-10-29 to 2026-11-05, a landing touched `packages/lagrange_host/`, or a global, or the lane and tier files, 54 times. That is an upper bound from `git diff --name-only`, not a closure computation. Today the host tier runs on all 168.

## Goals / Non-Goals

**Goals:**

- A file whose inputs did not change since it passed is not run again, in a plain lane or a tier lane.
- A change that can change a test's outcome reselects that test, including through the lane setup and the helper.
- A Molecule scenario that passed in a lane is not run again at landing when the merge leaves its inputs unchanged.
- A push does not wait for a step that cannot block it.
- A heavy run has the machine to itself, and the machine never runs more test processes than it has cores.
- A red run says so in minutes.

**Non-Goals:**

- A faster heavy run. Molecule, the gateway build and the browser image stay as they are.
- Preempting a light run already running.

## Decisions

### 1. The helpers attach the recorder, and a lane checks that they did

Each of the four helpers calls `Gatehouse.Tests.Recorder.attach()` before `ExUnit.start/1`, as the kit does. After a lane exits 0, `Gatehouse.Tests.Lanes` reads the run file the lane was given and fails the lane when none of its files' keys holds a pass or a skip, naming `<app>/test/test_helper.exs`.

The check is the enforcement mechanism. A helper added later without the recorder fails its first green lane, and nobody has to remember the rule.

Considered: the lane passes `--formatter Gatehouse.Tests.Recorder` itself. Rejected, because the lane cannot tell whether the helper already attaches the recorder, which would give two recorders writing one run. It also crashes a product app whose test path lacks Gatehouse.

### 2. A tier's inputs sit in `ops/tiers.exs`, keyed per lane directory

Each entry with a `{:gate, dirs}` lane gets `inputs:`, a map from each of its dirs to a list of globs, or `:all`. `due_tier/3` builds its keys from the graph with that directory's globs added to `globals`, and hands the same graph to `Affected.selection/3`. The recorder then records under the key the next plan computes. Only the tier store sees the wider key, so the plain lanes keep theirs.

| Tier | Lane directory | `inputs:` |
|---|---|---|
| `integration_docker` | `packages/lagrange_host` | `packages/lagrange_host/priv/ansible/**`, `packages/lagrange_host/priv/molecule/**`, `packages/lagrange_host/priv/bin/**`, `services.env` |
| `integration_docker` | `packages/lagrange_browser` | `packages/lagrange_browser/priv/**` |
| `integration_docker` | `ops` | `packages/lagrange_host/priv/ansible/roles/**`, `packages/lagrange_host/priv/molecule/**` |
| `gateway_wire` | `packages/lagrange_hosting` | `ops/baselines/gateway_wire.tsv` |

`services.env` is there because `pg_upgrade_scenario_test.exs` reads it through `Path.join(@framework, "services.env")`, a bare name the closure does not follow. Every other glob was checked against the paths the tier's tests read or mount.

`Ops.TierLanes.gate/1` raises when an entry with a gate lane lacks `inputs:` for one of its dirs, naming the tag. That raise is the enforcement mechanism. The registry already feeds the docs table (`testing/FR-031`), so the key is declared once.

Considered: following directory literals in the closure. Rejected, because the mounts are interpolated strings that a static scan cannot resolve, and a tier's inputs are a fact about the tier, not about one file.

### 3. The triggers are closure entries, not a separate rule

`.gatehouse.exs` `tests: [globals:]` gains `ops/lib/lanes.ex`, `ops/lib/tier_lanes.ex` and `ops/tiers.exs`. The evaluated `tests:` keyword joins every key as one pseudo-entry hashed from its term, so an edit elsewhere in `.gatehouse.exs` moves nothing. Each app's `test/test_helper.exs` is scanned like a source, and `closure_in/2` reaches from it as well as from the test. A test kit module the helper calls then reselects that app's tests and no other app's.

The test kit is not a blanket global. Sixteen of 24 package helpers reference `LagrangeTestKit`, and the reference rule reaches exactly those.

Not triggers:

- `ops/lib/gates.ex`, which lists steps and does not change a test's outcome.
- Gatehouse's selection code. A change to how a closure is computed changes the keys of every closure it touches, so those files are selected again.

Over the same 168 landings, 15 touched today's globals and 18 touch the new set. 27 also touch `lagrange_test_kit.ex`, which reselects the apps whose helpers call it.

### 4. The template build path is seeded like a package's test build

After `lane/template-race`, the template compiles under `_build/template`. `Ops.Lanes.prepare/2` already seeds each package's `_build/test` by copy-on-write clone (`ops/lib/lanes.ex:48` to `:89`). It gains the template build path of `packages/lagrange_kernel` as one more target, seeded from that package's `_build/test` under the same rules. Mix's own stale check recompiles a clone whose lock entry moved, so a seeded dependency never runs stale.

Measured on 2026-11-05 at b9cb1481 plus this change's first three groups, which leave `lagrange_kernel`'s build untouched, with no `_build/template`: `MIX_ENV=test MIX_BUILD_PATH=_build/template mix compile` in `packages/lagrange_kernel`, the compile the template build starts with, took 133 seconds and compiled 68 Hex dependencies, at a machine load near 40 with another product's prepush running. The group stands.

Considered: pointing the template at `_build/test` again. Rejected, because sharing it is the race `7148b927` fixed.

### 5. The lane budget is measured before anything changes

`Gatehouse.Budget` planned one unit under load, and the plain lanes ran one at a time. A task measures one package's lanes at `GATEHOUSE_TEST_LANES=1` and `2` beside a prepush and records the decision here. No requirement moves until the numbers show a saving.

The measurement was dropped on 2026-11-10 (task 5.1): `mix prepush` moved to the loop host, so a lane no longer shares the Mac with a prepush. The budget stays as it is.

### 6. The canary runs after the push lands

The `canary` step of `mix prepush` keeps only the products `ops/canary.exs` marks `blocking: true`. With none, it prints `canary: no blocking product, the rest run after the push` and passes. A blocking product must stay in the push, since a run after it cannot refuse it.

`.githooks/pre-push` starts `mix lagrange.canary --after-push SHA` detached when it pushes a trunk head, after `mix gatehouse.passed` succeeds. The run polls `git ls-remote origin refs/heads/main` until it answers `SHA`, for at most ten minutes. A push that never lands ends it with `canary: SHA did not land, nothing run`. A landed push takes a heavy-run hold (`testing/FR-935`) and runs the non-blocking products as today, under the stamp `inputs:` uses (`testing/FR-923`). It writes `tmp/canary/<sha>.log` and a ledger row for `canary` at `SHA`.

The next `mix prepush` in any worktree prints the last landed head's canary line before its first step, `warned` in yellow. A failure is then read by whoever pushes next, not only by a log nobody opens.

The hook is the enforcement mechanism. It is the one place that sees every trunk push, and it already reads the recorded pass.

Considered: running the canary from `land.sh`. Rejected, because the script lives outside this repository and a manual push would skip it. Considered: running it before the push in the background and not waiting. Rejected, because it then builds a head that may never land.

### 7. A Molecule file keys over its scenario's inputs

This builds on Decision 2, not beside it. The store, the key function and the `every one recorded passing` path stay. Only the globs a Molecule file adds to its key change.

An `inputs:` directory entry may be `{:scenario, fallback}`. For each tagged file, `due_tier/4` reads the scenario the file names in its `LagrangeHost.Molecule.run(_, _, "name")` call. `LagrangeHost.Molecule.inputs/2` returns that scenario's files.

| Input | Source |
|---|---|
| `priv/ansible/molecule/<name>/**` | the scenario folder |
| each role directory `reaches/3` returns | `roles:`, `include_role`, `import_role`, `meta/main.yml` dependencies |
| Ansible files under no role | `group_vars`, `library`, `filter_plugins`, the playbooks |
| `priv/molecule/Dockerfile.molecule`, `priv/bin/**`, `ops/ansible/tools.pin`, `services.env` | the harness the scenario runs in |

A file that names no scenario, or names one by a non-literal, keys over `fallback`, today's globs. `pg_upgrade_scenario_test.exs` and `backups_container_test.exs` are such files.

`reaches/3` is `spend-fewer-heavy-runs` Decision 2. This group starts once it lands. A role added to `converge.yml` by `include_role` only is reached, since `reaches/3` follows it.

A lane runs `mix test.tiers`, which records under the same key (`lanes.ex:270`). The landing's gate computes the merged tree's key. The scenario runs again only when the merge moved one of its inputs or its closure.

Considered: keying per scenario in a new store. Rejected, because one Molecule file runs one scenario today and the per-file store already answers the question.

### 8. The guard holds light runs while a heavy run is in

Superseded: the archived `let-light-gate-runs-pass-a-heavy-run` deleted `yield/1` and `GATEHOUSE_HEAVY_YIELD`, and a light run no longer waits (`testing/FR-935/S19`, SCR-002). The text below records what tasks 8.1 and 8.2 built.

`Gatehouse.HeavyRun.yield/1` returns at once inside a heavy run, by the token `hold/2` sets. Otherwise, while the machine port is held, it waits, printing the holder's label, pid and directory once a minute, as a heavy waiter does (`testing/FR-935/S2`). It never takes the port. Two light runs never wait on each other.

`Gatehouse.Tests.Recorder.attach/0` calls it before it attaches. Every suite calls `attach/0`, the kit for products and the four helpers since `testing/FR-1040`, whose green-lane check is then the enforcement mechanism for the hold too. The gate runner calls it before each step of a gate that is not itself heavy, so a `mix precommit` stops between steps. `GATEHOUSE_HEAVY_YIELD=0` skips the wait.

A suite that has started runs to its end: after its wait, `attach/0` sets `GATEHOUSE_HEAVY_YIELD=0` in its own process, so a gate a test runs, and any child it starts, does not stop midway for a heavy run that began later and push the test past its timeout. The product kit waits at the top of `LagrangeTestKit.start/1`, before it creates the database, and attaches the recorder whether or not a run file is set, so a plain `mix test` of a product waits too. `yield/1` probes the port with a connect, not a listen, so it never holds the port for a moment a heavy run asks for it.

A light run that waits does not hold back the heavy run that follows, since it takes nothing. Two heavy runs back to back can keep a light run waiting through both. That is the intent.

Considered: lowering a light run's priority with `nice`. Rejected, because the load came from memory and Docker VM pressure as much as from CPU.

### 9. One machine cap on test processes

A lane takes a machine slot before it starts and gives it back when it ends. The slots are loopback ports beside the heavy-run ports, one per CPU (`System.schedulers_online/0`), so the kernel frees a dead lane's slot as it frees the heavy-run lock. A lane takes the first free port, and waits when none is free. Every runner on the machine, Lagrange's and each product's through its pin, takes from the same ports.

The per-run budget of `testing/FR-901` still sizes a run's units and cases. The machine cap bounds the sum across runs. `GATEHOUSE_MACHINE_SLOTS` pins the count.

A lane's process gets `GATEHOUSE_MACHINE_SLOT` naming its port, and a runner started under it takes no slot: the runner's own tests start lane runs inside a lane, and with every slot held they would wait on the lane that runs them.

The gain is unmeasured. Task 9.2, which would have measured Axonn's two partitions side by side on one Mac, was dropped on 2026-11-10: heavy runs moved to the loop host.

Considered: one machine-wide budget server. Rejected, because a server outlives its owner, and ports do not.

### 10. Risk first, and stop at the first failure

The store gains a failure record. When a file fails, the recorder writes `<prefix>-failed/<digest of its path>`. A pass of the same path removes it. The record is by path, not by key, because a fix changes the key. The tier stores get the same record.

The planner ranks each selected file.

| Rank | Files |
|---|---|
| 0 | a failure record exists for the path |
| 1 | the file or a module it references directly is in the change |
| 2 to n | the reference distance to the nearest changed file, by `Closure.affected_in/3`'s graph |
| last | in no path to a changed file, selected through a global or a missing pass |

The change is `Gatehouse.ChangedFiles.list/1` against the merge base of `HEAD` and `origin/main`. An empty change ranks every file last but rank 0.

Lanes are built per rank and started in rank order, longest first within a rank. A gate tier lane splits into one lane per rank it holds, so a Molecule scenario that failed last time takes the first turn. Tier lanes start after every plain lane of a lower rank. The Docker tiers keep their place behind the plain lanes when nothing ranks them early.

As built, each selection writes its ranks into its run file, so the runner orders a gate tier lane from the run file alone and no table changes. Lanes ask for their slots in list order. The lanes one base lane splits into by rank share its directory, partition and arguments, and each starts only after the one before it has finished: two `mix test` runs on one test database, each with its machine-global files, would collide. The cost is one more `mix test` start per extra rank in a directory.

Before a tier's first lane, its `preflight:` in `ops/tiers.exs` runs. It lists mix commands and test globs that need no container.

| Tier | `preflight:` |
|---|---|
| `integration_docker` (`lagrange_host`, `ops`) | the playbook's `--syntax-check`, `mix host.scenarios render` once `testing/FR-1004` lands, `test/*render*_test.exs` |
| `integration_docker` (`lagrange_browser`) | none |
| `gateway_wire` | none |

As built, the lane table's `prepare/2` runs the preflight, after the shared build and before any lane of the step starts, so a preflight failure fails the whole step at once. The playbook's syntax check is the one in `test/host_declaration_test.exs`, run with the render tests. `mix host.scenarios render` joins the list when `testing/FR-1004` lands.

A preflight failure fails the tier's step and starts no container. A blocking step that has a failed lane starts no other lane. Lanes already running finish and record their passes. The step lists the lanes it did not start. `GATEHOUSE_KEEP_GOING=1` starts them all, for a full failure list.

`ops/consumer_guards.exs` lists each guard a canary product runs over its Lagrange dependency, with the platform check that finds the same thing in Lagrange's own gate. A test fails when a row's check names no gate step and no test file. The first row is Axonn's `service_pin` test, mirrored by the services.env pin check `lane/ho-int` is adding. When the background canary reports a product test failing that reads `deps/lagrange` and has no row, it names that test as an unmirrored guard.

The rank table, the `preflight:` key and the registry test are the enforcement mechanisms. Nobody has to remember an order.

Considered: running only the changed package's tests first, as `land.sh` does. Rejected, because the reference distance generalizes it and also puts other packages' direct dependents early. Considered: killing running lanes at the first failure. Rejected, because their passes would be lost and the next run would redo them.

### Reuse record

| Candidate | Use |
|---|---|
| `Gatehouse.Tests.Recorder.attach/0` | adopted for the four helpers |
| `Gatehouse.Tests.Store.passed?/2`, `skipped?/2` | adopted for the green-lane check |
| `Gatehouse.Tests.Closure.keys_in/3` and its `globals` | adopted; the tier inputs ride on `globals` |
| `Gatehouse.Tests.Closure.keys_in/3`'s `keep` filter | not adopted; it narrows a key, and a tier key must widen |
| `Ops.Tiers.entries/0` and `Ops.TierLanes.gate/1` | adopted as the home and the check of `inputs:` |
| `Ops.Lanes.seed_builds/2` | adopted for the template build path |
| `LagrangeTestKit.Database.mix_build/3` | not changed; the seed runs before it |
| `LagrangeHost.Molecule.reaches/3` in `spend-fewer-heavy-runs` | adopted for a scenario's role inputs; this change does not build a second map |
| `Ops.Lanes.due_tier/4`, the tier store and its `every one recorded passing` path | adopted; Decision 7 changes only the globs |
| `Ops.Canary.report/2`, `blocking:` and `stamp/1` | adopted; the background run calls them |
| `.githooks/pre-push` | adopted as the place that starts the canary |
| `Gatehouse.HeavyRun.hold/2`, its token and its port lock | adopted for the hold and for the machine slots |
| `Gatehouse.Budget.plan/2` | kept for a run's units; the machine cap sits above it |
| `Gatehouse.Tests.Recorder` failed-file notes | adopted for the failure record |
| `Gatehouse.ChangedFiles.list/1` and `Closure.affected_in/3` | adopted for the change and the reference distance |
| `Affected.longest_first/2` | kept as the order within a rank |
| `spend-fewer-heavy-runs` `role_render` (`testing/FR-1004`) | adopted as a preflight command once it lands |
| `land.sh` ops-partition preflight | not adopted; it lives outside the repository, and ranks 1 and 2 cover it |
| `stop-a-push-that-breaks-a-product` (`lane/rp-land`, not on `origin/main`) | not adopted; its package-removal refusal reads the products' `mix.exs` and stays in the push |
| `mix lagrange.doctor` | not adopted; it checks the release, not the workstation, so the Spotlight item is cut |

## Risks / Trade-offs

- [A tier's `inputs:` misses a path its tests read] → The tier passes on a stale key. `inputs: :all` is the fallback for a tier nobody has mapped, and Decision 2's raise blocks a tier with no entry at all.
- [The test kit main module changes often] → Up to 27 of 168 landings rerun most apps, against 15 today. That is the price of the helper rule, and a narrower test kit module split would bring it down.
- [Gatehouse's own suite records its scratch projects] → Child `mix test` runs inherit `GATEHOUSE_TEST_PASSES`. Their files are not in the run's keys and record no pass, but their durations land in the store. Task 2.3 checks this.
- [The first landing after this change] → Every new key misses, so it runs everything once. The landings after it narrow.
- [A canary failure lands unseen] → The product learns after the push, not before. The next prepush prints the result, and a product that must not break turns `blocking: true`.
- [Two landings back to back] → The second prepush waits for the first's background canary, as it waited for the canary inside the first prepush today.
- [`reaches/3` misses an include] → A scenario passes on a stale key. A file whose scenario cannot be read keys over the fallback globs, and `inputs: :all` stays available.
- [The machine cap slows a lone run] → A run alone on the machine rarely plans more lanes than it has CPUs, so the cap binds when runs overlap. `GATEHOUSE_MACHINE_SLOTS` raises it.
- [Stopping at the first failure hides the second] → A red run reports fewer failures. Each rerun ranks the failures first, and `GATEHOUSE_KEEP_GOING=1` runs everything.

## Migration Plan

Land the groups in task order. The tier inputs land before the helpers record, so a recorded tier pass is never under a key that misses its roles. Rolling back a group restores today's behaviour, where those files run on every landing.

Of the new groups, the canary lands first, since it saves the most for the least code. The Molecule group waits for `reaches/3`. The hold lands before the machine cap, so the cap is measured on a machine where light runs already wait. The failure record lands before the rank order that reads it. Rolling back the canary group puts the step back in the push.

## Open Questions

- Why the `931fcb4a` landing ran no suite step. The landing script is outside this repository, and the answer changes when the cost is paid, not whether it is paid.
- The 400 s first template build was given, not seen in `land-131554.log`. Task 4.1 measures it on `lane/template-race` before the seed lands.
- The gain of the hold and of the machine cap. The 87 load and the 20 processes are observed, and the wall time they cost is not. Tasks 8.3 and 9.2 were dropped on 2026-11-10: the hold is gone and heavy runs moved to the loop host.
- How many minutes risk-first saves to the first failure. The baseline is one run, and task 10.6 reads the next red landings.
