## Context

The four costs and their numbers are in `proposal.md` (`## Evidence`). Each fix sits in the code that causes the cost: the as-user script of `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex`, the claim of `lagrange-lane-gate`, the server of `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex`, and the run env of `lagrange-lane-gate`.

## Decisions

- **D1. Remove the deps copy, add nothing in its place.** The slot's `deps/` is already group-writable by the loop group (10,916 of 10,925 files on 178), and `coding-loop/FR-514` restores group write after each turn. A copy per turn only moves ownership between pool accounts.
- **D2. Prefer a seat by its lock, not copy a build between seats.** `deps/.lock-hash` already names the lock a seat fetched for (`deployment/FR-1619`); reading it costs nothing. A build copied between seats carries its first clone's paths in Mix's manifests.
- **D3. The socket the server mounts is read from the server.** The probe asks `docker inspect` for the mount, so two runs with different `XDG_RUNTIME_DIR` or `TMPDIR` reach one shared server the same way. A server started before this change, or a host where the socket does not answer (Docker Desktop), falls back to TCP.
- **D4. The lane-gate run reuses the prepush budget.** `testing/FR-1478` already turns `GATEHOUSE_BUDGET_CORES` and `GATEHOUSE_RUN_WEIGHT` into `+S`; the lane gate passes them as `lagrange-prepush` does, from `lagrange_loop_lane_gate_budget`.

## Risks / Trade-offs

- A Mix step that overwrites a file under `deps/` another pool account owns and then sets its mode fails with "not owner"; the copy hid that. Fetched dependency sources are not written by a compile, and a refetch replaces whole directories, which group write allows.
- A row `ERL_AFLAGS` with `+S` keeps winning over the budget (`testing/FR-1284/S2`).

## Forward review

### Related changes

`refuse-or-repair-another-accounts-files-in-a-loop-slot` (FR-1979 rewritten there), `make-the-check-host-judge-each-tree-once` (FR-1681), `relieve-the-loop-host-under-load` (overflow, busy-wait: not touched).

### Options

Two-way door: each part reverts alone; the claim order, the socket mount and the budget env leave no state behind. Per-account deps copied once per lock (still a copy, and one per account); a shared deps directory per pin under `_loop/warm` (moves Mix's deps path, larger change); host networking for the container (rootless Docker's host network is its own namespace, so it does not reach the host).

### Load and time budget

Removes a walk and copy of about 11,000 files per turn, a full dependency compile per run on a stale seat, and the rootlesskit and `docker-proxy` relay of every test query.

### Complexity

Claim: four passes over at most the seat count, one file read each. Probe: one `docker inspect` per server probe.

### Resource bounds

One socket directory per test server name under `XDG_RUNTIME_DIR`, a few bytes each.

### Recursion and re-entry

None: the claim passes stop at the first seat taken; the probe tries the socket once, then TCP once.

### Failure and degraded mode

No socket, an unanswering socket or a failed `docker inspect`: TCP as before. No `mix.lock` in the bundle: the lock test is skipped.

### Security and tenancy

The socket directory is the account's own; PostgreSQL's socket is the server's local `trust` entry, reached only by the account that owns the runtime directory. Test databases only.

### Public interface

`LagrangeTestKit.Database.socket_dir/1` and `socket_opts/1` (internal, `@doc false`); the run URL may carry `socket=`. `lane-gate-REPO.env` gains `LANE_GATE_LIGHT_WEIGHT` and `LANE_GATE_HEAVY_WEIGHT`.

### Observability

The lane-gate line names the seat as before; the run's `+S` shows in `ps`.

### Second and third step

Drop the row `+S 8:8` from the fleet file on 178 and 130 once the budget is live; measure `docker-proxy` CPU after one `resher` precommit.
