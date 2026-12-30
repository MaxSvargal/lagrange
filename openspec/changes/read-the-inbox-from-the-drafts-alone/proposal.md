## Why

`mix lagrange.loop inbox` is the orchestrator's most frequent call and took over 100 s on the loaded loop host
(2026-12-29). To print about thirty rows it did the work of a watch tick:

- it checked out HEAD by force into the worktree the running watch reads;
- it built the roadmap of the whole tree, archive and specs included. `Tree.load` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/tree.ex:52`) alone took 26.5 s under load 66 to 90;
- for that roadmap it scanned all 3816 source files for module names, uncached, since the tree was a view and not the
  command's own root: 24.9 s to 48.4 s;
- it withdrew the runs the picker skips, which the watch does at each tick;
- it asked the store for the addressee of each ask, one query per ask.

`status` repeated the withdrawals too.

## What Changes

- **`coding-loop/FR-12418`: `inbox` reads the open changes and the store, and changes nothing.** Its approval rows come
  from the planned drafts' own files, and one query gives every addressee.
- **The scan of defined modules is kept by content for every checkout**, so a view, a lane and the watch share it.
- **`coding-loop/FR-248` (modified): the watch tick alone withdraws.** `status` and `inbox` only read.

## Consumers

- The orchestrator, on each look at the inbox.
- The watch and the gates, whose roadmap of a view no longer scans every source file.

## Non-Goals

- The time `mix` takes to start: `run-the-loop-cli-from-a-build-a-landing-swaps` covers it.
- `brief` and `approve`, which need the whole roadmap.

## Metric

- Seconds of `mix lagrange.loop inbox` on the loop host after its start, on a warm cache. Over 100 with the start on
  2026-12-29. Target: under 5.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-watch`: adds `coding-loop/FR-12418`, modifies `coding-loop/FR-248`.

## Impact

- `lagrange_loop`: `mix lagrange.loop inbox`, `status` and the answer to a cause; `Watch.drafts/2`, `Decide.addressees/2`.
- `gatehouse_openspec`: `Tree.changes/2`, `Roadmap.awaiting/2`; `ScenarioLinks.definitions` loses its cache argument.
- With the watch stopped, a stale ask stays listed until its next tick.
- `coding-loop/FR-738` names `status` and `inbox` as well; SCR-001 of `close-every-ask-its-run-can-no-longer-take`
  proposes the same correction there.
