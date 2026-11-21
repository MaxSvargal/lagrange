## Context

The pins and sources read for this change:

- Lagrange main `8170318af`;
- Axonn `3c750c545`, pinned to Lagrange `9233b445d`;
- Reelsberry `9cc7d9279`.

`state-the-public-surface` (in progress) made untagged modules read as internal and sorted the modules products name. It sorted the four hosting modules here as move-off, and left the product's reaches to count under its ceiling "until a later change covers them". The engine modules here were already tagged `:internal`, so its sort did not list them.

The engine kit is `Lagrange.Engine.Test` with `Lagrange.Engine.Test.Generators`, and the hosting kit is `Lagrange.Hosting.Test.Generators` with `Lagrange.Hosting.Test.Mechanism`. All are `:extension`. Two fixtures that products name do not sit in a kit: `Lagrange.Engine.Test.ReusePipeline` and `Lagrange.Resource.Test.Isolation`. Each lives in its package's `test/support`, which the package compiles in every `:test` build.

## Goals / Non-Goals

**Goals:**

- A product's test support builds every engine and hosting fixture listed in the proposal from kit calls.
- The fixtures products name live in a kit, with a tier.
- The engine's own behaviour is tested in the engine's suite.

**Non-Goals:** see proposal.

## Decisions

### D1. `run_stage/4` and `stage_key/2` in `Lagrange.Engine.Test`

`StageHarness.run_stage/4` moves into `Lagrange.Engine.Test` unchanged: it begins the stage with the key `Reuse.stage_key/2` derives, then runs `StageExecution.execute/2` in the calling process. `stage_key(run, role)` returns that key as the stage row stores it (`Key.to_string/1`), or `nil`. `ReusePipeline` and its hooks move to `test_kit`, so the engine's own reuse tests keep their fixture. They stay `@moduledoc false`, since a product registers its own pipelines.

- **Rejected: tagging `Executor`, `Key` and `Reuse` `:public`.** That publishes the engine's stage loop to save a product four lines; the kit wraps them once.
- **Rejected: keeping `StageHarness` in `test/support`.** Products compile it today without a tier, which is how the copy in Axonn came about.

### D2. `follow/3` and `judge/2`

- `follow(run, stage, answers)` takes `{check, :passed | :failed | :not_run, detail}` tuples. It builds the verdicts and routes them with `Checks.route/5` and `Pipeline.follow/4` for the stage's step, under the run's pipeline.
- `judge(run, stage)` runs the step's `:after` checks on the stage's recorded artifacts with `Checks.judge/4`, then follows them.
- Both return the run as it stands after the follow.

- **Rejected: making `Check.Verdict` public.** It is the engine's record of an answer, with fields a product never sets (`artifact_id`, `duration_ms`). A tuple says what a test means.

### D3. `bind(Lagrange.Engine.Port.AgentRuns, adapter)`

`bind/2` gains a clause for the run port. `AgentRuns.impl/0` already reads `Lagrange.Config`, so the clause calls `LagrangeTestKit.Config.with_config(:lagrange_engine, [{Lagrange.Engine.Port.AgentRuns, adapter: adapter}])`. A test that binds nothing gets the port's own default.

- **Rejected: adding `:agent_runs` to `Lagrange.Engine.Binding`.** The run port is read through configuration by design (its moduledoc, "Binding"). A second lookup path would make the two disagree.
- **Rejected: leaving Axonn's dispatcher.** It exists only because the default had to be named, and the default is internal.

### D4. Recorded runs are tested in the engine (decided 2026-11-21)

Decided 2026-11-21 by the orchestrator under the operator's standing best-practice instruction: option (a). `agents/FR-406` and `agents/FR-420`–`FR-422` state engine behaviour, the code is Lagrange's, and no Lagrange test covers it today, so Lagrange's engine suite tests them and Axonn retires them. Reelsberry gets the same guarantee with no test of its own.


