## Why

The landing of `0ade5fcc` took about 92 minutes. It selected 1020 of 1020 test files, and the Docker host tier ran alone for about 57 of those minutes. Most of that work had passed on an earlier landing with the same inputs, and the gate reran it because a pass was never recorded or a recorded pass was never trusted.

- The prepush suite step selects by the pass store, not by a diff (`ops/lib/gates.ex:82`, `affected.ex:235`). Every key holds `mix.lock` (`closure.ex:167`). The `mix.lock` bump in `931fcb4a` landed through a path that ran no suite step, so no key of the next tree had a pass and the next landing ran all 1020 files.
- Four test helpers never attach the recorder: `packages/lagrange_host`, `ops`, `packages/gatehouse` and `packages/gatehouse_openspec`. Their 178 files and the `integration_docker` tier lanes of `lagrange_host` and `ops` are due on every landing whatever changed.
- A tier lane's key misses the role and scenario directories its container tests mount, because a closure follows a string path only to a regular file. So recording those passes today would let a role edit skip the Molecule run.

A later run of `mix prepush` (one run, 2026-11-06) took 37 minutes. The `affected` step took 26.6 of them, mostly the Docker and Molecule tiers. The canary then ran for 9.6 minutes after it, one step after the other.

- The canary builds Axonn and Reelsberry at the new head and runs their precommit. It warns and never blocks, yet the push waits for it.
- A Molecule tier file keys over every file under `priv/ansible/**`. Any role edit from any lane makes every scenario due again at landing, even one a lane already ran green.
- The heavy-run guard serializes heavy runs only. Agents' tests and precommits ran beside a heavy run and drove the load average to 87.
- Each lane runner sizes its lanes from the idle CPU it sees at start. Axonn's product and platform partitions run side by side, about 20 test processes, so two runners each count the same idle cores.
- A failure surfaces when its lane comes up, often near minute 25. The store records passes and not failures, so the planner cannot put last run's failures first. `land.sh`'s ops-partition preflight caught 10 of 13 `affected` failures before the slow tiers started.

## What Changes

The items are ordered by the time they save on a landing whose inputs did not change.

