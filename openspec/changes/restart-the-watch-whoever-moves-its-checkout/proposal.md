## Why

On 2026-11-29 RESHER main was hotfixed to e1aa85de, whose `mix.lock` pins Lagrange 555b553c2. The RESHER loop checkout `/home/dev1/loops/resher` moved to e1aa85de, but `deps/lagrange` stayed at c03a645e9 and the watch BEAM kept running the old pin. `coding-loop/FR-319` did not fire; the orchestrator ran `mix deps.get` and restarted `lagrange-loop-resher.service` by hand at about 10:05Z.

`Lagrange.Loop.Pin.advance/4` compares pins only when the watch itself fast-forwards its base: its `with` matches `{:behind, _upstream, up}` from `Git.pending/2` and every other result advances with no check (`packages/lagrange_loop/lib/lagrange/loop/pin.ex@ebcc9d8f7:68`, `:73`). A checkout another path moved (a person, a hotfix script, `Lagrange.Loop.Land.follow/3` later in the same tick, `packages/lagrange_loop/lib/lagrange/loop/land.ex:169`) is already at its upstream, so the next tick sees `:ok` and never compares. The running pin is read lazily on the first compare (`packages/lagrange_loop/lib/lagrange/loop/pin.ex@ebcc9d8f7:42`), so a first compare after such a move reads the new lock and takes it for the running code. See design.md, Evidence.

## What Changes

- **The watch follows the checkout's own pin (`coding-loop/FR-1940`).** On every tick, after its own move or none, `Pin.advance/4` reads the pin of the checkout's `mix.lock` and compares it with the pin of the running code (`packages/lagrange_loop/lib/lagrange/loop/pin.ex:80`). When they differ it keeps the `pin:<branch>` item, runs `mix deps.get` and exits 75; a failed `deps.get` holds the tick with the item and the command's last lines, and the next tick tries again. Every tick reads the running pin, so the first tick after start records it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-watch`: `coding-loop/FR-1940` (added). It refines `coding-loop/FR-319`.

## Non-Goals

- Reading the running pin from `deps/lagrange` or the build. Mix refuses to start the watch on a lock its deps do not match, so the lock read at start is the running code.
- Moving the checkout back on a failed `deps.get`. The watch did not move it and does not know the commit the mover wanted; holding the tick keeps the old code from reading the new settings.

## Metric

- Hand restarts of a loop watch after a checkout moved onto a new pin: 1 on 2026-11-29. Target 0.

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/pin.ex`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/watch_pin_test.exs`.
