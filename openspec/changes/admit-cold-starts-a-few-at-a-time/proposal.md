## Why

Axonn staging, 2026-11-12: about 30 sandboxes cold-started at once (each a
development Phoenix application in bwrap under a systemd user scope). Load
reached about 190, boots outran ex_sandbox's 15 s `wait_boot`, and the
records went `failed` with `:mechanism_error`. The `hosting_cold_start`
queue bounds only the sandbox start, five per node; each finished start hands
its application start to `hosting_app_start` and frees its slot, so the next
boot begins while the last one still compiles. A visitor whose start failed
this way got the fault page, though only the host was busy, and nothing
started it again: a request-driven start had one attempt.

## What Changes

- `Lagrange.Hosting.StartGate`, a node-local gate every sandbox start and
  application start of the cold-start, capacity-wait, gateway-loss restart,
  application start and application restart jobs passes. At most `limit`
  (3) run at once; the rest wait their turn, lowest priority number first
  and an application start before a sandbox start of the same priority, a
  job's priority number falling by one each minute it has been queued; after
  15 s of waiting their job snoozes and stays queued.
- With `memory_floor_mb` set, a start snoozes while the host's
  `MemAvailable` is under it, until its job has been queued 5 minutes; then
  it starts and emits `[:lagrange, :hosting, :start_gate, :floor_passed]`.
- Each start held back emits `[:lagrange, :hosting, :start_gate, :queued]`;
  a line is logged when starts begin to queue or memory falls under the
  floor.
- `StartGate` reads both settings from
  `config :lagrange_hosting, Lagrange.Hosting.StartGate`; the operator sets
  them with `LAGRANGE_SANDBOX_START_LIMIT` and
  `LAGRANGE_SANDBOX_START_MEMORY_FLOOR_MB`.
- A visitor's cold start (`visitor: true`) that fails by a host cause goes
  back to `starting`, its failure cleared by `SandboxRecord`'s new
  `:retry_start`, and retries with backoff (8, 16, 32, 64 s), five attempts
  in all, so the visitor keeps the starting page. A tenant-cause failure,
  and a warm start's failure, end at once.
- `ColdStartWorker`'s uniqueness keys on `owed` and `visitor` beside the
  environment, so an owed relaunch keeps its 20 attempts.

The requirement is `sandbox/FR-313`, added to the `hosting` capability.

## Non-Goals

- A bound across nodes or across gateways. The gate counts one node's
  starts; two releases overlapping during a deploy each have their own.
- Changing the Oban queue limits, ex_sandbox's `wait_boot`, or the gateway
  scripts.
- Gating starts outside these jobs (publish, deployment, restore): a person
  started those and waits on them directly.

## Impact

- `packages/lagrange_hosting/lib/lagrange/hosting/start_gate.ex` (new)
- `packages/lagrange_hosting/lib/lagrange/hosting/config.ex` (new)
- `packages/lagrange_hosting/lib/lagrange/hosting/extension.ex`
- `packages/lagrange_hosting/lib/lagrange/hosting/workers/{cold_start_worker,start_application,await_capacity,restart_sandbox,restart_application}.ex`
- Capability: `hosting` (sandbox starts).

## Consumers

- Axonn: no code change. Its staging host may set
  `LAGRANGE_SANDBOX_START_MEMORY_FLOOR_MB`; the limit defaults to 3.
