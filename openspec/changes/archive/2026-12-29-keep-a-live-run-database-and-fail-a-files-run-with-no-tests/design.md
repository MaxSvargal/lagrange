## Context

Every test run on a machine shares the `lagrange-test-pg` server
(`testing/FR-020`). `LagrangeTestKit.Database.open/3` first reaps: it drops
each `lagrange_test_<pid>_<suffix>[_<name>]` database whose pid fails
`kill -0` in its own process's view. On the check host 178, runs come from
seats of several accounts; a pid of another account fails `kill -0` with
EPERM and a pid of another PID namespace does not exist here.

## Evidence

- `git grep -n "DROP DATABASE\|pg_terminate_backend" -- packages roles ops`: the
  only drop of other runs' databases is `reap_databases/2` in
  `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex`; the health
  pass (`lagrange-health.service.j2`, `mix lagrange.loop health`) drops none.
  It is the 16:13:03 neighbour of the failure in time only.
- The 178 log of 2026-12-13 16:13: 57P01 then 3D000 on
  `lagrange_test_2745242_45da2457_resher`, the signature of
  `DROP DATABASE ... WITH (FORCE)`.
- The same files run ended `files: 0 tests, 0 failures in 1 directories, exit 0`.

## Goals / Non-Goals

Goal: no live run loses its database to another run; a files gate fails
closed. Non-goal: a cross-namespace liveness probe.

## Decisions

- **D1. The run's own lock, held on its server connection.** The run takes
  `pg_advisory_lock(hashtext(run key))` before `CREATE DATABASE` and keeps
  it until `close/1` stops the connection; PostgreSQL frees it when the run's
  connection dies, so a crashed run is still reaped. The reaper takes the same
  lock with `pg_try_advisory_lock` and drops only under it.
- **D2. `pg_stat_activity` as a second check**, for a run of an older pin
  that holds no lock but is connected.
- **D3. The filter decides the files gate's exit**: it alone sees the
  summaries; `excluded` counts out, so a `:LINE` that names no test fails.

## Risks / Trade-offs

- [A hash collision of two run keys] -> a dead run's database stays until the other run ends; no live one is dropped.
- [A run of an older pin between its `CREATE DATABASE` and its first connection] -> still reapable; it closes once every seat runs this kit.

## Forward review

### Related changes

- `retry-a-partition-whose-database-setup-deadlocked` (approved): retries a deadlocked setup; it does not touch the reaper.
- `run-a-coders-focused-tests-on-the-gate-host` (`deployment/FR-1623`, approved): the files gate this change makes fail closed.

### Options

Two-way door: the lock and the filter's exit can be reverted alone; neither changes a stored format.

### Load and time budget

Per dead-looking database: one `pg_try_advisory_lock`, one `pg_stat_activity` read and one unlock. One advisory lock per run.

### Complexity

One private function and one lock statement in the test kit; three lines of awk.

### Resource bounds

One advisory lock per live run, freed with its connection.

### Recursion and re-entry

None. Two reapers race on one lock: one drops, the other skips.

### Failure and degraded mode

A reaper that fails keeps the database (`reap/1` never raises). A files run with no summary is red, with its last 20 lines.

### Security and tenancy

None: test servers only.

### Public interface

None: `drop_dead_runs/3` is `@doc false`; the files gate's summary line keeps its shape.

### Observability

The files gate's summary line says `exit 1` and the `printed no test summary` line names the directory.

### Second and third step

Read `kill -0`'s EPERM as alive in `os_pid_alive?/1`, which `reap_servers/1`, buckets and shares also use.
