## Context

`oban_config/2` (`platform_application.ex:29-48`) merges
`Lagrange.Platform.Config.jobs()[:queues]`, the engine's queues and the
product's. axonn's capability filter drops hosting queues when
`:app_hosting` is not held (`apps/axonn/lib/axonn/application.ex:30,142-161`);
`hosting_reconcile` is not in that list today.

## Decisions

- **`maintenance: 1`.** The jobs are serial sweeps; one at a time keeps them
  from overlapping, as today. Alternative: reuse `tenancy_reconcile`.
  Rejected: that queue serializes tenant state changes, a different job.
- **Old jobs drain where the queue still runs.** axonn keeps
  `hosting_reconcile`, so jobs enqueued before the deploy finish there.
  Reelsberry's leftovers on a queue nobody runs stay `available`; each
  sweep is idempotent and its cron enqueues it on `maintenance`.

## Reuse record

- `Lagrange.Platform.Config.jobs/0`: the queue list, edited.
- AshOban `scheduled_actions ... queue(...)`: reused per resource.
- axonn's capability filter: reused by `hold-the-hosting-queue`.

## Enforcement

FR-071/S1 is graded by a test over `oban_config/2` with no product queues;
S2 by a test that holds the hosting queue busy and asserts expiry runs;
S3 by a test that inserts a stranded job before the cron tick.

## Risks / Trade-offs

- [Worker module names unchanged, so no orphaned job class] → none.
- [Oban uniqueness counts the stranded `available` job and refuses the new
  insert, so a sweep never runs again] → the unique keys of the four
  workers include `:queue`, or the uniqueness states exclude `available`;
  FR-071/S3 grades it.
- [Rolling deploy across two nodes: the old node still enqueues on
  `hosting_reconcile`] → axonn runs that queue, so the jobs run; Reelsberry
  runs one node.
