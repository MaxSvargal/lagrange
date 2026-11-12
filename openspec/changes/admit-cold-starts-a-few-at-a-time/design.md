## Context

See proposal.md, Why. Read in Lagrange at main on 2026-11-12:

- `ColdStartWorker` runs on `hosting_cold_start` (limit 5) and queues the
  application start on `StartApplication` (`hosting_app_start`, limit 2),
  which holds until the application answers, up to 10 minutes. The cold
  start's slot frees as soon as the sandbox is reachable.
- `AwaitCapacity` and `RestartSandbox` also start sandboxes on
  `hosting_cold_start`; `RestartApplication` starts applications on
  `hosting_app_start`.
- A request-driven start had `max_attempts: 1` and settled any failure `:ok`;
  only an owed start (boot recovery, relaunch) retried a host cause.

## Goals / Non-Goals

**Goals:** one bound over a sandbox's whole boot on a node, visitors first,
nobody failed for waiting; a load timeout retried; the queueing visible.

**Non-Goals:** see proposal.md.

## Decisions

### D1. A node-local gate, not a queue limit

One Oban queue cannot bound both halves of a boot: the sandbox start and the
application start are separate jobs on separate queues, and moving the
application start back inline would lose `sandbox/FR-285`'s bounded queue for
restarts. `StartGate` is a GenServer that grants up to `limit` slots, each
held by the job's process until its function returns or the process exits
(a monitor releases it). Waiters are kept sorted by `{priority, kind, arrival}`,
so a slot that frees goes to the visitor's wake before a boot recovery's,
whatever order they arrived in.

A waiter holds its Oban queue slot for at most 15 s, then its job snoozes 5 s
(`{:snooze, 5}`; Oban 2.24 does not count a snooze as an attempt). Snoozing
returns the job to Postgres, where Oban fetches by priority, so a visitor's job
inserted behind a full queue of waiting recoveries still gets in.

A start inside a slot its process already holds runs in that slot, so a job
that starts a sandbox and its application inline counts once and cannot wait
on itself. A node where the gate is not running (the package's tests, a
product that does not start the extension's children) starts at once.

Rejected: counting executing Oban jobs in SQL. Every job in `perform` is
already `executing`, so the count cannot tell an admitted start from one
deciding whether to wait, and two arriving together both refuse or both pass.

### D2. Memory floor

With `memory_floor_mb` set, a start asks for `MemAvailable` from
`/proc/meminfo` and snoozes when it is under the floor; a host without the
file reads as enough. Off by default: the floor depends on the host.

### D3. A host-cause failure of a visitor's start retries

`ColdStartWorker` now has `max_attempts: 5`. A request-driven start whose
record settled `failed` with a host cause (`:mechanism_error`,
`:host_unreachable`, `:timeout`) is moved back to `starting` and the job
errors, so Oban retries it with the worker's backoff. The cold-start page
reads `starting` and keeps the visitor waiting. Its last attempt leaves the
record `failed` as before. A tenant cause still ends at once.

### D4. Enforcement

The gate is the mechanism: every gated worker calls `StartGate.run/3` around
its start. `sandbox/FR-313/S1`–`S5` are the tests. Nothing checks that a new
start path uses the gate (unenforced).

## Reuse record

- Oban queue limits (`Lagrange.Hosting.Extension.queues/0`): kept; they bound
  each queue, not a boot across two queues (D1).
- `Lagrange.Hosting.Beam.Placements` admission: reserves declared memory per
  gateway for Beam sandboxes; it neither bounds concurrency nor reads actual
  free memory, and the gate sits before it.
- `Lagrange.Hosting.AdvisoryLock`: per-sandbox mutual exclusion, not a
  counting semaphore.
- `Gatehouse.Budget`'s `MemAvailable` reader: tooling, not a dependency of
  `lagrange_hosting`; the gate reads the same line in six lines.
