## 1. Tier inputs (`testing/FR-1041`)

- [x] 1.1 Add `inputs:` to the `integration_docker` and `gateway_wire` entries of `ops/tiers.exs`, as the table in design.md Decision 2 lists them, and make `Ops.TierLanes.gate/1` raise naming the tag when a gate entry lacks one of its dirs. Done when `ops/test/tier_inputs_test.exs` grades `testing/FR-1041/S3` green.
  As built: the check is `LagrangeTestKit.Lanes.inputs/2` now; the registry moved to the test kit.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/lanes.ex:146 -- a gate tier with no inputs for a directory answers `:all` instead of the raise
  Caught-by: ops/test/tier_inputs_test.exs:389 -- "testing/FR-1041/S3 a gate tier with no inputs fails the plan, naming it"
- [x] 1.2 Key each tagged file in `due_tier/3` over the graph with its directory's inputs added to `globals`, and hand the same graph to `Affected.selection/3`. Done when `ops/test/tier_inputs_test.exs` grades `testing/FR-1041/S1`, `S2` and `S4` green against a fixture store, with no container started.
  Fault-injection: ops/lib/lanes.ex:529 -- the directory's inputs left out of the graph's globals
  Caught-by: ops/test/tier_inputs_test.exs:367 -- "testing/FR-1041/S1 a role edit makes the host tier due"
- [x] 1.3 Regenerate the derived tier table `testing/FR-031` keeps. Done when `mix precommit` is green on the docs steps. The table in `docs/agents/testing.md` has no inputs column and no generator, so nothing changed; the docs steps are green. {no-behavior: a docs table; nothing changed}

## 2. Every suite records (`testing/FR-1040`)

- [x] 2.1 Make `Gatehouse.Tests.Lanes` fail a green lane none of whose files' keys holds a pass or a skip after it exits, naming `<app>/test/test_helper.exs`. Done when `packages/gatehouse/test/gatehouse/tests/recorded_suites_test.exs` grades `testing/FR-1040/S2` and `S3` green over a scratch project.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex:1004 -- a lane without a recorded pass counted as recorded
  Caught-by: packages/gatehouse/test/gatehouse/tests/recorded_suites_test.exs:66 -- "testing/FR-1040/S2 a green lane whose helper leaves the recorder out fails, naming it" got no error
- [x] 2.2 Call `Gatehouse.Tests.Recorder.attach()` before `ExUnit.start/1` in the helpers of `lagrange_host`, `ops`, `gatehouse` and `gatehouse_openspec`. Done when `ops/test/recorded_suites_test.exs` grades `testing/FR-1040/S1` green by running one plain `lagrange_host` file under a run file and finding its key in the store.
  Fault-injection: packages/lagrange_host/test/test_helper.exs:1 -- `Gatehouse.Tests.Recorder.attach()` left out
  Caught-by: ops/test/recorded_suites_test.exs:35 -- "testing/FR-1040/S1 a plain lagrange_host file run under a run file records its key"
- [x] 2.3 Check that the scratch-project runs in `gatehouse`'s own suite record nothing into the parent store. Done when a `mix test` of `packages/gatehouse` under a fresh run file leaves no key or duration of a scratch file in that store, read with `ls` on the store directory. {no-behavior: a look at the store after a run}

## 3. Full-run triggers (`testing/FR-001`)

- [x] 3.1 Add `ops/lib/lanes.ex`, `ops/lib/tier_lanes.ex` and `ops/tiers.exs` to `.gatehouse.exs` `tests: [globals:]`, and hash the evaluated `tests:` keyword into every key as one entry. Done when `packages/gatehouse/test/gatehouse/tests/closure_triggers_test.exs` grades `testing/FR-001/S5` and `S6` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/closure.ex:132 -- a fixed entry in the keys instead of the digest of the `tests:` keyword
  Caught-by: packages/gatehouse/test/gatehouse/tests/closure_triggers_test.exs:120 -- S6 found the same key after an edit inside `tests:`
- [x] 3.2 Scan each app's `test/test_helper.exs` for references and reach from it in `closure_in/2`. Done when `closure_triggers_test.exs` grades `testing/FR-001/S4` green, and `mix test.affected --dry-run --since HEAD~1` after touching a test kit module the `lagrange_host` helper does not call selects no `lagrange_host` file.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/closure.ex:126 -- the `test_helper.exs` files not scanned
  Caught-by: packages/gatehouse/test/gatehouse/tests/closure_triggers_test.exs:46 -- "testing/FR-001/S4 a module only the helper calls reselects that app's tests alone"

## 4. Template build seed (`testing/FR-1042`)

Starts after `lane/template-race` lands on `main`.

