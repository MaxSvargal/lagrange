## Context

A gate on 178 (32 cores, one PostgreSQL with `max_connections` 200) runs many test slices at once. The plan bounds database cases by the cluster (`packages/gatehouse/lib/gatehouse/budget.ex:100`), but nothing bounds slices by free memory, the starter takes an ephemeral docker port, and a failed slice reruns only its failed tests alone (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:719`, `alone_reruns` at `packages/gatehouse/lib/gatehouse/tests/lanes.ex:262`).

## Goals / Non-Goals

Goals: environment faults do not become tree reds; each is counted by class. Non-goals: see the proposal.

## Decisions

### D1. Admission is a minimum of three bounds

`Gatehouse.Budget` gets `mem_slices = floor((free_memory - reserve) / slice_peak)`, `slice_peak` from the last 10 runs' per-slice maximum resident size (the memory cgroup peak of the slice's unit), else a default of 4 GiB, `reserve` 8 GiB. Admission uses `min(cores_slices, mem_slices, db_slices)`. A refused slice waits; the wait is bounded by the gate's wall clock, and a gate that cannot admit one slice fails with the reason "environment: no slice fits", never a hang.

### D2. A port the gate holds

The starter asks the gate for a port from `Gatehouse.Ports.take/1`: it binds a socket on port 0 on 127.0.0.1, reads the port and keeps the socket open (SO_REUSEADDR off) until the docker call returns, then closes it. docker's `-p 127.0.0.1:PORT:5432` is then used with that port. If docker exits 125 with "address already in use", the starter takes a new port and tries up to 3 times, each attempt recorded as class `port_bind`.

### D3. A closed list of classes

`Gatehouse.EnvClass.classify/1` reads a failed unit's log tail and returns one of `oom_137` (exit status 137 or "Killed"), `port_bind` ("address already in use" with docker 125), `pg_connections_53300` ("53300" or "too many connections"), `pg_deadlock_40P01` ("40P01"), `load_timeout` (a test timeout with a host load above the admission line at the failure), or `nil`. `nil` is final.

### D4. One retry, recorded

A unit with a class is rerun once, after the host has the admission room of D1 (an `oom_137` rerun runs alone). A second failure of the same class is reported as the class, with `env:CLASS` in the step's verdict, never as the tree's finding. Each retry appends `%{class, step, slice, line, attempt}` to the gate's verdict stream.

### D5. The repeat alert

The loop's health pass reads the stream's rows of the UTC day, counts by class and raises one `gate_env:CLASS:DAY` item at 3 or more, with the rows, resolved the next day.

## Risks / Trade-offs

- A retry hides a flaky test that deadlocks for a real reason; the count and the alert are how it is seen.
- The memory figure is a measure from earlier runs; the default is conservative and a slow gate costs minutes, not a red.

## Evidence

1. Owner brief 2026-11-28 (translated): analyse the loop agents' work, fix all errors, resolve all problems, automate the processes.
2. Counts of 2026-11-28 on 178 from the orchestrator's report summary (lgredclass-1128r, not readable from dev2): memory kill 137 of a test slice 2; rootless docker port bind race 1 (train98); PostgreSQL 53300 when slices run in parallel (count not given); deadlock 40P01 between concurrent RESHER tests 3; load timeouts 5.
3. `ops/lib/starter.ex:96`: `-p 127.0.0.1::5432`, an ephemeral port picked by the daemon.
4. `packages/gatehouse/lib/gatehouse/budget.ex:100` bounds database cases by connections; no memory input exists in `packages/gatehouse/lib/gatehouse/budget.ex`.
5. `packages/gatehouse/lib/gatehouse/tests/lanes.ex:719` retries only failed tests; no unit is retried by an environment class.
6. Related approved changes: `bound-a-gate-runs-connections-by-its-cluster`, `retry-a-partition-whose-database-setup-deadlocked`, `name-a-starter-container-failure-and-run-a-spaced-step-by-name`; no open draft covers the memory bound, the class-gated retry or the repeat alert (grep and `mix gatehouse.openspec.roadmap --json`, 2026-11-29, lagrange@d5847eede).
