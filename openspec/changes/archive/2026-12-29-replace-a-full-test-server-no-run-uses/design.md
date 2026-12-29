## Context

Every run of an account on a machine shares `lagrange-test-pg` (`testing/FR-020`). The incident and the cause in the code are in `proposal.md`.

## Evidence

Reproduced on 2026-12-23 on own containers of the pinned image with a 300 to 500 MB tmpfs:

- **What fills it.** 25 lanes, each with its own template of about 20 MB, opened and closed one after another on a 500 MB server: 21 templates, 0 run databases, 32 MB free. Of 4 partitions then cloning one built template, 1 succeeded and 3 failed with `53100`. That run's writes took the last bytes. So the databases of a full server are templates but for the clones that came last.
- **Why the last clone stays.** `DROP DATABASE` checkpoints; with 0 bytes free the checkpointer ends in `PANIC: could not write to file "pg_logical/replorigin_checkpoint.tmp"`, the server restarts and every connection closes. The run's own drop at its end failed so, and its database stayed.
- **Why nobody can enter.** The crash recovery removes the `pg_internal.init` files and the next connection writes them again: with no space, `FATAL: could not write init file`. `pg_isready` still answers "accepting connections".

The 70 databases of 178 were not listed; by the same arithmetic (8.0 GB, 120 MB each, room kept for two) about 65 of them are templates.

## Decisions

- **D1. Replace the server, not repair it.** It holds templates and dead runs' databases only, all of which are rebuilt on need. Deleting files under a running server to let a connection in would be a second way to drop a database.
- **D2. "No run is connected" is read from the process titles** in the container's `/proc`. The query for it needs the connection the server refuses. The refusal is read first, so a run cannot connect between the two reads. A read that fails counts as connected.
- **D3. The container is removed by id.** Two runs that find one full server cannot remove each other's new one.
- **D4. The idle watch uses the same count**, in place of its query, so it has no failure to skip.
- **D5. `make_room` runs before a clone too**, and is told the template to keep.
- **D6. A run closes its failed connection before it asks for the server again**, or it would itself be the client that keeps the full server.

## Risks / Trade-offs

- [A live run whose backends a crash closed is not seen as connected] -> it cannot reconnect to a server that refuses for lack of space, so its suite has already failed.
- [Room made at a clone drops a template another lane will need] -> least recently used first; that lane builds it again.
- [`make_room` at 0 bytes free crashes the server as any drop there does] -> room is now made before the space is gone.

## Forward review

### Related changes

- `keep-a-live-run-database-and-fail-a-files-run-with-no-tests` (`testing/FR-9175`): what the reaper may drop; unchanged.
- `retry-a-partition-whose-database-setup-deadlocked`: retries a deadlocked setup; it does not start servers.

### Options

Two-way door: each decision reverts alone and leaves no state. A bigger tmpfs only moves the day it fills.

### Load and time budget

One `docker inspect` per server lookup and one `docker exec df` per clone. While a server refuses: two `docker exec` every 200 ms, at most 60 s.

### Complexity

Four private functions; the idle watch loses its query.

### Resource bounds

One shared server per account as before.

### Recursion and re-entry

The lookup repeats until its 60 s deadline. A replaced server starts empty, so it is not full again.

### Failure and degraded mode

An unreadable refusal or count replaces nothing: the run raises after 60 s as before.

### Security and tenancy

None: test servers only.

### Public interface

None: `shared_server/3`, `clients/1` and `make_room/3` are `@doc false`.

### Observability

The run prints `the test server NAME is full and no run is connected; starting a new one`.

### Second and third step

Report how often that line appears on a gate host.
