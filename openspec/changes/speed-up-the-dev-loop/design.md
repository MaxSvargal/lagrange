## Context

See proposal.md for the motivation. This section records the measured baseline and the code it comes from.

**Baseline.** The landing of `0ade5fcc` (`land-131554.log`) took about 92 minutes.

| Phase | Measured |
|---|---|
| Static steps | 25 printed as passed earlier on this tree (`gatehouse/gates.ex:276`, `:449`) |
| `packages compile alone` | 100.5 s, the starter product inside it |
| `affected` step | 5516.8 s |
| Selection | `1020 of 1020 test files selected` |
| Plain and machine-global lanes | predicted about 230 s in sum; done by about 1806 to 1866 s at one unit of budget |
| Tier lanes | docker-host 9 tests, browser 2, ops 15, gateway_wire 4 |
| docker-host tier | alone from about 1866 s to 5260 s; the run ended about 5450 s |

**Why every file was selected.** The prepush suite step runs `test.affected --gate` with no `--since` (`ops/lib/gates.ex:74` to `:84`), so it selects each file whose key has no recorded pass (`affected.ex:235` to `:246`, `closure.ex:240` to `:246`). Every key is a digest over the closure, and every closure holds the globals (`closure.ex:167` to `:171`, `:199` to `:205`; `.gatehouse.exs` `tests: [globals:]`). `931fcb4a` moved `mix.lock` through the ex_sandbox bump `6583c863` and landed through a path that ran no suite step: its log holds static steps and `test.quarantine` only, and the store holds no pass from that hour. No key of the next tree had a pass.

**Why the host tier runs every time.** Four test helpers never attach the recorder, which the kit attaches only for its own users (`lagrange_test_kit.ex:531` to `:532`).

| Helper | Line |
|---|---|
| `packages/lagrange_host/test/test_helper.exs` | 1, `ExUnit.start(exclude: [:integration_docker])` |
| `ops/test/test_helper.exs` | 2, after `Mix.shell(Mix.Shell.Process)` |
| `packages/gatehouse/test/test_helper.exs` | 7, `ExUnit.start(` |
| `packages/gatehouse_openspec/test/test_helper.exs` | 2, `ExUnit.start()` |

Their 178 test files never record. A tier lane's store, `lagrange-test-tiers/<tag>` (`ops/lib/lanes.ex:305` to `:326`), holds only browser keys, so `due_tiers/0` (`lanes.ex:288`) returns the host and ops lanes on every landing.

**Why recording alone would be unsound.** A closure follows a string literal only to a regular file (`closure.ex:443` to `:470`). `host_cohost_molecule_test.exs` names a scenario, not its roles, and `backups_container_test.exs:46` mounts `packages/lagrange_host/priv/ansible/roles` through an interpolated string. No role file is in either key.

**How often the tiers would be due.** Over the 168 first-parent landings on `main` from 2026-10-29 to 2026-11-05, a landing touched `packages/lagrange_host/`, or a global, or the lane and tier files, 54 times. That is an upper bound from `git diff --name-only`, not a closure computation. Today the host tier runs on all 168.

## Goals / Non-Goals

**Goals:**

- A file whose inputs did not change since it passed is not run again, in a plain lane or a tier lane.
- A change that can change a test's outcome reselects that test, including through the lane setup and the helper.

**Non-Goals:**

- A faster heavy run. Molecule, the gateway build and the browser image stay as they are.
- Per-scenario keys. A Molecule test file keys over every input its tier lists for its directory.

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

After `lane/template-race`, the template compiles under `_build/template`. `Ops.Lanes.prepare/2` already seeds each package's `_build/test` by copy-on-write clone (`ops/lib/lanes.ex:47` to `:88`). It gains the template build path of `packages/lagrange_kernel` as one more target, seeded from that package's `_build/test` under the same rules. Mix's own stale check recompiles a clone whose lock entry moved, so a seeded dependency never runs stale.

Measured on 2026-11-05 at b9cb1481 plus this change's first three groups, which leave `lagrange_kernel`'s build untouched, with no `_build/template`: `MIX_ENV=test MIX_BUILD_PATH=_build/template mix compile` in `packages/lagrange_kernel`, the compile the template build starts with, took 133 seconds and compiled 68 Hex dependencies, at a machine load near 40 with another product's prepush running. The group stands.

Considered: pointing the template at `_build/test` again. Rejected, because sharing it is the race `7148b927` fixed.

### 5. The lane budget is measured before anything changes

`Gatehouse.Budget` planned one unit under load, and the plain lanes ran one at a time. A task measures one package's lanes at `GATEHOUSE_TEST_LANES=1` and `2` beside a prepush and records the decision here. No requirement moves until the numbers show a saving.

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
| `LagrangeHost.Molecule` scenario map in `spend-fewer-heavy-runs` | not adopted; per-scenario keys are a follow-up |
| `mix lagrange.doctor` | not adopted; it checks the release, not the workstation, so the Spotlight item is cut |

## Risks / Trade-offs

- [A tier's `inputs:` misses a path its tests read] → The tier passes on a stale key. `inputs: :all` is the fallback for a tier nobody has mapped, and Decision 2's raise blocks a tier with no entry at all.
- [The test kit main module changes often] → Up to 27 of 168 landings rerun most apps, against 15 today. That is the price of the helper rule, and a narrower test kit module split would bring it down.
- [Gatehouse's own suite records its scratch projects] → Child `mix test` runs inherit `GATEHOUSE_TEST_PASSES`. Their files are not in the run's keys and record no pass, but their durations land in the store. Task 2.3 checks this.
- [The first landing after this change] → Every new key misses, so it runs everything once. The landings after it narrow.

## Migration Plan

Land the groups in task order. The tier inputs land before the helpers record, so a recorded tier pass is never under a key that misses its roles. Rolling back a group restores today's behaviour, where those files run on every landing.

## Open Questions

- Why the `931fcb4a` landing ran no suite step. The landing script is outside this repository, and the answer changes when the cost is paid, not whether it is paid.
- The 400 s first template build was given, not seen in `land-131554.log`. Task 4.1 measures it on `lane/template-race` before the seed lands.
