## Context

`split-the-watch-by-responsibility` moves the watch's sections into five modules, with delegates on `Watch` and no test edits. It does not change the tick's shape: `read_base/4` and `ticked/3` call each pass in turn and thread values (the rows, the claims, the asks) by hand. This change runs after it, on the moved code, and gives the tick one shape.

## Evidence (MEASURED 2026-12-09)

- `wc -l packages/lagrange_loop/lib/lagrange/loop/watch.ex`: 3644. 2054 on 2026-11-24 (`split-the-watch-by-responsibility/design.md`).
- Passes called from `read_base/4` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:126-183`): 8. From `ticked/3` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:187-300`): about 20.
- `split-the-watch-by-responsibility` targets `watch.ex` under 800 lines. Against 3644 lines, its task 1.4 will miss that target unless the passes leave too. Task 1.1 here re-measures after it lands.

## Decisions

- **D1. One callback over a context map.** `run(ctx) :: ctx` lets a pass read what earlier passes produced (the rows, the claims) and add its own, which is what the tick threads by hand today. A pass that only acts returns `ctx` unchanged.
- **D2. The order is a list in code.** The order carries meaning (claims tend before limits read them), so it stays explicit and fixed. A seam test pins it.
- **D3. Adapters over existing modules.** A pass that already lives in its own module (`Land.follow/3`, `EffectCheck.tick/3` and others) gets a few-line adapter, not a move. Only passes still written in `watch.ex` move.
- **D4. Held base ends the tick early.** `read_base/4` returns `Pin.held/2` when the base or settings are held. The reduce uses `Enum.reduce_while`, and the base pass halts with the held summary, as today.
- **D5. Stand compatibility.** Only `Watch.tick/2` and its options are public to the stand, and neither changes.

## Risks / Trade-offs

- [A pass reads a value an earlier pass threaded under another name] -> the full package suite with unchanged counts, and the order test of D2.
- [The context map hides what a pass needs] -> each pass's `@moduledoc` names the keys it reads and adds, and its seam test builds only those.
