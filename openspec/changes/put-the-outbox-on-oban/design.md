## Context

`route-effects-by-commit-point` decides when an effect is recorded;
`close-the-tenant-gaps-of-durable-listeners` scopes `recorded?` by
tenant. Both change the outbox's callers, not its storage. This change
removes the storage that duplicates Oban.

## Decisions

### D1. The receipt is the only outbox row

`effect_runs` keeps `effect`, `key`, `tenant_id`, `resource`, `action`,
`payload` and gains `done_at`; its unique index on effect and key stays.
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

### D3. The operator page reads Oban

The page queries `Oban.Job` rows of the `RunEffect` worker joined by
`args["receipt_id"]`, and calls `Oban.retry_job/2` and
`Oban.cancel_job/2`. Alternative: Oban Web, open source since 2.11
(rejected for now: it would be a second admin with its own auth beside
the admin kit's operator access; a later change can mount it if
operators want its other views).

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

- `platform/FR-152` and `FR-153` are kernel and admin kit tests on the
  test repo with Oban in manual mode.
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
