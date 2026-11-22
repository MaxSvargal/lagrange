## Context

The databases role renders the loop database's `CONNECTION LIMIT` as
the accounts' turns x the run pool + watching repositories x the watch
pool + the commands' share
(`packages/lagrange_host/priv/ansible/roles/databases/defaults/main.yml:32`),
and `LagrangeHost.LoopConnections.budget/2` counts the same figure. A
delivery unit (`lagrange-answer-<run>`) holds a run's pool too, but
neither counts it, and the watch starts deliveries up to the turns'
room less the live ones (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1873`),
so answers and runs together pass the limit. A `mix lagrange.loop`
command starts the repo in `with_repo/1`
(`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1384`) and
dies on the first refused connection.

## Goals / Non-Goals

**Goals:** the limit counts every unit that holds a pool; the watch
runs no more answer units than the limit counts; a command waits for a
connection with a bounded, named wait.

**Non-Goals:** the cluster's `max_connections`; the run pool size; the
gates' share; removing `lagrange_loop_db_conn_limit`.

## Decisions

- **D1. Answer units are a profile figure, not a measured one.** The
  owner row's `answers` is rendered into the host profile, and the role
  counts it per watching repository with a checkout;
  `lagrange_loop_db_answer_units` (4) is the default. The watch reads
  the same key, so the figure the limit counts is the cap the watch
  keeps (`coding-loop/FR-733`). *Alternative:* count live units at
  converge. Rejected: a converge at a quiet hour would set a limit too
  small for a busy one.
- **D2. One formula in two places, held by the role test.** The Jinja
  default and `budget/2` change together; `deployment/FR-377/S1` keeps
  asserting that the role's figure equals the budget's for the same
  rows.
- **D3. The wait wraps the checkout, not each query.** `with_repo/1`
  probes one connection before the command's work and retries the probe
  with backoff (1 s doubling to 30 s) on a limit refusal
  (`too many connections`, `remaining connection slots`,
  `connection limit exceeded`) or a checkout timeout. Once a connection
  is had, the command runs as today. *Alternative:* raise the pool's
  `queue_target` per query. Rejected: a refused connect is not queued by
  DBConnection, it fails.
- **D4. Exit 75 after 10 minutes.** The bound is the decision of
  2026-11-22. Exit 75 (temporary failure) lets a timer or a script tell
  a full database from a fault.
- **D5. Setup's migration takes the same wait.** The migration lock of
  `Ecto.Migrator` is taken inside the waited checkout, and a lock held
  by another migration counts as a wait, not a failure.

## Risks / Trade-offs

- [A bigger limit takes connections from the gates] -> the budget of
  `deployment/FR-376` refuses a host whose sum does not fit, naming
  the variable to raise.
- [A command waits 10 minutes where it used to fail fast] -> each
  minute prints a line, and any non-limit error still ends it at once.
- [A burst of answers waits behind the cap] -> answers start in the
  order they were given; `status` names the count that waits.

## Migration Plan

The next converge renders the new limit; a host above it keeps its
open sessions under `deployment/FR-379`. dev1's inventory override of
160 stays until the converge renders at least that, then the
orchestrator removes it. Rollback: revert; the override still works.

## Open Questions

None; the two questions were decided on 2026-11-22 (proposal,
Decisions).

## Reuse record

- `LagrangeHost.LoopConnections.budget/2`, `check/2` and
  `transition_limit/3` (`deployment/FR-376`, `deployment/FR-379`).
- `Lagrange.Loop.HostProfile` key validation (`value/2`, `expected/1`)
  for the new `answers` key.
- `Lagrange.Loop.Watch.deliveries/3`, which already takes a room.
- `Lagrange.Loop.Limits.limit/1` for the run units' meaning.
- `Ecto.Migrator.run/4` with its migration lock; DBConnection's
  `queue_target`/`queue_interval`, considered and rejected in D3.

## Forward review

### Related changes

- `bound-the-loop-database-connections`: the run and watch pools and
  `deployment/FR-376`, `FR-377`, `FR-379`; modified here.
- `end-and-repair-parked-runs`: the delivery units.

### Options

New inventory figure `lagrange_loop_db_answer_units` and profile key
`answers`. Both have defaults; two-way door.

### Load and time budget

No added query in the watch. A waiting command sleeps; its probe is one
connect per backoff step, at most about 25 attempts in 10 minutes.

### Complexity

O(repos) at render; O(deliveries) at a tick, as now.

### Resource bounds

The limit grows by 2 x answers per watching repository, 8 per repository
by default. The wait is bounded at 10 minutes.

### Recursion and re-entry

A waiting command holds no lock; a second waiting command waits on its
own.

### Failure and degraded mode

When the probe gets a connection the command runs as now. When the
profile has no `answers`, the default applies on both sides.

### Security and tenancy

n/a; the connection string and role are unchanged.

### Public interface

Profile key `answers`, inventory variable
`lagrange_loop_db_answer_units`, exit 75 and its line, the `status` line
of `coding-loop/FR-733`. Compatible.

### Observability

The wait line each minute; the refusal of `deployment/FR-376` names the
run and answer units apart; `status` names answers waiting for a share.

### Second and third step

Once deliveries share one compile (`keep-the-loop-checkout-ready-before-a-command-runs`),
a larger `answers` costs no build wait and the default can rise with a
measurement.

### Grounding

`packages/lagrange_host/priv/ansible/roles/databases/defaults/main.yml:32`,
`packages/lagrange_host/lib/lagrange_host/loop_connections.ex:52`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:135`,
`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1357`.
