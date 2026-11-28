## Why

A product test that runs one stage, follows a stage's verdicts, picks the run port's adapter or starts a sandbox has no kit call for it, so the product builds the fixture from the engine's and hosting's internal modules. Each internal rename then breaks the product's tests, and each reach counts against its tier ceiling (`testing/FR-293`).

- Axonn's `axonn@3c750c545:apps/axonn/test/support/engine/reuse_harness.ex:41-56` is a copy of the engine's own `lagrange@3e3ad4dfb:packages/lagrange_engine/test/support/stage_harness.ex:33-54`. It calls `Executor`, `Key` and `Reuse`, all tagged `:internal`. It runs the engine's fixture pipeline `Lagrange.Engine.Test.ReusePipeline`, which lives in the engine's `test/support` and reaches a product only because that directory is compiled in every `:test` build.
- Axonn's `axonn@3c750c545:apps/axonn/test/support/verdicts.ex:7-47` builds `Check.Verdict` structs and calls `Checks.judge/4`, `route/5` and `failures/2`, all internal.
- Axonn's `axonn@3c750c545:apps/axonn/test/support/dispatcher.ex:122-131` defaults the run port to `Lagrange.Engine.Port.Live`, which is internal. The product needs a per-test choice of adapter.
- Axonn's hosting helpers reach four untagged modules: `Attachments`, `Beam.Slice`, `Lifecycle` and `OperationRecord`. `state-the-public-surface` sorted them as move-off, a product test reaching into an internal module, and left them "until a later change covers them". This is that change.
- Axonn's generators copy two builders the engine kit already ships: `invocation/1` and `run_tool_stage/3` (`axonn@3c750c545:apps/axonn/test/support/generators/engine.ex:180-226`, against `packages/lagrange_engine/test_kit/lagrange/test_kit/generators.ex:232-276`).
- Three modules that product pages call have no tier tag: `LagrangeWeb.Layouts`, `LagrangeWeb.Live.PasskeyOffer` and `LagrangeGen`. Neither of `state-the-public-surface`'s tables lists them, so they read as internal.

## What Changes

- **The engine kit runs one stage** (`engine/FR-611`). `Lagrange.Engine.Test.run_stage/4` begins and executes one stage of any run from the test's process, keyed as the engine keys it. `stage_key/2` returns the key a stage would be begun with. `StageHarness` moves into the kit.
- **The engine kit follows a stage's verdicts** (`engine/FR-612`).
  - `Lagrange.Engine.Test.follow/3` takes plain `{check, outcome, detail}` answers and routes the run as the pipeline's checks would.
  - `judge/2` runs a step's after-checks on its recorded output, then follows them.
- **A test picks the run port's adapter** (`engine/FR-613`). `Lagrange.Engine.Test.bind(Lagrange.Engine.Port.AgentRuns, adapter)` binds it for the test, as `bind/2` already does for the engine's other ports.
- **The engine suite proves recorded runs** (`engine/FR-614`). Keeping a recorded run, serving a replay from it and refusing it across tenants are engine behaviour (`Lagrange.Engine.Executor.Recording`, `Lagrange.Engine.Evals.Replay`), yet today only Axonn's suite tests them. The tests and their builders move into the engine's suite, and Axonn retires `agents/FR-406` and `agents/FR-420`–`FR-422` in its own change.
- **The hosting kit builds what product tests start** (`testing/FR-1466`). `Lagrange.Hosting.Test.Generators` gains:
  - `expire_release_retry/1`;
  - `slice/2`, a fake sandbox slice directory wired into the test's config;
  - `running_sandbox/2`, which provisions and starts a sandbox and destroys it at the test's exit.
- **The isolation proof reads each resource's own declaration** (`testing/FR-1467`). It excepts every resource whose `tenant_isolation` section says `isolated?(:by_check)` or `isolated?(false)`, giving that section's `reason`, so a product's glue need not list it. Today Axonn lists twelve Lagrange resources, nine of them declared `:by_check`. `Lagrange.Resource.Test.Isolation` moves from `test/support` into `lagrange_resource`'s `test_kit` and is tagged `:extension`.
- **The pages' components and the generator's dependencies are public** (`platform/FR-332`):
  - `LagrangeWeb.Layouts` and `LagrangeWeb.Live.PasskeyOffer` are tagged `:public`;
  - `LagrangeGen` is tagged `:extension`;
  - each gets its `api.snapshot` rows.
- **Adoption.**
  - Axonn deletes `reuse_harness.ex`, `recorded_runs.ex`, `verdicts.ex`, `AgentRunsDispatcher` and its `config/test.exs` line, and the copies of `invocation/1` and `run_tool_stage/3`.
  - Its hosting helpers move onto the kit's builders.
  - Its isolation glue drops the nine `:by_check` platform resources.
  - Reelsberry names none of these modules and only takes the pin.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: the kit runs a stage, follows verdicts and binds the run port; the suite proves recorded runs.
- `test-kit`: the hosting builders, and isolation exceptions owned by each package.
- `platform`: three modules gain tier tags.

## Impact

