## Why

The outbox keeps a second job table beside Oban's. `Lagrange.Outbox.Run`
(`packages/lagrange_kernel/lib/lagrange/outbox/run.ex`, 208 lines) stores
each effect's `state` (`:pending`, `:retrying`, `:done`, `:discarded`,
`run.ex:17`), its `attempts` count and `last_error` (`run.ex:84-98`), and
has its own `retry` and `discard` actions (`run.ex:169-180`), while the
`Lagrange.Outbox.Workers.RunEffect` Oban job that runs it already carries
a state, an attempt count, an errors list, retry and cancel. The
operator's page (`packages/lagrange_admin_kit/lib/lagrange_admin_web/live/effect_run_live.ex`)
retries the run row, and Oban's own tools retry the job: two retry
paths for one effect that can disagree. The outbox directory is 750
lines and the effects DSL in `lagrange_resource` 751 (MEASURED
2026-11-05).

The real addition over Oban is narrow: one effect name and key run at
most once to success, forever, however often recorded
(`platform/FR-021`, `openspec/specs/platform/spec.md:301`). Oban's unique
jobs dedupe within a period and job states, not forever, so a receipt
row is still needed. The rest duplicates Oban. Every framework rename of
the worker also lands in products as a migration (Reelsberry's
`20261029130000_move_jobs_to_the_outbox_worker.exs`).

## What Changes

- **The Oban job carries the attempt.** State, attempt count, errors,
  retry and discard are the `RunEffect` job's. `Lagrange.Outbox.Run`
  loses its `state`, `attempts` and `last_error` columns and becomes a
  receipt: tenant, effect, key, payload and `done_at`, unique on
  `[tenant_id, effect, key]`. Its `retry` and `discard` actions stay
  and act on the job; `state`, `attempts` and `last_error` are read
  from the job.
- **The receipt keeps at most once to success.** A recorded effect whose
  receipt is done enqueues nothing; a job finding its receipt done exits
  without running.
- **One operator path.** The receipt's retry and discard call
  `Oban.retry_job/2` and `Oban.cancel_job/2`, so the effect page and
  Oban's own tools act on one job. The page itself is unchanged here;
  `draw-every-record-page-as-a-screen` owns it.
- **The signal receipt stays.** `Lagrange.Outbox.SignalReceipt` already
  keeps no attempt state and is not changed.
- **No product migration.** The receipt's change ships through the
  framework's migration path when `generate-a-product-that-boots-from-its-declaration`
  has landed, else through one upgrader step.

## Non-Goals

- Changing the effects DSL a resource declares. Products keep
  `effects do ... end` unchanged.
- Running effects through AshOban triggers. A trigger scans for rows;
  the outbox needs the job written in the action's transaction, which
  it already does.
- Tenant scoping of `recorded?`. `close-the-tenant-gaps-of-durable-listeners`
  owns it.
- Redrawing the effect page. `draw-every-record-page-as-a-screen` owns
  every record page.

## Metric

- Outbox and effects `lib` lines: 1,501 today; target 1,000 or fewer.
- Places that hold an effect's attempt state: 2 today (run row and
  job); target 1.
- Retry paths for one effect: 2 today; target 1.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-152` and `platform/FR-153`; modifies
  `platform/FR-021` (its S3 reads the attempt from the job).

## Impact

- `packages/lagrange_kernel/lib/lagrange/outbox/**`, `outbox.ex`.
- `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/effect_run_live.ex`:
  no edit; its fields and actions keep their names.
- A migration dropping three columns of `effect_runs` after moving each
  open run's last error into its job.

## Consumers

- Axonn, Reelsberry: no code change; one framework migration. Cost:
  none beyond the deploy. Escape hatch: none needed; the DSL is
  unchanged.
- RESHER: none until it moves; it would gain effects without a second
  job table.
