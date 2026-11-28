## Why

A job whose node is lost waits two hours before it runs again
(`packages/lagrange_kernel/lib/lagrange/platform.ex:87`), so a person who
asked for a password reset waits two hours for the mail
(`audit-the-architecture` S3, decision 1.3: ten minutes on every queue).

Lowering the window alone would harm people. `Oban.Lifeline` rescues by
`attempted_at` only (`deps/oban/lib/oban/engines/basic.ex:194-214`): a job
that still runs is set `available` and runs twice at once, and one on its
last attempt is marked `discarded` while it works. Jobs longer than ten
minutes exist: a flow step runs inside its job and a build or a migration
may take 15 minutes (`packages/lagrange_hosting/lib/lagrange/hosting/schema.ex:16`,
`packages/lagrange_hosting/lib/lagrange/hosting/probe.ex:21`), and an application start holds its slot 600 s beyond the
start itself with `max_attempts: 1`
(`packages/lagrange_hosting/lib/lagrange/hosting/application_liveness.ex:17`).
Products write flow steps too, which no change here can split.

## What Changes

- The rescue window is ten minutes.
- A node renews the jobs its own queues are running, once a minute, so a
  job is rescued only when its node stopped renewing it. A job's renewal
  ends two hours after it was first seen running, which keeps today's
  bound for a job that hangs.

## Decisions

- 2026-11-24, operator's brief: "draft, then implement" (Phase 1, item 1).
  The orchestrator applies that approval; it is not its own.
- 2026-11-24, orchestrator: decision 1.3 says work longer than ten minutes
  is split into stages. The flow steps of products cannot be split from
  here, and a bare window would run a migration twice. Renewal keeps a
  running job its node still holds; it is the engine's stage lease applied
  to every job. The stages of a long job stay the rule for new work.

## Impact

- `packages/lagrange_kernel/lib/lagrange/platform.ex`, one new module.
- Every queue of every product; no schema change.

## Non-Goals

- Splitting the export, the purge, the publish steps or the application
  start. They run as today, and a lost node's job starts them again.
- Rescuing the last attempt of a lost job. `Oban` discards it, as today.

## Assumptions

- The window is measured from the last renewal, so a job is rescued
  between ten and eleven minutes after its node is lost (the rescuer runs
  each minute, and a renewal is at most a minute old).

## Consumers

- `apps/lagrange_console/lib/lagrange_console/application.ex` starts `Lagrange.Platform`.
  Cost: one query a minute per node, none while no job runs.
  Escape hatch: `oban:` overrides replace the plugin list, as today.
- Axonn and Reelsberry, through the same child.
  Cost: a job on a lost node runs again after ten minutes, so it repeats
  what it had done.
  Escape hatch: the same `oban:` override.