- [x] 4.1 Measure the first template build on `main` with `_build/template` removed, outside any prepush, and record the seconds and the compiled dependency count in design.md Decision 4. Done when design.md holds both numbers. If the build compiles no hex dependency, close this group as cut and say so in design.md. {no-behavior: a measurement}
- [x] 4.2 Add the template build path of `packages/lagrange_kernel` as a seed target in `Ops.Lanes.prepare/2`, seeded from that package's `_build/test` under `testing/FR-934`. Done when `ops/test/template_seed_test.exs` grades `testing/FR-1042/S1`, `S2` and `S3` green against fixture build trees.
  Fault-injection: ops/lib/lanes.ex:65 -- every Hex dependency seeded, a configured or an unfinished one too
  Caught-by: ops/test/template_seed_test.exs:62 -- "testing/FR-1042/S2 a dependency the test build is still compiling is not seeded"; S3 is red too, at line 80

## 5. Lane budget (decision only)

- 5.1 Dropped 2026-11-10: it measured lanes beside a prepush on the same Mac, and `mix prepush` now runs on the loop host after each push of `main` (`deployment/FR-258`). No requirement waited on it (design.md Decision 5).

## 6. Canary after the push (`testing/FR-295`, `testing/FR-923`)

Do this group first among the new ones.

Tasks 6.1 to 6.3 were withdrawn by SCR-003; the landing canary moves to a host (`run-the-product-canary-after-the-landing`).

## 7. Molecule runs once (`testing/FR-1072`)

Starts after `LagrangeHost.Molecule.reaches/3` (`spend-fewer-heavy-runs` task 3.1) lands on `main`.

- [x] 7.1 Add `LagrangeHost.Molecule.inputs/2`, a scenario's folder, reached roles, Ansible files under no role and harness files, as design.md Decision 7 lists them. Done when `ops/test/tier_inputs_test.exs` grades `testing/FR-1072/S1` to `S3` green over a fixture Ansible tree, with no container started; oracle: S1's `cohost` file is due on `main`.
  As built: `inputs(root, name)` takes the Lagrange checkout and returns `{:ok, globs}`, or `:error` when no package keeps the scenario. The function itself landed in the commit of `reaches/3`, which it calls; this task adds its grading. "Ansible files under no role" are the files and directories of the scenario's own `priv/ansible` tree other than `roles/` and `molecule/`, and the files directly under `roles/`. No other scenario's folder is an input.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/molecule.ex -- replaced the reached roles' globs in `inputs/2` with every role's (`roles/**`), so a scenario keys over all roles
  Caught-by: ops/test/tier_inputs_test.exs -- "testing/FR-1072/S1 a role only escrow reaches is no input of cohost"
- [x] 7.2 Accept `{:scenario, fallback}` in `ops/tiers.exs`, use it for `packages/lagrange_host`, and key each tagged file over its scenario's inputs in `due_tier/4`. Done when `tier_inputs_test.exs` grades `testing/FR-1072/S4` and `S5` green against a fixture store and a two-commit merge; oracle: S5's file with no literal name stays due on any fallback change.
  As built: `Ops.TierLanes.scenarios/1` reads a test file's `LagrangeHost.Molecule.run` calls from its AST and returns the literal names, or `nil` when a call names its scenario by anything but a literal or is not a direct call. `due_tier/4` groups the tagged files by the globs they key over, plans each group against its own key, and merges the groups' run files into the one the lane records under. A name no package keeps as a scenario keys over `fallback`, as does a file with no call.
  Fault-injection: ops/lib/lanes.ex -- made `file_inputs/3` return `fallback` for every file under `{:scenario, fallback}` instead of the scenario's inputs, so a Molecule file keys over all of `priv/ansible`
  Caught-by: ops/test/tier_inputs_test.exs -- "testing/FR-1072/S4 a lane's pass holds on a merge that moved only roles it does not reach"
- [x] 7.3 With the orchestrator's go-ahead, land a lane that ran `mix test.tiers` for one scenario after a `main` change to an unreached role. Done when the landing's log prints the lane's file as recorded passing. Needs a Docker-heavy run. {no-behavior: moved to verify-finished-changes-on-their-hosts}
  Moved: to task 117.1 of `verify-finished-changes-on-their-hosts`; it was not run here.

## 8. Light runs wait for a heavy run (`testing/FR-935`)