- **`lagrange_engine`:**
  - `Lagrange.Engine.Test` gains `run_stage/4`, `stage_key/2`, `follow/3`, `judge/2` and a `bind/2` clause;
  - `ReusePipeline` and its hooks move to `test_kit`, and `test/support/stage_harness.ex` is deleted;
  - new tests for recorded runs.
- **`lagrange_hosting`:** `Lagrange.Hosting.Test.Generators` gains three builders and lists the hosting isolation exceptions.
- **`lagrange_resource`:** `Lagrange.Resource.Test.Isolation` moves to `test_kit` and excepts declared `:by_check` and `false` resources itself.
- **`lagrange_web_kit`, `lagrange_gen`:** three tier tags and their snapshot rows.
- **Axonn**, once it takes the pin: about twelve support files and the tests that call them. The internal reference count falls by about thirty.

## Non-Goals

- **Promoting `Executor`, `Key`, `Reuse`, `Checks`, `Check.Verdict` or `Port.Live`.** They stay internal; the kit is the stated surface over them.
- **`LagrangeGen.Resources`.** `state-the-public-surface` sorted it move-off; Axonn's one call in `content_files.ex` stays under its ceiling.
- **Axonn's design-lane doubles** (`recording_driver.ex`, `scripted_cli.ex`). They name only public modules, apart from a moduledoc.
- **Seeds for the three isolated platform resources the proof cannot seed** (`Lagrange.ModelAccess.Credential`, the `:read` of `Lagrange.Engine.ClientError`, `Lagrange.Hosting.Routing.ProjectLabel`). They stay in the product's glue until their packages' kits seed them.
- **A rule against product code compiling a package's `test/support`.** Here the two modules products name move out; a guard is a separate change.

## Evidence

- **Lagrange**
  - `packages/lagrange_engine/mix.exs:64` compiles `test/support` in every `:test` build, a product's included.
  - `lagrange@3e3ad4dfb:packages/lagrange_engine/test/support/fixtures/reuse_pipeline.ex:1` defines `Lagrange.Engine.Test.ReusePipeline`.
  - `packages/lagrange_resource/mix.exs:31` does the same for `packages/lagrange_resource/test/support/lagrange/resource/test/isolation.ex`, which reads the exceptions from the product's glue alone (`:84-85`).
  - `packages/lagrange_engine/lib/lagrange/engine/check/verdict.ex:7` tags `Check.Verdict` `:internal`.
  - `packages/lagrange_engine/lib/lagrange/engine/port/agent_runs.ex:218-222` reads the adapter through `Lagrange.Config`, so a per-test choice already works under `with_config/2`.
  - No engine test names `Executor.Recording` or `Evals.Replay`.
  - `packages/lagrange_hosting/lib/lagrange/hosting/attachments.ex:153` and `packages/lagrange_hosting/lib/lagrange/hosting/lifecycle.ex:66` are untagged.
  - `packages/lagrange_web_kit/lib/lagrange_web/components/layouts.ex:70` (`flash_group/1`), `packages/lagrange_web_kit/lib/lagrange_web/live/passkey_offer.ex:134` (`notice/1`) and `packages/lagrange_gen/lib/lagrange_gen.ex:16` (`dependencies/0`) have no tier tag.
- **Axonn**
  - `axonn@3c750c545:apps/axonn/test/support/engine/recorded_runs.ex:103-125` reads `Evals.Replay` and writes an `:executor_recording` artifact keyed with `Key.derive/1`.
  - `axonn@3c750c545:apps/axonn/test/support/generators/hosting.ex:182-186` calls `Attachments.expire_release_retry/1`.
  - `axonn@3c750c545:apps/axonn/test/support/sandbox_sizing.ex:19-26` wires a fake slice with `with_config(:lagrange_hosting, [{Slice, path: dir}])`.
  - `axonn@3c750c545:apps/axonn/test/support/materialized_sandbox.ex:261-266` calls `Lifecycle.start_sandbox/1`.
  - `axonn@3c750c545:apps/axonn/test/support/isolation.ex:19-50` excepts twelve platform resources and one of its own.
  - `axonn@3c750c545:apps/axonn/test/support/tenant_isolation_fixtures.ex:361-364` writes `Lagrange.Hosting.OwnerCheck` into a fixture resource's policy.
  - Pages that call the untagged modules:
    - `axonn@3c750c545:apps/axonn_web/lib/axonn_web/live/organization_settings_live.ex:254` and five controller templates call `flash_group/1`;
    - `axonn@3c750c545:apps/axonn_web/lib/axonn_web/live/studio/layout.ex:204` calls `PasskeyOffer.notice/1`;
    - `axonn@3c750c545:apps/axonn/lib/axonn/design/backend/app_release.ex:110` calls `LagrangeGen.dependencies/0`.
- **Reelsberry** at `9cc7d9279` names none of these modules.

## Consumers

- `apps/axonn/test/support/engine/reuse_harness.ex` in Axonn, with `verdicts.ex`, `dispatcher.ex`, `recorded_runs.ex` and the hosting helpers, builds fixtures from internal modules today.
  Cost: six kit functions, one `bind/2` clause, a moved pipeline, moved recorded-run tests, one rule in the isolation proof, three tags.
  Escape hatch: a product test can still name an internal module; it counts under the product's ceiling, as today.
- Reelsberry takes the pin only.
