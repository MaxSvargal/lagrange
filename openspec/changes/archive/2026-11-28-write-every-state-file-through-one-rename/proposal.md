## Why

The gates and the loop write their state files whole through a temporary file and a rename, about 22 times in `packages/gatehouse/lib`, `packages/gatehouse_openspec/lib` and `packages/lagrange_loop/lib`, and the temporary names disagree:

- a fixed name, `path <> ".tmp"` (`packages/lagrange_loop/lib/lagrange/loop/verdict_react.ex:302`, `packages/lagrange_loop/lib/lagrange/loop/warm.ex:228`);
- the node's pid, `"#{path}.#{System.pid()}.tmp"` (`packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:435`), the same for every writer in one VM;
- a unique integer (`packages/gatehouse/lib/gatehouse/tests/store.ex:96`).

Two writers of one file share a fixed or pid-named temporary. The first rename moves it away, and the second raises `:enoent` or renames the other writer's half-written bytes into place. The loop runs several lanes in one VM, so this is a crash or a torn state file, not a theory.

## What Changes

- `Gatehouse.AtomicFile.write!/2` writes bytes to a path whole: a temporary name unique to the call in the same directory, the directory made first, a rename over the path, and the temporary removed if the write or the rename fails.
- Each temp-then-rename write in `gatehouse`, `gatehouse_openspec` and `lagrange_loop` calls it. A write that renames for another reason (moving a directory aside, as `ops/lib/lanes.ex:230`) stays as it is.
- `Lagrange.Observability.Agent` (`packages/lagrange_observability/lib/lagrange/observability/agent.ex:381`) takes gatehouse only in `:test`, so its fixed `.tmp` name becomes a unique one in place.

## Non-Goals

- `fsync` before the rename. No caller needs the write to survive a power loss: each state file is rebuilt from git or the database.
- Writes in packages that do not take gatehouse at runtime besides the observability agent (hosting, host, storage, model_access).

## Impact

- `packages/gatehouse`: new `atomic_file.ex` and its test; the writes in `bookkeeping`, `events`, `handback`, `heavy_run`, `lane_report`, `source_cache` and `tests`.
- `packages/gatehouse_openspec`: `approve.ex`, `id_reservations.ex`, `land/lock.ex`, `land/store.ex`.
- `packages/lagrange_loop`: `state_reporter.ex`, `turn_slots.ex`, `verdict_react.ex`, `warm.ex`.
- `packages/lagrange_observability`: `agent.ex`.

## Consumers

- RESHER: `.gatehouse.exs` runs the gates and `config/config.exs` runs the loop; parallel lanes no longer race on one temporary file.
  Cost: none, no call change.
  Escape hatch: none needed.
- Axonn: `.gatehouse.exs` runs the gates, as above.
  Cost: none.
  Escape hatch: none needed.
