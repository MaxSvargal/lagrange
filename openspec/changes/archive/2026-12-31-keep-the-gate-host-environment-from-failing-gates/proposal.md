## Why

The owner directed on 2026-11-28 (translated): "Analyse the loop agents' work, fix all errors, resolve all problems, automate the processes."

On 2026-11-28 the gate host 178 produced 12 reds that no tree caused (counts from the lgredclass report of the same day, read by the orchestrator; the report itself is not readable from this account):

- 2 memory kills (exit 137) of a test slice;
- 1 rootless docker port bind race when the packages compile alone, on train98 (the ephemeral host port was taken, `docker run` exited 125; `ops/lib/starter.ex:96` asks docker for `-p 127.0.0.1::5432`);
- PostgreSQL 53300 (`too_many_connections`) when slices run in parallel;
- 3 deadlocks 40P01 between concurrent RESHER tests;
- 5 load timeouts.

Each such red costs a full gate or prepush and reads as the tree's red. Approved changes already cover parts: `bound-a-gate-runs-connections-by-its-cluster` (lanes times pool by `max_connections`), `retry-a-partition-whose-database-setup-deadlocked` (a partition whose setup deadlocked), `name-a-starter-container-failure-and-run-a-spaced-step-by-name` (the starter's docker failure is named). None of them bounds a slice by free memory, removes the port race, retries by a named environment class and records the class, or tells anyone when a class repeats.

## What Changes

- **Slice concurrency is bounded by the host (`testing/FR-1614`).** The number of test slices a gate starts at once is the least of the cores bound, the free memory divided by the slice's measured peak (a per-slice figure kept from earlier runs, a default when none), and the database's `max_connections` less a margin divided by the slice's pool (the existing DB bound of `packages/gatehouse/lib/gatehouse/budget.ex:100`, extended with the memory input). A slice is admitted only when all three hold.
- **A port is taken from the kernel, not guessed (`testing/FR-1614`).** The throwaway database of the starter is started on a port allocated and held by the gate (a bound socket kept until docker has the port, or a fixed range with a lock file per port) instead of the daemon's ephemeral pick; a bind failure is retried with a fresh allocation.
- **A retry only for a named environment class, with the class recorded (`testing/FR-1615`).** A failed slice or step is retried once when its log matches one of the named classes `oom_137`, `port_bind`, `pg_connections_53300`, `pg_deadlock_40P01`, `load_timeout`; any other failure is final. Each retry writes a row naming the class, the step, the slice and the log line to the gate's verdict stream.
- **A class that repeats raises an alert (`testing/FR-1615`).** When the same class is recorded 3 times in a UTC day, the loop's health pass raises one alert item `gate_env:CLASS:DAY` with the three rows.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1614`, `testing/FR-1615` (added).

## Non-Goals

- Fixing a deadlock's cause in the tests; only the retry and the count.
- The connection bound by the cluster and the deadlocked-setup retry: kept as the approved changes state them; this change reuses the DB bound and records their retries under the class names.
- Retrying a real test failure; the classes are a closed list, grown only by a spec change.

## Metric

- Gate reds on 178 from the environment classes above on 2026-11-28: 12. Target 0 reds from a class that one retry clears, and one alert on the third repeat in a day.

## Impact

- `packages/gatehouse/lib/gatehouse/budget.ex`: the memory input to the plan.
- `packages/gatehouse/lib/gatehouse/tests/lanes.ex`: admission by the three bounds, the class-gated retry beside `retry_failures`.
- `ops/lib/starter.ex`: the port allocation.
- A new `packages/gatehouse/lib/gatehouse/env_class.ex` and its test file; `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`: the repeat alert.
