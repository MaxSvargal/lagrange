## Context

`route-effects-by-commit-point` decides when an effect is recorded and
made the outbox key tenant-scoped (`[:tenant_id, :effect, :key]`, its
task 1.1); `close-the-tenant-gaps-of-durable-listeners` scopes
`recorded?` by tenant. Both change the outbox's callers and identity,
not its attempt storage, and this change lands after both. This change
removes the storage that duplicates Oban.

## Decisions

### D1. The receipt is the only outbox row

`effect_runs` keeps `effect`, `key`, `tenant_id`, `resource`, `action`,
`payload` and gains `done_at`; its identity on `[:tenant_id, :effect,
:key]` with `nils_distinct?: false` stays as `route-effects-by-commit-point`
task 1.1 made it (`platform/FR-126`). Dropping `tenant_id` from the
identity would let one tenant's done receipt suppress another tenant's
effect, an isolation regression, so the receipt check and the job's lock
both read by all three columns.
`state`, `attempts` and `last_error` go. A done receipt is `done_at`
not null. Alternative: drop the row and rely on Oban's `unique:` with
`period: :infinity` and all states (rejected: Oban prunes completed
jobs, after which a unique check finds nothing and the effect runs
twice).

### D2. The job checks the receipt first

`RunEffect.perform/1` locks the receipt (`SELECT ... FOR UPDATE`), exits
`:ok` when done, otherwise runs the target and sets `done_at` in the same
transaction as the lock. Retries and backoff are Oban's, with
`max_attempts` from the declared count.

### D3. Retry and discard act on the job

The receipt keeps `retry` and `discard` as Ash actions, and their bodies
call `Oban.retry_job/2` and `Oban.cancel_job/2` on the receipt's
`RunEffect` job (found by `args["receipt_id"]`) instead of writing the
row. `state`, `attempts` and `last_error` become calculations on the
receipt that read the job. An operator's retry and Oban's own tools then
act on the same job, so there is one place an effect's attempt state
lives and one retry path.

This change does not rewrite the operator page
(`packages/lagrange_admin_kit/lib/lagrange_admin_web/live/effect_run_live.ex`).
It is a `LagrangeAdminWeb.LiveResource` record page, which
`draw-every-record-page-as-a-screen` turns into a screen; that change
lands after this one and owns the page. Since the action names and the
field names the page reads stay, the page keeps working unchanged
between the two changes. Alternative: Oban Web, open source since 2.11
(rejected for now: it would be a second admin with its own auth beside
the admin kit's operator access; a later change can mount it if
operators want its other views).

### D3a. The signal receipt stays

`Lagrange.Outbox.SignalReceipt` (`route-effects-by-commit-point` task
2.2) is the receipt of a durable listener's delivery, keyed by
`(signal_id, listener)`, and already holds no attempt state: Oban's
`AshOban.Signals` job does. It stays as it is. This change makes the
effect run match it, two receipts of one shape, and merges neither into
the other: their keys and pruning differ.

### D4. Migrating open runs

A migration copies each open run's `last_error` into its job's `errors`
and drops the columns. Done runs keep their row as a done receipt.
Attempt history of done runs is already pruned by `prune_expired`.

## Reuse record

- Oban 2.24.2: job state, attempts, errors, backoff, `retry_job/2`,
  `cancel_job/2`.
- Postgres row lock for D2 (`Ash.Query.lock/2` on the receipt read).
- Rejected: AshOban triggers (scan-based, see Non-Goals); Oban unique
  jobs alone (D1); oban_pro workflows (paid).

## Enforcement

- `platform/FR-152` and `FR-153` are kernel tests on the test repo with
  Oban in manual mode; the admin kit's existing effect page test keeps
  passing over the receipt's calculations.
- `platform/FR-021/S3`, modified here, is the existing kernel test with
  its assertion moved from the run row to the job.
- The `RunEffect` worker's `max_attempts` comes from the declaration;
  a test asserts no other module writes an attempt count.

## Risks / Trade-offs

- [In-flight jobs during deploy] the new worker reads old args (`run_id`)
  as the receipt id, since the row id does not change.
- [Losing history] D4 moves the last error into the job; no open run
  loses its error.

## Migration Plan

Ship the worker reading both shapes, migrate, then drop the columns in
the next release. Rollback before the drop is a revert.

## Open Questions

None.
