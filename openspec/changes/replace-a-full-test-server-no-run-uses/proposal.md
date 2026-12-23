## Why

On 2026-12-23 the shared test server `lagrange-test-pg` of check host 178 refused every connection with `FATAL 53100 could not write init file: No space left on device`: its 8.0 GB tmpfs was full, it held 70 databases of about 120 MB, and no run was connected. The first refusal in the kept log is 2026-12-22 21:52Z. Every lane, loop gate and migration build after it failed as if the code were red.

Nothing frees such a server. In `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:1272` and around it, the reaper and `make_room/2` need a connection; the idle watch skips a minute whose `psql` fails, and a gate host runs no idle watch at all (`LAGRANGE_TEST_PG_IDLE_MINUTES=0`, `testing/FR-1498`); a run waits 60 s for the server and raises.

It fills because `make_room/2` runs only before a template is built. It leaves room for one clone, so the templates take the rest of the tmpfs, and the partitions of a run whose template exists clone into what is left.

## What Changes

- **`testing/FR-12196`: a run that finds the shared server refusing connections for lack of space, with no client backend, removes it and starts a new one.** While a run is connected the server stays.
- **The room a template build makes is also made before a clone**, never by dropping the template being cloned.
- **The idle watch counts connected runs from the process titles**, so a full pooled server stops after its 30 minutes too.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: testing/FR-12196 (added).

## Non-Goals

- A larger tmpfs, or a setting for the room kept free.
- Freeing space inside a server that refuses connections: its templates are rebuilt by the runs that need them.
- A full server a run is still connected to: other runs wait for it as today, up to 60 s.

## Metric

- Runs failed on a full shared test server: every run on 178 from 2026-12-22 21:52Z; target 0.

## Impact

- `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex`: `shared_server`, `make_room`, the idle watch.
- `packages/lagrange_test_kit/test/lagrange_test_kit/`: `database_full_test.exs` (new), `database_pool_test.exs`, `database_reap_test.exs`.
- `docs/agents/testing-runs.md`: the shared server's paragraph.
