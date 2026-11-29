## Context

`Lagrange.Loop.Watch.tick/2` calls `Pin.advance(root, base, Git.pending(root, base), opts)` before it reads the base's settings (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:92`). `Pin.running/2` gives the pin of the running code: the `:pin` option, or the root's `mix.lock` read once and kept in `:persistent_term`.

## Evidence

- Found by the orchestrator on 2026-11-29 (lane brief rsstart-1129): after the hotfix of RESHER main to e1aa85de (Lagrange pin 555b553c2) the loop checkout moved to e1aa85de, `deps/lagrange` stayed at c03a645e9, the watch kept running the old pin, and no exit 75 came; the orchestrator ran `mix deps.get` and restarted the service at about 10:05Z.
- `packages/lagrange_loop/lib/lagrange/loop/pin.ex@ebcc9d8f7:68`: the compare runs only for `{:behind, _upstream, up}`; `:73` advances every other pending result unchecked.
- `packages/lagrange_loop/lib/lagrange/loop/git.ex:100`: `pending/2` answers `:ok` for a checkout already at its upstream, which is what a checkout moved by another path is.
- `packages/lagrange_loop/lib/lagrange/loop/land.ex:169`: `Land.follow/3` moves the local base after `Pin.advance/4` within the same tick.
- `packages/lagrange_loop/lib/lagrange/loop/pin.ex@ebcc9d8f7:42`: the running pin is read at the first compare, not at start.

## Decisions

- **D1. Compare the checkout, not the move (FR-1940).** After `Git.advance/3`, `Pin.advance/4` reads the pin of the working tree's `mix.lock` and compares it with `Pin.running/2`. One rule covers every mover: the watch's own fast-forward, `Land.follow/3`, a person or a script.
- **D2. Read the running pin every tick.** The compare runs on every tick, so the first tick after start, which `watch` runs at once, records the running pin before anything moves the checkout.
- **D3. Same item, same exit.** The item is `pin:<branch>` and the exit is 75, as in `coding-loop/FR-319`, so the service restart path and the first-tick close (`Pin.settled/1`) need nothing new. A failed `deps.get` returns `{:held, {"mix.lock", reason}}` and leaves the checkout where its mover put it.

## Risks / Trade-offs

- [A person moves the checkout by hand on purpose and does not want a restart] -> the restart runs the code the checkout pins, which is what the service would run after any restart anyway.
