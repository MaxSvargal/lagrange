## 1. One stage row per read

- [ ] 1.1 Write a test first in `packages/lagrange_engine/test/lagrange/engine/workers/stage_worker_reads_test.exs`: a run holding four finished rows of one role, attempts 1 to 4, gets a second start job for attempt 2; under `LagrangeTestKit.Queries.trace_queries/2` every `SELECT` on `engine_stages` that `StageWorker.perform/1` issues returns at most one row, and the job runs nothing, as `packages/lagrange_engine/test/lagrange/engine/a_second_job_for_a_handed_off_stage_test.exs` shows. A second case: a finished row recorded with no pass is found for a job naming its role's first pass. It is red because `:for_run` returns all four rows. Then add the `:for_attempt` read to `Lagrange.Engine.Stage` and make `existing_stage/4` call it. Verify `cd packages/lagrange_engine && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/engine/workers/stage_worker_reads_test.exs test/lagrange/engine/a_second_job_for_a_handed_off_stage_test.exs test/lagrange/engine/retired_stage_resume_test.exs test/lagrange/engine/stage_execution_test.exs`. {tokens: 30000}
  Fault-injection plan: drop the no-pass branch from `:for_attempt`; the second case finds no row, begins a new stage, and fails.
  Caught-by: `packages/lagrange_engine/test/lagrange/engine/workers/stage_worker_reads_test.exs`.

## 2. Job reads by containment

- [ ] 2.1 Make `StageWorker.queued?/2`, `Teardown.release_jobs/3` and the job read of `Runs.stages/2` filter `args` by containment. Verify `cd packages/lagrange_engine && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/engine/workers/stage_worker_queued_test.exs test/lagrange/engine/run_stages_test.exs` and the `lagrange_engine` suite. {no-behavior: `packages/lagrange_engine/test/lagrange/engine/workers/stage_worker_queued_test.exs` and `packages/lagrange_engine/test/lagrange/engine/run_stages_test.exs`, from `publish-the-run-stage-and-job-reads`, pin which jobs each read finds} {tokens: 20000} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.task_commit read-the-stage-workers-rows-and-jobs-by-their-keys --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000} {tier: standard}
