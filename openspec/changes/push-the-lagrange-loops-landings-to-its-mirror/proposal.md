## Why

On 2026-11-23 the Lagrange loop on `dev1` landed
`bind-drawn-pages-to-the-generated-backend` (loop `f2e83eb6`, merge
`717f32497`) on its local `main` and pushed nothing. The loop's `landed`
event reads `"pushed": false`. The mirror never got the four commits. Other
landings moved the mirror on, so from 18:42 that day the two sides
had diverged, and every tick since has logged "base main diverged". The
loop starts work from a base that stays at 717f32497, 314 commits behind
the mirror on 2026-11-25.

- **The push is off in Lagrange.** The landing reads `loop: [push:]`
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:779`), whose default
  is `nil` (`packages/lagrange_loop/lib/lagrange/loop/config.ex:139`), and
  Lagrange's `loop:` section does not set it (`./.gatehouse.exs:181`). With no
  push, `publish/5` only moves the local ref
  (`packages/lagrange_loop/lib/lagrange/loop/land.ex:195`) and the runner's
  own push returns false
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:885-891`). RESHER's
  row sets `RESHER_LOOP_PUSH`, which its `.gatehouse.exs` reads; Lagrange
  has no such switch.
- **The signal does not publish.** `coding-loop/FR-318` did open a
  `diverged:main` item for the orchestrator at 15:42 UTC, and it is still
  open. `wake-the-orchestrator-when-local-main-is-ahead-of-the-mirror`
  (`coding-loop/FR-595`) would open an item one tick after the landing, but
  by its design it never pushes, and it names no landing setting.
- **Turning the push on alone would lose or waste work.** `follow/3` moves
  the base to `origin`'s commit with no ancestry check
  (`packages/lagrange_loop/lib/lagrange/loop/land.ex:160-169`), so it would
  drop the stranded commits; `coding-loop/FR-596` of the change above guards
  that. With the guard in place, a local base that `origin` lacks makes the
  leased push fail, `publish/5` reads it as `:moved`
  (`packages/lagrange_loop/lib/lagrange/loop/land.ex:186-192`), and
  `attempt/7` grades the same branch up to five times
  (`packages/lagrange_loop/lib/lagrange/loop/land.ex:125-141`). The last
  prepush of this landing took 1185 seconds.

## What Changes

- **Lagrange's loop pushes on its host (`coding-loop/FR-892`).** The
  `loop:` section reads `LAGRANGE_LOOP_PUSH`, and the host row sets it.
- **A landing onto an unpublished base stops before the gate
  (`coding-loop/FR-893`).** It returns a push error that names both
  commits, so the run parks on an item at once instead of grading five times.

## Non-Goals

- Handing the loop's landings to the train: the owner chose a direct push
  on 2026-11-25 (design D4).
- Publishing commits already stranded. A merge into `origin/main`
  (lane/loopsync-1125) carries 717f32497.
- A remote other than `origin`, or `push` in the host profile:
  `coding-loop/FR-215` of
  `let-a-product-run-its-own-development-through-the-loop`.
- Any push from a machine whose `origin` is not a local path
  (`coding-loop/FR-685` refuses it).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `coding-loop/FR-892` and `coding-loop/FR-893` (added).

## Metric

- Loop landings on the loop host recorded with `"pushed": false`: 1 of 1
  since 2026-11-10 (the events table, read on 2026-11-25). Target 0.
- Prepush runs spent on a landing whose base cannot be published: up to 5
  by the code above, not observed. Target 0.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Land`.
- `ops`: one test of the repository's `.gatehouse.exs`.
- The `env` of Lagrange's row on the loop host, which a person sets and
  converges after this change lands.
