## 1. Engine reads

- [ ] 1.1 Write `engine/FR-609/S1` and `S2` in `packages/lagrange_engine/test/lagrange/engine/run_stages_test.exs`, then add `%Lagrange.Engine.StageView{}` and `stages/2` by design D1, on `Lagrange.Engine.Runs` if `run-a-flow-through-one-deep-interface` task 2.3 has landed and on `Lagrange.Engine` otherwise. Verify both scenarios. Oracle: S1 fails when a queued job with an existing row is listed twice. {tokens: 40000}
- [ ] 1.2 Write `engine/FR-610/S1` in the same file, add `only:` to `Teardown.release_jobs/3` and `cancel_queued_stages/2` by design D2. Verify the scenario and the engine's teardown tests. Oracle: S1 fails when the other worker's job carrying the `run_id` is cancelled. {tokens: 25000}

## 2. Tenant jobs

- [ ] 2.1 Write `tenancy/FR-041/S1` to `S4` in `packages/lagrange_kernel/test/lagrange/tenancy/jobs_test.exs`, then add `Lagrange.Tenancy.Jobs` (tier `:extension`) by design D3. Verify the four scenarios and the kernel's tenant worker tests. Oracle: S1 fails when the tenant filter is dropped, and S4 fails when a `nil` value is compared as a string. {tokens: 35000}

## 3. Gates

- [ ] 3.1 `mix precommit`, the `lagrange_engine` and `lagrange_kernel` suites and `mix openspec.check` are green. {no-behavior: gate runs} {tokens: 15000} {tier: standard}

## 4. Products (after the pin)

- [ ] 4.1 Axonn: in one commit,
  - read an engine capture's stages through `Runs.stages/2` in `apps/axonn/lib/axonn/design/stage_jobs.ex`;
  - call `cancel_queued_stages/2` from `place/2` in `apps/axonn/lib/axonn/design/capture/runs.ex`;
  - call `Jobs.list/4` in `SendHeldBriefNowWorker.sending/1`, moving its former name into Axonn's extension `renamed_workers/0`;
  - make `CaptureWorker`, `AnalyseWorker`, `AdaptWorker` and `CompareWorker` `TenantWorker`s, pass `tenant_id` wherever `Capture.Stages` queues them, and add a migration that writes each unfinished capture job's tenant into its args (design D5);
  - call `Jobs.cancel/3` in `Capture.Stages.cancel_page/2`, with `"pass" => nil` for `:fixing`;
  - delete each replaced `raw_ecto` entry in `ops/seams.exs`.

  Verify the Axonn suites the touched files map to, a capture page that shows a waiting stage, and a capture queued before the migration that still finishes after it. Oracle: `ops/seams.exs` holds no `oban_jobs` reason for a replaced file, and its ratchet passes. {tokens: 50000}
- [ ] 4.2 Reelsberry: confirm that no `lib` file names `StageWorker` or queries `oban_jobs`, and record the search in the task's commit. Verify the search output. Oracle: the search lists nothing. {tokens: 3000}
