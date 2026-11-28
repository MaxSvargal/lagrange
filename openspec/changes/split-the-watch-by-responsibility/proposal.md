## Why

`packages/lagrange_loop/lib/lagrange/loop/watch.ex` is 2054 lines on
`main` at `526adf831` (2026-11-24), the second largest module of the
package after the runner. In one module it drives the tick
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:75`), runs two daily
passes (`gate_spend/2` at `packages/lagrange_loop/lib/lagrange/loop/watch.ex:275`,
`prompt_adherence/2` at `:314`), holds the start rule, a pure function of
rows and context (`decide/2` at `packages/lagrange_loop/lib/lagrange/loop/watch.ex:398`,
`rank/1` at `:584`, about 500 lines with their helpers), reads the base
and its view (`read/2` at `:910`, `view/3` at `:971`), reconciles ended
and orphaned loops (`ran/...` at `packages/lagrange_loop/lib/lagrange/loop/watch.ex:1123`
to `unit_failure/...` at `:1589`, about 480 lines), and launches loops and
answer deliveries (`launch/...` at `:1704` to `start_delivery/3` at `:1916`).

The cost is collision and reading: 48 open changes cite `watch.ex`, 46
of them approved, and 79 commits on `main` touched it in the 30 days to
2026-11-24. Lanes on the start rule, the orphan pass and the launch edit
one file, and a reader of the start rule scrolls past systemd code.
`split-the-runner-by-responsibility` does this for the runner and names
no plan for the watch.

## What Changes

- `Lagrange.Loop.Watch` keeps the tick and its `summary/1`, the process (`run/...`, `init/1`,
  `handle_*`, `on_sigterm/0`, `run_started/3`), `live/...`, `slots/...`,
  `paused/1` and `watching?/1`, and one-line delegates for every public
  function that moves, so every caller and test is unchanged.
- `Lagrange.Loop.Watch.StartRule` holds `decide/2` and `rank/1` with
  their helpers, and `order/1`, the start order. It calls no store, git
  or system command.
- `Lagrange.Loop.Watch.Daily` holds `gate_spend/2` and
  `prompt_adherence/2`.
- `Lagrange.Loop.Watch.Base` holds `read/2`, `view/3`, `approved/1`
  (it reads the tree, then ranks through `StartRule`) and the claim
  reads.
- `Lagrange.Loop.Watch.Ended` holds the orphan, stall, crash and
  person-red passes over ended loops.
- `Lagrange.Loop.Watch.Launch` holds the launch of a loop, a plan run and
  an answer delivery, calling `Lagrange.Loop.Units` for the unit.
- Calls run one way: `Watch` -> `Base`, `StartRule`, `Ended`, `Launch`,
  `Daily`; none of them calls `Watch`.

## Non-Goals

- No behaviour change, no renamed event, no new option. Not a line of a
  test changes.
- No change to the tick's order of passes or to `decide/2`'s context map.
- No change to any other module of `lagrange_loop`; the unit calls move
  first in `run-and-read-loop-units-through-one-module`.

## Impact

- `lagrange_loop`: `watch.ex` and five new files under
  `lib/lagrange/loop/watch/`. No test file changes.
- Later changes edit different files: start-rule changes edit
  `StartRule`, orphan and crash changes edit `Ended`, unit start changes
  edit `Launch`.