- [x] 8.1 Add `Gatehouse.HeavyRun.yield/1` and call it from `Gatehouse.Tests.Recorder.attach/0`. Done when `packages/gatehouse/test/gatehouse/heavy_run_test.exs` grades `testing/FR-935/S8` green with a fake holder on a test port; oracle: on `main` the light run starts at once. `yield/1` probes the port with a connect, so it takes nothing. A started suite sets `GATEHOUSE_HEAVY_YIELD=0` for itself and its children, and the product kit waits at the top of `LagrangeTestKit.start/1` (design.md Decision 8).
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- made `yield/1` return `:ok` without waiting (`else: :ok`), so a light run starts at once
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run_test.exs -- "testing/FR-935/S8 a light run waits for a heavy run and not for another light run"
- [x] 8.2 Call `yield/1` before each step of a gate that is not itself heavy, and honor `GATEHOUSE_HEAVY_YIELD=0`. Done when `heavy_run_test.exs` grades `testing/FR-935/S9` green; oracle: with the variable set the step does not wait. `Gatehouse.Gates.run/2` takes a `before_step:` callback, which `main/3` sets for every gate but `prepush`; a step the diff leaves unaffected does not wait. The S6 test of another gate now runs with the yield off, to show it takes no lock.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- dropped the `ctx.before_step.(step)` call in `plan_step/2`, so the next step starts while a heavy run holds the machine
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run_test.exs -- "testing/FR-935/S9 a precommit finishes its step and waits before the next"
- 8.3 Dropped 2026-11-10: the hold it measured is gone; `let-light-gate-runs-pass-a-heavy-run` deleted `yield/1` and a light run no longer waits (design.md Decision 8, SCR-002).

## 9. One machine cap on test processes (`testing/FR-901`)

The gain is unmeasured. Task 9.2 measures it.

- [x] 9.1 Make each lane take one of `System.schedulers_online/0` loopback ports beside the heavy-run ports before it starts, and honor `GATEHOUSE_MACHINE_SLOTS`. Done when `packages/gatehouse/test/gatehouse/budget_test.exs` grades `testing/FR-901/S5` and `S6` green with fake lanes on test ports; oracle: on `main` the S5 runners start 6 lanes at once. `Gatehouse.HeavyRun.slot/2` takes the first free port after the two heavy-run ports, and marks the lane's process with `GATEHOUSE_MACHINE_SLOT`, so a lane run inside a lane takes no second slot and cannot deadlock on its parent.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- made `slot/2` treat every caller as seated (`System.get_env(@seat_env) || "none"`), so no lane takes a port
  Caught-by: packages/gatehouse/test/gatehouse/budget_test.exs -- "two runners of 3 lanes on 4 slots run at most 4 lanes at once"
- 9.2 Dropped 2026-11-10: it measured Axonn's two partitions side by side on one Mac. The cap stays as built; the server gate's figures are `slim-the-docker-tier` task 17.2's (design.md Decision 9).

## 10. Likely failures first (`testing/FR-1073`, `testing/FR-1074`, `testing/FR-1075`)

- [x] 10.1 Record a failure by path in `Gatehouse.Tests.Store` from the recorder, and remove it on a pass, in the plain and tier stores. Done when `packages/gatehouse/test/gatehouse/tests/risk_order_test.exs` grades `testing/FR-1073/S2` green; oracle: on `main` a failed file leaves no record. The record is one file per path and part (`plain` or `global`) under `<prefix>-failed`, so the two lanes of a split file never clear each other's failure. A tier store gets its own record beside it, since the recorder writes to the run's store.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/recorder.ex -- replaced the `record_failures(store, run.root, files)` call in `finish/1` with a no-op, so a failed file leaves no record
  Caught-by: packages/gatehouse/test/gatehouse/tests/risk_order_test.exs -- "testing/FR-1073/S2 a pass clears the failure record of the path"
- [x] 10.2 Rank selected files as design.md Decision 10 lists, build lanes per rank, and start them in rank order, longest first within a rank. Split a gate tier lane by rank. Done when `risk_order_test.exs` grades `testing/FR-1073/S1` and `S3` green over a scratch project; oracle: on `main` S3's order is longest first. `Gatehouse.Tests.Risk` ranks each selection's files into the run file, so `Risk.order/2` orders the plain lanes and splits a gate tier lane from its run file alone. Lanes now ask for their slots in list order. Lanes of one base lane that share a directory, partition and arguments run one after another, so a split lane never runs beside itself on one test database.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/risk.ex -- made `order/2` sort by plain or gate alone, dropping the rank, so the lanes start longest first
  Caught-by: packages/gatehouse/test/gatehouse/tests/risk_order_test.exs -- "testing/FR-1073/S3 nearer the change goes earlier"
