## Why

A product author who shows a run's progress, or stops queued work, has no public read for either, so they query `oban_jobs` with raw Ecto:

- **Stage progress.** A stage waiting for a worker is only an Oban job until `Lagrange.Engine.Workers.StageWorker`, an internal module, begins its `Lagrange.Engine.Stage` row. To show "waiting", "running" and the times of each stage, Axonn's `Axonn.Design.StageJobs` reads `StageWorker` rows in queue `stages` by `args.input.capture_id` and role (`axonn@3c750c545:apps/axonn/lib/axonn/design/stage_jobs.ex:34-90`). It hard-codes the internal worker's name.
- **Cancelling queued stages.** When an operator moves a capture by hand, Axonn cancels the run's queued stage jobs with `Oban.cancel_all_jobs/1` over `args->>'run_id'` (`axonn@3c750c545:apps/axonn/lib/axonn/design/capture/runs.ex:248-260`). The engine already does this in `Lagrange.Engine.Teardown.release_jobs/3`, which is internal.
- **The product's own tenant jobs.** Axonn reads and cancels its own jobs by args, and spells out every former worker name by hand:
  - `axonn@3c750c545:apps/axonn/lib/axonn/studio/workers/send_held_brief_now_worker.ex:55-67`;
  - `axonn@3c750c545:apps/axonn/lib/axonn/design/capture/stages.ex:77-98`.
- **Outside Ash policy.** Each query is a recorded `raw_ecto` seam whose reason is "no Ash resource owns `oban_jobs`" (`axonn@3c750c545:ops/seams.exs:23-31` and `:49-51`). None filters by tenant: a job matched by a capture id from another tenant would be read or cancelled.

## What Changes

- **A run's stages, queued ones included** (`engine/FR-609`). `Lagrange.Engine.Runs.stages(run_id, scope: scope)` returns one view per stage, oldest first. Each view gives the role, pass, attempt and state (`:queued`, `:running` or `:finished`), the outcome, and `inserted_at`, `started_at` and `finished_at`.
  - A queued stage comes from its `StageWorker` job; a begun one comes from its `Lagrange.Engine.Stage` row.
  - The read is limited to the scope's tenant.
- **Cancelling a run's queued stages** (`engine/FR-610`). `Lagrange.Engine.Runs.cancel_queued_stages(run_id, scope: scope)` cancels the run's `StageWorker` jobs that are still available or scheduled, and returns their count. A run of another tenant is not found.
- **A product's tenant jobs** (`tenancy/FR-041`). `Lagrange.Tenancy.Jobs.list(worker, match, scope)` and `cancel(worker, match, scope)` cover a worker built on `Lagrange.Tenancy.Workers.TenantWorker`.
  - Only the scope's tenant's jobs are read or cancelled.
  - `match` is a map of top-level `args` values.
  - Former names come from the extensions' `renamed_workers/0`, so a job enqueued under an old name still counts.
- **Adoption.** Axonn replaces its four raw queries with these reads, deletes the four `raw_ecto` seam entries, and moves the held-brief worker's former name into `renamed_workers/0`. Reelsberry names neither the engine's workers nor `oban_jobs` and adopts nothing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: a run's stages and the cancellation of its queued stages are public reads.
- `tenancy`: a product lists and cancels its tenant jobs by worker and args.

## Impact

- **`lagrange_engine`:** `Lagrange.Engine.Runs` gains `stages/2` and `cancel_queued_stages/2`, over the `StageWorker` job args and `Teardown.release_jobs/3`. That is the domain module `run-a-flow-through-one-deep-interface` (D2) creates. Until its task 2.3 lands, they sit on `Lagrange.Engine`.
- **`lagrange_kernel`:** new `Lagrange.Tenancy.Jobs` (tier `:extension`).
- **Axonn**, once it takes the pin:
  - `apps/axonn/lib/axonn/design/stage_jobs.ex` reads `Runs.stages/2` for an engine capture;
  - `apps/axonn/lib/axonn/design/capture/runs.ex` calls `cancel_queued_stages/2`;
  - `apps/axonn/lib/axonn/studio/workers/send_held_brief_now_worker.ex` calls `Jobs.list/3`;
  - the four capture workers under `apps/axonn/lib/axonn/design/workers/` become `TenantWorker`s carrying `tenant_id`, with a migration that writes it into unfinished capture jobs (design D5);
  - `apps/axonn/lib/axonn/design/capture/stages.ex` calls `Jobs.cancel/3`, and every place that queues a capture job passes `tenant_id`;
  - `ops/seams.exs` loses four `raw_ecto` entries.
- **Reelsberry:** none.

## Non-Goals

- **An Ash resource over `oban_jobs`.** A read and a cancel cover every caller found, while a resource would publish Oban's schema as the platform's.
- **Reading a pruned job.** Oban prunes finished jobs. A finished stage reads from its `Stage` row; a product job pruned from Oban is not listed, as today.
- **Test support that drains or deletes jobs.** `Oban.Testing` stays the tool for that. The test kit's builders are in `give-the-test-kits-engine-and-hosting-builders`.
- **A job query over system workers.** Only `TenantWorker` jobs carry a tenant to filter on.

## Evidence

- **Axonn**
  - `axonn@3c750c545:apps/axonn/lib/axonn/design/stage_jobs.ex:34` names `"Lagrange.Engine.Workers.StageWorker"`, and `:68-73` matches its args by `input.capture_id` and role.
  - `axonn@3c750c545:apps/axonn/lib/axonn/design/capture/runs.ex:113-121` (`place/2`) cancels the run's stage jobs before it advances a run moved by hand.
  - `axonn@3c750c545:apps/axonn/lib/axonn/studio/workers/send_held_brief_now_worker.ex:28-29` lists the live states and the worker's former name by hand.
  - `axonn@3c750c545:ops/seams.exs:18-51` records the four queries as `raw_ecto` seams.
- **Lagrange**
  - `packages/lagrange_engine/lib/lagrange/engine/workers/stage_worker.ex:41` is `@moduledoc tier: :internal`, and `:448-460` writes `run_id`, `role`, `attempt` and `input` into the args.
  - `packages/lagrange_engine/lib/lagrange/engine/stage.ex:180-181` holds `started_at` and `finished_at`, and `:292-303` reads a run's stages, but only once begun.
  - `packages/lagrange_engine/lib/lagrange/engine/teardown.ex:28` is internal, and `:182-200` cancels a run's jobs by state.
  - `packages/lagrange_resource/lib/lagrange/extension.ex:77` declares `renamed_workers/0`.

## Consumers

- `apps/axonn/lib/axonn/design/stage_jobs.ex` in Axonn reads the engine's internal worker rows for stage times, and three other Axonn modules read or cancel jobs by args.
  Cost: two engine functions over existing internals and one kernel module of two functions.
  Escape hatch: a product can still query `oban_jobs` with a recorded `raw_ecto` seam.
- Reelsberry: none today. A Reelsberry page that shows a previz run's stages would call `Runs.stages/2`.
