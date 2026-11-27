## Why

`Gatehouse.OpenSpec.Roadmap.build/3` loads the openspec tree itself on every call (`packages/gatehouse_openspec/lib/gatehouse/open_spec/roadmap.ex:37`, `Tree.load(root, settings)`), and the loop's opening reads the same tree again at three places of its own (`packages/lagrange_loop/lib/lagrange/loop/opening.ex:104`, `:141` and `:195` on `origin/lane/wavefix-1126` at `ce9bd8d35`; `Opening` is not on `origin/main` yet). One opening therefore reads every change directory several times. Under load that cost decides the test: `OpeningTest` scenario `coding-loop/FR-693/S3` (`packages/lagrange_loop/test/lagrange/loop/opening_test.exs:156` on the same lane) timed out at 78 s on a loaded seat, and at 60000 ms in the wavefin-1127 gate run aff1. See design.md, Evidence.

## What Changes

- **`Roadmap.build` takes a loaded tree (`coding-loop/FR-1581`).** A `tree:` option makes `build/3` use that tree and skip `Tree.load`. Without it nothing changes.
- **`Opening.build` reads the tree once.** It loads the tree once and passes it to every helper and to `Roadmap.build`.

## Non-Goals

- The roadmap's graph, waves and rows: unchanged.
- The `Tree` cache across calls or processes: not added.
- Callers of `Roadmap.build` other than the opening (`ready.ex`, `status.ex`, `graph_check.ex`, the roadmap task): unchanged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1581` (added).

## Metric

- `Tree.load` calls per `Opening.build`: 4 or more today (three in `opening.ex` plus the one inside `Roadmap.build`). Target 1.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/roadmap.ex` and `packages/lagrange_loop/lib/lagrange/loop/opening.ex` (the second once its lane lands).