- [x] 10.3 Start no new lane of a blocking step after its first failed lane, let running lanes finish, name the lanes not started, and honor `GATEHOUSE_KEEP_GOING=1`. Done when `risk_order_test.exs` grades `testing/FR-1073/S4` green; oracle: on `main` all three lanes run.
  As built: a lane whose slot comes after a failure gives the slot back and reports "not started, an earlier lane failed"; the raise names those lanes. When the failure that held them back passes on its retry, the held-back lanes run after it, so a flake never leaves lanes unrun under a green step. That rerun has no test of its own: script lanes are not retried.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- replaced `:atomics.put(stop, 1, 1)` after a failed lane with `:ok`.
  Caught-by: packages/gatehouse/test/gatehouse/tests/risk_order_test.exs -- "testing/FR-1073/S4 the first failure stops new lanes".
- [x] 10.4 Add `preflight:` to `ops/tiers.exs` as design.md Decision 10 lists it, and run it before the tier's first lane. Done when `ops/test/tier_preflight_test.exs` grades `testing/FR-1074/S1` and `S2` green with a recording fake `docker`; oracle: on `main` S1's tier calls `docker`.
  As built: `Ops.TierLanes.preflight/2`, called from `Ops.Lanes.prepare/2`. The `integration_docker` lanes of `lagrange_host` and `ops` run `test/host_declaration_test.exs` (the playbook's syntax check) and `test/*render*_test.exs` in `packages/lagrange_host`; `mix host.scenarios render` waits for `testing/FR-1004`. A glob that matches no file raises, and a test checks the registry's globs.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/lanes.ex -- made `preflight/2` (then in `ops/lib/tier_lanes.ex`) iterate over no steps, returning the lanes unrun.
  Caught-by: ops/test/tier_preflight_test.exs -- "testing/FR-1074/S1 a preflight failure starts no container" and "testing/FR-1074/S2 a passing preflight lets the tier run".
- [x] 10.5 Add `ops/consumer_guards.exs` with Axonn's `service_pin` row naming the services.env pin check from `lane/ho-int`, a precommit test over its rows, and the canary's unmirrored-guard line. Starts after `lane/ho-int` lands that check. Done when `ops/test/consumer_guards_test.exs` grades `testing/FR-1075/S1` and `S2` green; oracle: a row naming a missing file fails.
  As built: `lane/ho-int`'s check is in this branch as `ops/lib/gates/source_rules/service_pins.ex`; the Axonn row names its test, `ops/test/gates/service_pins_test.exs`. `Ops.ConsumerGuards` reads the rows; a product test reads Lagrange's tree when its source names `deps/lagrange`, `Lagrange.Product.framework_root` or `LAGRANGE_PATH`. The canary names each such failing test without a row above the tail of its `test` step.
  Fault-injection: ops/lib/consumer_guards.ex -- made a `{:test, path}` check never report a missing file; ops/lib/canary.ex, made the `test` step never look for unmirrored guards.
  Caught-by: ops/test/consumer_guards_test.exs -- "testing/FR-1075/S1 a row with no platform check" and "testing/FR-1075/S2 an unmirrored guard fails in the canary".
- [x] 10.6 Read the first three red landings after 10.3 lands and record each one's minutes to its first failure in design.md Open Questions. Done when design.md holds the three numbers. {no-behavior: moved to verify-finished-changes-on-their-hosts}
  Moved: to task 117.2 of `verify-finished-changes-on-their-hosts`; it was not run here.

## 11. Whole change

- [x] 11.1 Hand the orchestrator two landings in a row whose only difference is a file under `docs/`. Done when the second landing's log prints `0 of N test files selected` for the plain lanes and every gate tier lane prints that its tagged files are recorded passing. {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
  Moved: to task 117.3 of `verify-finished-changes-on-their-hosts`; it was not run here.

## 12. Slow spots measured on 2026-11-07 and 2026-11-08

- 12.1 Dropped 2026-11-10: superseded by the breakdown of the 2577 s server prepush of `fef32648` (MEASURED 2026-11-09) in `slim-the-docker-tier` design.md, "The rest of the prepush wall", which its task 17.2 records in `docs/agents/measurements.md`.
- [x] 12.2 Find why Axonn's `version_agent_prompts_test.exs` took 1339 s (MEASURED 2026-11-08), by running it with the per-test timings, and fix the cause in the test or the platform kit it calls. Verify: the file runs in under a tenth of the time, or the cause and the decision to keep it are recorded; oracle: the same assertions still run. {no-behavior: moved to verify-finished-changes-on-their-hosts}
  Moved: to task 117.4 of `verify-finished-changes-on-their-hosts`; it was not run here.
- [x] 12.3 Measure an agent's `mix precommit` cost per task over one week of the loop's ledger (wall time and CPU), and cut the largest step, or record why not. Verify: the before and after figures are in `docs/agents/measurements.md`. {no-behavior: moved to verify-finished-changes-on-their-hosts}
  Moved: to task 117.5 of `verify-finished-changes-on-their-hosts`; it was not run here.
