## Context

See proposal.md, Why. Read in Lagrange at main on 2026-11-08 and on the staging host the same day:

- `Placements.release/3` releases only when `placed?(mechanism)` (`placements.ex:111`). `register_local/0` returns before `release_all/0` when no registered mechanism is placed (`placements.ex:150`). Staging selects `ExSandbox.Mechanism.Gateway` for `:elixir`, so both are inert there.
- `admit/2`'s holder releases on `:discharge` or its owner's `DOWN` (`placements.ex:366`). A holder that dies with its node releases nothing; the platform node's next boot was the only cleanup.
- `Reconcile.perform/1` runs every 5 minutes. `mark_absent/3` fails records but releases no placement. A raise in `list_running/0` aborts the job before anything else runs.
- `Placement` has `updated_at` and no lease column. `Gateway.memory_reserved_mb` is a counter that `:reserve_memory`, `:grow` and `:release_memory` move, and Axonn's tests seed it directly.
- `AshSandbox.RegistryTemplate.settled_states/0` is `[:stopped, :failed, :destroyed]`.

## Goals / Non-Goals

**Goals:** no placement outlives its holder by more than one reconciliation interval; a refused run has a log line that says why.

**Non-Goals:** replacing the counter with an aggregate, a lease column, leader election for boot recovery.

## Decisions

### D1. The holder is the record, or the lease

`Placements.sweep/0` reads every active placement and the sandbox records with those ids. A placement whose record exists is dead when the record's state is settled. A placement with no record is dead when its `updated_at` is older than `:lease_ttl_ms` (default 90 s). Each dead placement goes through the existing `release_placement/2`, so the gateway's counter and `AwaitCapacity.wake/0` follow as for any release.

Deciding by mechanism was rejected: the leak happened precisely because the mechanism that made a placement was not the one configured when it should have been released. Deciding by "the mechanism does not list it" was rejected because a listing that fails or is filtered must not free a live sandbox's room (Reconcile's own rule).

### D2. The lease is `updated_at`, renewed by the holder

`Placement` gains `update :renew`, which sets `updated_at`. The holder `admit/2` starts renews every third of the lease while it waits for its owner. A record-backed placement needs no renewal; its record decides. A new column was rejected: `updated_at` already moves on every write, nothing else writes a run-backed placement, and no migration keeps both slots of a blue/green deploy on one schema.

### D3. The sweep runs where the leak was

- `Reconcile.perform/1` runs the reconciliation and then the sweep in an `after`, so a mechanism that raises does not skip it.
- `register_local/0` sweeps on every boot. With a placed mechanism it keeps `release_all/0` first, because a restart of the platform node ends every `:peer` sandbox. Without one it only sweeps, which keeps a gateway-launched sandbox's placement while its record is live (`sandbox/FR-294`).
- `release/3` drops the `placed?/1` guard; a sandbox with no placement releases nothing.

### D4. A refusal sweeps once, then explains itself

`reserve_local/4` sweeps once on its first `:no_capacity` and retries before backing off. When the wait ends, it logs the gateway, the MB asked, and the count, sum and oldest `placed_at` of its active placements, then answers `{:error, :no_capacity}` as before. The recount (D5) is left out of this path so that a test that seeds the counter without placements keeps its meaning.

### D5. The reconciliation recounts each gateway

After releasing, the sweep locks each gateway row (`FOR UPDATE`) in a transaction, sums its active placements' `memory_mb`, and when the sum differs sets `memory_reserved_mb` through a new `update :recount` and logs the difference. Every writer of a placement takes the gateway's row lock in the same transaction (`candidate/2`, `release_placement/2`, `grow/2`), so a recount either sees a write committed or waits for it.

### D6. ex_sandbox's listing compares to `true`

`ExSandbox.Mechanism.Beam.list_running/0` rejects `launched[:stopped] or launched[:listed] == false`; a running entry has no `:stopped` key, so `nil or ...` raises. It becomes `launched[:stopped] == true or launched[:listed] == false`, with a conformance case that lists a started sandbox. Lagrange's pin moves to the tag that carries it.

### D7. A release re-reads its placement under a row lock

The sweep, a holder and a gateway loss can reach one placement at once. Each release locks the row, filtered on `active == true` and, for a lease release, on `updated_at` still before the cutoff, and returns the memory only if the row is still there. A placement is released once, and a holder that renews between the sweep's read and its lock keeps its room.

### D8. Renewal and the reconciliation tail survive errors

A failed renewal logs and retries on the next tick, so a database blip does not kill the holder; the lease is the backstop if the holder does die. The reconciliation's release and recount each run guarded, so one failing does not skip the other or mask a mechanism's error. Renewal is one bulk update.

### Enforcement

FR-307, FR-308 and FR-309 by `Placements.sweep/0`, its calls in `Reconcile.perform/1`, `register_local/0` and `reserve_local/4`, tested in `test/lagrange/hosting/beam/placement_sweep_test.exs` against the hosting test repo. D6 by ex_sandbox's own mechanism test.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Placements.release_placement/2` | Reused for every release the sweep makes; no second release path. |
| `Placements.release_all/0` | Kept for the placed-mechanism boot; the sweep runs after it. |
| `AshSandbox.RegistryTemplate.settled_states/0` | Reused as the definition of a dead record. |
| `Lagrange.Hosting.Reconcile` cron | Reused as the sweep's schedule; no new worker or crontab line. |
| `Workers.ReleaseSweep` | Not reused: it releases detached attachments' sandboxes, not placements, and runs per attachment. |
| `Gateway.ReleaseOnLoss` / `release_gateway/1` | Not reused: it releases everything on a lost gateway regardless of holder. |
| `Placement.updated_at` | Reused as the lease instead of a new column. |
| `Oban` unique jobs or advisory locks for the holder | Not adopted: the holder is one process per run, and a row timestamp is visible to every slot. |

## Risks / Trade-offs

- [A live record whose sandbox died keeps its room until reconciliation settles it] → Reconcile's `mark_absent/3` settles it within one interval once listing works (D6).
- [A holder process stalled for the full lease loses its placement while its run continues] → 90 s with renewal every 30 s; the run itself still holds its cgroup limit, so overcommit lasts until it ends.
- [The recount races a writer that skips the gateway lock] → all three writers take it today; a new one must too.

## Migration Plan

1. Land in Lagrange with the ex_sandbox pin bump; Axonn and Reelsberry take it through their pins.
2. On a host with stale placements, the first reconciliation after deploy releases those whose records are settled; records still `running` with nothing behind them settle on that same run once listing works, and are released on the next.
3. Rollback: the previous release ignores the `updated_at` lease and the sweep; nothing to undo in data.
