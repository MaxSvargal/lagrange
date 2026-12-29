## 1. The engine kit runs and judges a stage

- [x] 1.1 Move `StageHarness.run_stage/4` into `Lagrange.Engine.Test` with `stage_key/2`, and move `ReusePipeline` from `test/support/fixtures/` to `test_kit/`. Point the engine's reuse tests at the kit and delete `test/support/stage_harness.ex`. Add `test/lagrange/test_kit/run_stage_test.exs`. Verify: `cd packages/lagrange_engine && mix test test/lagrange/test_kit/run_stage_test.exs` and the reuse tests that named the harness. Oracle: `engine/FR-611/S1` and `S2` pass, and `git grep -n StageHarness packages` is empty. {tokens: 40000}
  Fault-injection: packages/lagrange_engine/test_kit/lagrange/test_kit/test.ex -- `run_stage/4` begins the stage with no key
  Caught-by: packages/lagrange_engine/test/lagrange/test_kit/run_stage_test.exs -- engine/FR-611/S1
- [x] 1.2 Add `follow/3` and `judge/2` to `Lagrange.Engine.Test` over `Checks.route/5`, `Checks.judge/4` and `Pipeline.follow/4`, with `test/lagrange/test_kit/follow_test.exs`. Verify: `cd packages/lagrange_engine && mix test test/lagrange/test_kit/follow_test.exs`. Oracle: `engine/FR-612/S1` and `S2` pass, and `Check.Verdict` keeps `tier: :internal`. {tokens: 40000}
  Fault-injection: packages/lagrange_engine/test_kit/lagrange/test_kit/test.ex -- a repair route followed as a go-on
  Caught-by: packages/lagrange_engine/test/lagrange/test_kit/follow_test.exs -- engine/FR-612/S1
- [x] 1.3 Add the `Lagrange.Engine.Port.AgentRuns` clause to `bind/2` over `with_config/2`, with `test/lagrange/test_kit/bind_agent_runs_test.exs`. Verify: `cd packages/lagrange_engine && mix test test/lagrange/test_kit/bind_agent_runs_test.exs`. Oracle: `engine/FR-613/S1` passes with both tests `async: true`. {tokens: 20000}
  Fault-injection: packages/lagrange_engine/test_kit/lagrange/test_kit/test.ex -- `bind/2` writes the adapter under another application's configuration
  Caught-by: packages/lagrange_engine/test/lagrange/test_kit/bind_agent_runs_test.exs -- engine/FR-613/S1

## 2. The hosting kit builds what product tests reach for

- [x] 2.1 Add `expire_release_retry/1`, `slice/2` and `running_sandbox/2` to `Lagrange.Hosting.Test.Generators`, with `test/lagrange/test_kit/generators_test.exs`. Verify: `cd packages/lagrange_hosting && mix test test/lagrange/test_kit/generators_test.exs`. Oracle: `testing/FR-1466/S1`, `S2` and `S3` pass; S3's mechanism double records the destroy after the test pid exits. {tokens: 50000}
  Fault-injection: packages/lagrange_hosting/test_kit/lagrange/test_kit/generators.ex -- `running_sandbox/2` registers no destroy at exit
  Caught-by: packages/lagrange_hosting/test/lagrange/test_kit/generators_test.exs -- testing/FR-1466/S3

## 3. Recorded runs are proved in the engine

- [x] 3.1 Add `test/lagrange/engine/recorded_runs_test.exs` with its builders in the engine's `test/support`: keep, replay and cross-tenant refusal. Verify: `cd packages/lagrange_engine && mix test test/lagrange/engine/recorded_runs_test.exs`. Oracle: `engine/FR-614/S1`, `S2` and `S3` pass; with `Executor.Recording.fetch/2` reading across tenants, S3 fails. {tokens: 60000}
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/executor/recording.ex -- `fetch/2` reads with no tenant
  Caught-by: packages/lagrange_engine/test/lagrange/engine/recorded_runs_test.exs -- engine/FR-614/S3

## 4. The isolation proof reads each resource's declaration

