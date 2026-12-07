## Why

`Lagrange.Platform.JobKeeper` (`platform/FR-338`) renews a running job by
setting its `attempted_at` each minute. Oban records a finished job with an
update that matches the `attempted_at` it fetched, so a job that is running
when the keeper ticks is never recorded: it stays `executing` until the
Lifeline takes it ten minutes later, and is discarded or run again. On
`axonn-prod` on 2026-12-07 every `Axonn.Hosting.Sites.Workers.Sweep` run
after 07:32Z was lost this way, and 1013
`Lagrange.Hosting.Workers.StartApplication` jobs in three days were
discarded with no error (`## Evidence` in the design).

## What Changes

- The keeper writes the renewal to the job's `meta.renewed_at` and leaves
  `attempted_at` as Oban fetched it.
- `Lagrange.Tenancy.FairEngine.rescue_jobs/3` leaves a job renewed within
  `rescue_after`, so the Lifeline still takes only a job whose node stopped.
- `platform/FR-338` gains S4: a renewed job that finishes is recorded
  finished.

## Non-Goals

- Rescuing by node liveness instead of time: the ten-minute window stays.
- Changing the bound of two hours or the tick of one minute.

## Impact

- `packages/lagrange_kernel/lib/lagrange/platform_job_keeper.ex`.
- `packages/lagrange_kernel/lib/lagrange/tenancy/fair_engine.ex`.
- `packages/lagrange_kernel/test/lagrange/platform/job_keeper_test.exs`.

## Consumers

- Axonn: `config/config.exs` configures its Oban on
  `Lagrange.Platform.oban_config/2`, so the fair engine and the keeper; after the pin bump its site sweep and sandbox
  starts are recorded when they finish instead of discarded.
  Cost: one `meta` key on a job running across a keeper tick.
  Escape hatch: a product that sets its own `engine:` keeps Oban's rescue,
  which ignores the key and rescues by `attempted_at` alone.
- Reelsberry, RESHER: the same platform Oban configuration.
  Cost: the same `meta` key.
  Escape hatch: the same `engine:` override.