Three tests move into `packages/lagrange_engine/test/lagrange/engine/recorded_runs_test.exs`, with their builders in the engine's `test/support`: keeping a recorded run, serving a replay from it, and refusing it across tenants. They cover `Executor.Recording` and `Evals.Replay`, which no engine test names today. Axonn retires its `agents/FR-406` and `agents/FR-420`–`FR-422` scenarios through a change of its own, and deletes `recorded_runs.ex`, `reuse_harness.ex` and the promoted tests.

- **Rejected: (b) Axonn keeps the scenarios, and the engine kit publishes `record_run/2` and `replay/2` builders.** Products would keep testing engine behaviour the engine does not test, and each new product would copy the tests.

### D5. Hosting builders

`Lagrange.Hosting.Test.Generators` gains:

- `expire_release_retry(holder_ref)`, which calls `Attachments.expire_release_retry/1` and returns the attachment;
- `slice(dir, max_mb)`, which writes `memory.current` and `memory.max` under `dir` and sets `with_config(:lagrange_hosting, [{Lagrange.Hosting.Beam.Slice, path: dir}])`;
- `running_sandbox(environment, opts)`, which runs `Provision.run/2` and `Lifecycle.start_sandbox/2`, and registers the destroy in `LagrangeTestKit.Config.on_exit/1`.

- **Rejected: a new `Lagrange.Hosting.Test` module.** The kit's generators module already holds the hosting builders, and products already import it.

### D6. The isolation proof reads the section

`Lagrange.Resource.Test.Isolation.generated_cases/2` and `uncovered/2` except each resource whose `tenant_isolation` section declares `isolated?(:by_check)` or `isolated?(false)`, giving its `reason`. They merge that with the glue's `exceptions/0`. A glue entry for such a resource is still accepted and changes nothing. The module moves to `packages/lagrange_resource/test_kit/` and is tagged `:extension`, since products implement its behaviour.

- **Rejected: a list of exceptions in each package's kit.** The reason is already declared on each resource, and a second list would drift from it.

### D7. Tags

`LagrangeWeb.Layouts` and `LagrangeWeb.Live.PasskeyOffer` are tagged `:public`, and `LagrangeGen` `:extension`. Each gets `api.snapshot` rows from `mix gatehouse.api --write`. These are the tags `state-the-public-surface`'s rule 4 gives a module named from product code. Its `named.tsv` missed them: two are named only from HEEx, and one is the root module of a package.

### D8. Enforcement

- Each scenario is in `proposed/contract.yaml`.
- `mix gatehouse.tier` in Axonn counts the internal references these replace. Task 6.1 records the count before and after.

### Reuse record

| Candidate | Verdict |
|---|---|
| `packages/lagrange_engine/test/support/stage_harness.ex` | Moved into the kit, not rewritten |
| `Lagrange.Engine.Test.Generators.invocation/1`, `run_tool_stage/3` | Already in the kit; Axonn deletes its copies |
| `Lagrange.Engine.Test.bind/2` | Extended by one clause |
| `LagrangeTestKit.Config.with_config/2`, `on_exit/1` | Reused by `bind/2`, `slice/2` and `running_sandbox/2` |
| `Lagrange.Hosting.Test.Generators` | Extended by three builders |
| `Lagrange.Resource.TenantIsolation` section (`isolated?`, `reason`) | Read by the proof; no new option |
| `state-the-public-surface` D6 rules | Applied to the three modules its tables missed |

## Risks / Trade-offs

- [Moving `ReusePipeline` and `Isolation` out of `test/support` breaks a product that names them by path] → No product names a path, only the modules, which keep their names.
- [The recorded-run tests need the house tenant and an operator] → The engine's test support already builds operators (`Lagrange.Platform.TestSupport.Generators`). Task 3.1 writes the three tests with those.
- [Excepting `:by_check` resources hides a resource whose check is wrong] → The section's own verifier checks the declared form. The proof never seeded these resources; the product's glue excepted them by hand.

## Migration Plan

1. Land the kit functions, the moves, the recorded-run tests and the tags.
2. Axonn bumps the pin, moves its helpers onto the kit and retires its four requirements.
3. Rollback: the kit functions are additions. Axonn's old helpers keep compiling until it deletes them, except the two moved fixtures, whose module names do not change.

## Open Questions

None.