- [x] 4.1 Make `Lagrange.Resource.Test.Isolation` except the resources whose `tenant_isolation` section declares `isolated?(:by_check)` or `isolated?(false)`, merged with the glue's `exceptions/0`. Move it to `test_kit/` with `tier: :extension`. Add `test/lagrange/resource/test_isolation_declared_test.exs`. Verify: `cd packages/lagrange_resource && mix test test/lagrange/resource/test_isolation_declared_test.exs test/lagrange/resource/tenant_isolation_test.exs`. Oracle: `testing/FR-1467/S1` and `S2` pass, and the kernel's isolation suite still passes with its glue unchanged. {tokens: 40000}
  Done 2026-11-22: the behaviour landed in 72b68f5ae; the move to `test_kit/` is the operator's request of 2026-11-22 that the orchestrator make it, with `mix gatehouse.api --write lagrange_resource`. Tests: `test_isolation_declared_test.exs` and `tenant_isolation_test.exs` 12 passed; the isolation suites of `lagrange_kernel` (6), `lagrange_storage` (6) and `lagrange_billing` (7) pass with their glue unchanged.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/resource/test/isolation.ex -- `except/1` drops the merge of the declared exceptions
  Caught-by: packages/lagrange_resource/test/lagrange/resource/test_isolation_declared_test.exs (testing/FR-1467/S1, S2) -- 0/2 passed faulted
  Verified 2026-11-25 on lane/kitfin-1125: `test_isolation_declared_test.exs` (S1, S2), `tenant_isolation_test.exs` and `isolation_kit_test.exs`, 14 of 14 with the transitions kit test. The exceptions landed in 72b68f5ae; the move to `test_kit/` rides on the draft `count-an-assertion-moved-into-a-test-kit`, which lets `test_integrity` count the module's assertion line as moved. The kernel's isolation suite was not re-run here.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/isolation.ex -- the module left in test/support/lagrange/resource/test/
  Caught-by: packages/lagrange_resource/test/lagrange/resource/isolation_kit_test.exs:6 -- "the isolation kit is compiled from test_kit/, which the package ships"

## 5. Tags

- [x] 5.1 Tag `LagrangeWeb.Layouts` and `LagrangeWeb.Live.PasskeyOffer` `tier: :public` and `LagrangeGen` `tier: :extension`, run `mix gatehouse.api --write`, and add `test/lagrange_web_kit/stated_tiers_test.exs` and `test/lagrange_gen/stated_tier_test.exs`. Verify: both tests pass in their packages, and `mix gatehouse.api` reports no drift. Oracle: `platform/FR-332/S1` and `S2` pass. {tokens: 15000}
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/live/passkey_offer.ex -- the `tier: :public` tag left off
  Caught-by: packages/lagrange_web_kit/test/lagrange_web_kit/stated_tiers_test.exs -- platform/FR-332/S1

## 6. Gates

- [x] 6.1 Run `mix precommit` and fix what it reports. Verify: it exits 0. Oracle: the gate's own report. {no-behavior: gate runs} {tokens: 10000}

## 7. Adoption

- [x] 7.1 Axonn: record `mix gatehouse.tier`'s internal reference count, then bump the pin. Delete `reuse_harness.ex`, `recorded_runs.ex`, `verdicts.ex`, `AgentRunsDispatcher` and its `config/test.exs` line. Delete the `invocation/1` and `run_tool_stage/3` copies in `generators/engine.ex`. Move `sandbox_sizing.ex`, `materialized_sandbox.ex` and the hosting generator helpers onto the kit, and drop the nine `:by_check` entries from its isolation glue. Retire `agents/FR-406` and `agents/FR-420`–`FR-422` through an Axonn change. Verify: the touched test modules pass, scoped. Oracle: `mix gatehouse.tier` counts fewer internal references, and `git grep -nE "Executor\.(Recording|Key)|Evals\.Replay|Check\.Verdict|Beam\.Slice|StageHarness" apps/*/test` is empty. {tokens: 100000} {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
  Parked 2026-11-22: Axonn c56be4627 pins c75688f9c and moves the engine generators, `expire_release_retry/1`, `slice/2`, the sandbox start and `ReuseHarness.run_stage/4` onto the kits, and drops the nine `:by_check` glue entries. The internal count went 246 to 245. Left: `verdicts.ex` (the kit's `follow/3` returns the run, not the decision that about 30 assertions match), `AgentRunsDispatcher` (`Lagrange.Engine.Port.Conformance` still requires `dispatcher:`), and `recorded_runs.ex` and `reuse_harness.ex`, which tests of `agents/FR-404`-`FR-408` and the golden set still use. The operator chose on 2026-11-22 to retire only what this suite proves; Axonn's draft `retire-the-copied-engine-test-harness` retires `agents/FR-420` and `FR-421` once `engine/FR-614` also proves their `S2`-`S4`.
- [x] 7.2 Reelsberry: bump the pin. Verify: its suite's engine and hosting tests pass, scoped. Oracle: `git grep -nE "Lagrange\.Engine\.(Executor|Checks|Check\.Verdict)" apps/*/test` stays empty. {tokens: 10000} {no-behavior: a consumer pin bump}
  Done 2026-11-22: Reelsberry 5e370d5 pins c75688f9c; the engine and hosting tests it runs pass, scoped, and the oracle grep is empty. Deployed to production the same day.
