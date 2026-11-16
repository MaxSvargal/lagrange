## Context

See proposal.md, Why. MEASURED 2026-11-13 on the dev loop host by
read-only `ss` and `pg_stat_activity`: 10 sessions per loop process,
34 processes, 340 idle sessions of `dev1` on `lagrange_loop_dev1`.
MEASURED 2026-11-13 locally by `repo_holders_test.exs`: after the
change a run holds 2, the watch 4 and a one-off command 2.

## Decisions

### D1. Only start options bound the pool

`Ecto.Repo.Supervisor` merges its defaults (`pool_size: 10`), then the
application env, then the start options, and only then calls
`init/2`. A default merged under the configuration inside `init/2`
never wins. `repo_child/2` of `mix lagrange.loop` gives the pool and
`parameters: [application_name: ...]`, and `mix lagrange.loop` starts
the repository child with them. `setup` runs its migrations through
the same child instead of `Ecto.Migrator.with_repo/2`, which would
start the repository with the default pool.

### D2. Pool sizes per role

A run's work is sequential: its store reads and writes, the advisory
lock and the heartbeat. Two connections let the heartbeat and a write
overlap. The watch also serves the status and claim reads and starts
runs, so it holds four. Any other command holds two. A queue wait of
a run is short; a missing connection only delays it.

### D3. The name

`lagrange-loop:run:<loop>:<first change>`, `lagrange-loop:watch:<repo>`
and `lagrange-loop:<command>:<repo>`, where `<repo>` is the checkout's
directory name. PostgreSQL cuts a longer name to 63 bytes itself, so
the loop does not; the test proves a long name still connects.

### D4. The budget is checked at load

The inventory's loop rows check already refuses a loop host before
any command runs (`LagrangeHost.load/1`). `LagrangeHost.LoopConnections`
counts there:

- the loop database: each account's turns (16 for a row without
  `turns`, one such account when no row is declared) x the run pool,
  plus each repository row with `watch: true` and a checkout x the
  watch pool, plus 16 for one-off commands;
- each heavy run x 16, what a gate's preflight needs free;
- each staging's `POOL_SIZE`, ten when unset, Ecto's default.

The sum must fit `max_connections` less a reserve of 20. Each figure is
the inventory's variable, else the databases role's default, and the
heavy runs default to the loop_host role's.

Dev host: 32 x 2 + 2 x 4 + 16 = 88; 88 + 3 x 16 + 5 = 141, within
400 - 20. The old pool of 10 counts 397, which is refused.

### D5. The limit is on the database

The databases role sets `CONNECTION LIMIT` on `lagrange_loop_<owner>`
through `postgresql_db`'s `conn_limit`, with the same formula in
`lagrange_loop_db_conn_limit`; a role test asserts the rendered value
equals `LoopConnections.budget/1`'s figure for the same rows. A limit
on the loop owner's role would also cap the gates, which connect as
the same account, so it would not protect them.

`idle_session_timeout` is set on the loop owner's role through
`postgresql_user`'s `configuration`. A loop pool pings its idle
connections every second, so the timeout closes only sessions left
idle by something else, such as a forgotten `psql`.

### D6. `max_connections` of a created cluster

`loop_find.yml` gave a cluster it creates `max_conn: 60`, below what
the default budget needs. It now reads
`lagrange_loop_db_max_connections`, default 200. A cluster the converge
found keeps its own setting; the inventory declares it so the budget
counts the real figure.

## Reuse record

- The refusal at load reuses the loop rows check chain in
  `LagrangeHost.Inventory`.
- The role test reuses the stub `community.postgresql` modules of
  `loop_host_roles_test.exs`.

## Risks

- A converge that lands the limit while old loop processes still hold
  10 each refuses their new connections over 88. The host steps restart
  the loop units on the new code before the converge.
- Anything else that uses the loop database as the owner shares the
  limit.

## Open Questions

- Should the converge read a found cluster's `max_connections` and
  refuse when the inventory declares more? Options: (a) leave it
  declared, as now; (b) a `SHOW max_connections` probe in
  `loop_find.yml` that fails on a mismatch. Recommendation: (b) in a
  follow-up, once a second host runs the loop.
- The approved, not yet landed `size-the-loop-databases-connections`
  overlaps. Its `coding-loop/FR-278` sizes the pool in `Repo.init/2`
  and lets "a `pool_size` in the repo's own configuration" win; Ecto
  puts `pool_size: 10` there before `init/2` (D1), so as written it
  leaves 10. Options: (a) a spec change request on `FR-278` that feeds
  its `loop: pool:` keys into `repo_child/2`; (b) drop
  `coding-loop/FR-387` and implement `FR-278` against its text.
  Recommendation: (a), since (b) cannot meet the measured target.
- Its `deployment/FR-307` owns `lagrange_loop_db_max_connections`,
  writes it to a found cluster too and defaults it to a Jinja figure
  (16 x 12 + 100, rounded to 300). Options when both land: (a) keep
  `FR-307`'s variable and default, drop this change's `200` and the
  `loop_find.yml` edit, and have `LoopConnections` compute `FR-307`'s
  formula with a parity test; (b) keep both defaults under two names.
  Recommendation: (a); the declared-value note in D6 then falls away,
  because the converge writes the figure the budget reads.
