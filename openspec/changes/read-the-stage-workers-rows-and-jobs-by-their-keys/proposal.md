## Why

A stage job finds its own stage row by reading every stage of the run. `existing_stage/4` (`packages/lagrange_engine/lib/lagrange/engine/workers/stage_worker.ex:689`) calls `Engine.list_stages_for_run/2`, the `:for_run` read (`packages/lagrange_engine/lib/lagrange/engine/stage.ex:290`), and keeps the first row with the job's role, pass and attempt (`:697-704`), a row recorded with no pass standing for the role's first pass. It runs twice for every job, once for the preconditions (`:370`) and once to find or begin the row (`:646`), and a third time when the begin loses a race (`:681`). Each read returns every row of the run with its `input` map, so a run that has retried many stages loads all of them twice per job, though identity `:one_attempt_per_role` (`packages/lagrange_engine/lib/lagrange/engine/stage.ex:603`) indexes exactly the key the job asks for.

The worker's job reads filter Oban's `args` by key text: `queued?/2` with `args->>'run_id'` and `args->>'role'` (`packages/lagrange_engine/lib/lagrange/engine/workers/stage_worker.ex:478-491`), and `Teardown.release_jobs/3` with `args->>'run_id'` (`packages/lagrange_engine/lib/lagrange/engine/teardown.ex:193`). `publish-the-run-stage-and-job-reads` adds a third such read, the queued jobs behind `Runs.stages/2` (its design D1). Oban indexes `args` with GIN (its migration v10, run up to version 14 by `packages/lagrange_kernel/priv/repo/migrations/20260815182144_add_oban_jobs.exs:13`), which answers containment, `args @> ...`, and not `->>` equality. Each read also narrows by state, so today it scans that state's backlog; the GIN index matters when the backlog is large.

## What Changes

- `Lagrange.Engine.Stage` gains a read `:for_attempt` over the identity's leading columns: the run, the role and the attempt, and the pass or, for the role's first pass, a row with none; oldest first, at most one row. `existing_stage/4` calls it with `Ash.read_one/2`, so the job reads one row and the engine adds no public function.
- `queued?/2`, `release_jobs/3` and the job read of `Runs.stages/2` filter `args` by containment of `%{"run_id" => run_id}`, with `"role"` for `queued?/2`.
- Both keep their answers: the same row, the same jobs.

## Non-Goals

- Filtering the row by `item` and `variant`. The worker's rows carry neither, and today's read does not filter them.
- `hold/3` (`packages/lagrange_engine/lib/lagrange/engine/workers/stage_worker.ex:390`), which needs every stage of the run to find the one declaring the gate, and runs only when a precondition holds.
- `Lagrange.Tenancy.Jobs` from `publish-the-run-stage-and-job-reads`, where a `nil` match value matches a missing key, which containment cannot say.
- The console task `packages/lagrange_engine/lib/mix/tasks/lagrange.engine.run.timeline.ex:36`, one run per call.

## Impact

- `packages/lagrange_engine`: `stage.ex` (one read action), `workers/stage_worker.ex`, `teardown.ex`, and the module holding `Runs.stages/2`; a new test.

## Consumers

- RESHER: its `config/config.exs` binds no engine port, as it does not list `lagrange_engine` today; nothing changes.
  Cost: none.
  Escape hatch: none needed.
- Axonn: its runs' stage jobs read one row each and its stage reads through `Runs.stages/2` keep their answers.
  Cost: none, no call change.
  Escape hatch: none needed.