- **Every suite records its passes** (about 3400 s on each landing where the host tier's inputs did not change). The four helpers attach the recorder. A lane that runs green and records no file fails, naming its helper.
- **A tier lane declares its inputs** (the soundness side of the item above). Each gate tier entry in `ops/tiers.exs` lists the files outside the Elixir closure that its tests read, and those files join the key of each tagged file. A role edit makes the host tier due, and a docs edit does not. A gate tier with no `inputs:` fails the gate.
- **The full-run triggers are stated.** The globals stay as they are, and the lane table, the tier registry and the `tests:` settings of `.gatehouse.exs` join them. The modules an app's `test_helper.exs` references, the test kit among them, join the closure of every test in that app.
- **The template build reuses the package's compiled dependencies** (the first template build, given as about 400 s). Once `_build/template` exists, its hex dependency builds are cloned from `_build/test` when both were compiled from the same `mix.lock`.
- **The lane budget is measured, then decided.** A task measures the heavy-run turns at units 1 and 2 under the prepush load and records a decision. No requirement changes unless the measurement shows a saving.
- **The canary leaves the push** (about 600 s on every push). After a push to `main` lands, the pre-push hook starts the canary in the background. It reports in its own ledger row and log, and the next `mix prepush` prints the last landed head's canary result. A product the canary file marks `blocking: true` still runs before the push. No product is blocking today.
- **A Molecule scenario runs once.** A Molecule tier file keys over the inputs of the scenario it names. These are its scenario folder, the roles its converge reaches, and the Ansible files under no role. A landing reuses a lane's recorded pass when the merge leaves those inputs unchanged.
- **Light runs wait for a heavy run** (unmeasured). A `mix test` or `mix precommit` that starts while a heavy run holds the guard waits until it frees, printing the holder. The heavy run's own children do not wait.
- **Test processes are capped at the core count across the machine** (unmeasured). A lane takes one of as many machine slots as the CPU has before it starts, so concurrent runners share one cap. A task measures the gain.
- **Likely failures run first** (time to first failure, from about 25 minutes toward a few). The store records each file's last failure. The planner runs last run's failures first, then files near the change, then the rest. Each heavy tier runs a cheap static preflight first. A blocking step starts no new lane after its first failure. A guard a product runs over its Lagrange dependency gets a platform-side check, so leaving the push costs no early warning.

Cut, because no saving could be shown:

- A per-partition result cache. The per-file pass store is that cache, and a relanding after a failure already selected 191 files, not 1020.
- A Spotlight check in `mix lagrange.doctor`. That task runs the release's boot checks (`lagrange.doctor.ex:5`), and no doctor in the repository checks the workstation.

- **Measured slow spots to cut** (added 2026-11-08). `affected` took 2243 s, MEASURED 2026-11-07. Axonn's `version_agent_prompts_test.exs` took 1339 s, MEASURED 2026-11-08. An agent's precommit has a cost nobody has measured. Tasks 12.1 to 12.3 measure each and cut the largest.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: which suites record their passes, what a tier lane's key covers, which files reselect every test, how the template build compiles, when the canary runs, what a light run waits for, how many test processes a machine runs, and in what order a gate runs its tests.

## Impact

- `ops/tiers.exs` (an `inputs:` key) and `ops/lib/lanes.ex` (`due_tier/3` keys over it).
- `Gatehouse.Tests.Closure` (inputs and helper references in a key), `Gatehouse.Tests.Lanes` (a green lane that recorded nothing), and `.gatehouse.exs` `tests: [globals:]`.
- The test helpers of `lagrange_host`, `ops`, `gatehouse` and `gatehouse_openspec`.
- `Lagrange.Platform.Release.Template` or `LagrangeTestKit.Database.mix_build/3`, after `lane/template-race` lands.
- `ops/lib/gates.ex` (the canary step keeps blocking products only), `Ops.Canary` (a background run after the push) and `.githooks/pre-push` (starts it).
- `LagrangeHost.Molecule` (a scenario's inputs, over `reaches/3` from `spend-fewer-heavy-runs`) and `Ops.Lanes.due_tier/4`.
- `Gatehouse.HeavyRun` (a hold light runs honor, and machine slots), `Gatehouse.Tests.Recorder` (calls the hold, records failures), `Gatehouse.Tests.Lanes` (slots, rank order, stop at first failure) and `Gatehouse.Tests.Store` (a failure record).
- `ops/tiers.exs` (a `preflight:` key) and a new `ops/consumer_guards.exs`.

## Non-Goals

- GitHub CI, Hex publishing, or skipping a blocking prepush step. A green gate still runs every blocking step and every due test. The canary moves after the push because it never blocked.
- Narrowing a `mix.lock` change to the dependencies it moved. A lock change still reruns every test.
- Making Molecule, the gateway build or the browser image faster. The savings come from running them less often and later in a red run.
- Pausing a light run that is already running. A light run checks the hold when it starts and between precommit steps.
- Writing the services.env pin check. `lane/ho-int` adds it, and this change lists it as the first consumer guard row.
- Why the `931fcb4a` landing ran no suite step. The landing script lives outside this repository.

## Assumptions

- "ops gates" in the request means the code that decides which test runs where and with what environment: `ops/lib/lanes.ex`, `ops/lib/tier_lanes.ex`, `ops/tiers.exs` and the `tests:` settings of `.gatehouse.exs`. `ops/lib/gates.ex` lists steps and does not change a test's outcome, so it is not a trigger.
- Gatehouse's own selection code is not a trigger. A change to how a closure is computed changes the keys it touches, and those files are selected again.
- `lane/template-race` (`7148b927`) lands before the template group starts. On `main` the template compiles into `_build/test` and pays no separate build.
- `run-the-products-suites-in-the-canary` archives first. This change's `testing/FR-295` delta is written over that change's text, `blocking:` included.
- `LagrangeHost.Molecule.reaches/3` (`spend-fewer-heavy-runs` task 3.1) lands before the Molecule group starts. This change keys over it and does not build a second scenario map.
- A light run is `mix test`, `mix test.affected` without `--gate`, a `mix test.lanes` lane set and `mix precommit`. A heavy run is what `testing/FR-935` lists, the background canary included.
- A blocking tier is any lane of a step that fails the gate. The quarantine report and the canary are not.

## Consumers

- Reelsberry: `apps/reelsberry/test/test_helper.exs` calls `LagrangeTestKit.start`, so the helper-reference rule and the stated triggers decide which of its files rerun.
- Axonn: the same rule through its pin, and the green-but-unrecorded lane failure for any helper of its own that skips the kit.
- Both products: their tests and precommits wait for a heavy run through the kit's call to the recorder, their lanes share the machine slots, and their lanes run in rank order through their pin. A failed canary now reaches them after the push lands, in its log and the next prepush, not in the push output.
- Axonn: its `service_pin` test, which scans `deps/lagrange` for Garage pins outside `services.env`, is the first row of `ops/consumer_guards.exs`.

Cost: one `inputs:` key per gate tier, one closure rule for helper references, one lane failure, a dependency clone in the template build, a background canary run, a hold check per light run, one loopback port per CPU, a failure record per file, a `preflight:` key per heavy tier, and one registry file.
Escape hatch: `mix test.lanes --full` and `mix test.affected --since REF` select without the store, and a tier entry may list `inputs: :all` to make its lane due on every run. `LAGRANGE_CANARY=0` skips the background canary. `GATEHOUSE_HEAVY_YIELD=0` lets a light run start beside a heavy run. `GATEHOUSE_MACHINE_SLOTS` pins the machine cap. `GATEHOUSE_KEEP_GOING=1` starts every lane after a failure.
