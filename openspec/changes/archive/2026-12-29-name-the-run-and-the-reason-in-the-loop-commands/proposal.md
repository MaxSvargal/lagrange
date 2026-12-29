## Why

The owner, 2026-12-06 (translated): "all of the orchestrator's routine goes into the platform or into the steward". Three outputs of `mix lagrange.loop` make whoever acts on them, the steward or the orchestrator, look something up by hand: the inbox names no id that `answer` takes, the watch's line of blockers is cut, and `resume` cannot say why (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1106`; see `## Evidence`).

## Evidence

Measured by the orchestrator on 2026-12-06:

- `mix lagrange.loop inbox` printed the loop id, not the run id that `mix lagrange.loop answer` takes (`Decide.run_for/2`, `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:2483`); each answer needed a second lookup. The inbox line is `addressee kind change task reason evidence` (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1139`), and its withdrawn line names the loop (`lagrange.loop.ex:1129`).
- The watch's journal line that names the blockers of the waiting changes was cut near 1 KB, so the blockers past the cut were unseen.
- `mix lagrange.loop resume` takes no `--reason`, while `pause` does (`coding-loop/FR-436`); a resume leaves no why in the hold's history.

## What Changes

- **Every inbox line leads with the id `answer` takes (`coding-loop/FR-2063`).** An ask line starts with its run's short id; an item line with no run starts with the item's short id, which `decide` takes. A loop id is printed only after the label `loop`.
- **The watch's blockers are never cut (`coding-loop/FR-2064`).** The watch writes one journal line per waiting change, `CHANGE waiting on BLOCKERS`, each whole; a line that would pass the journal's line limit is written as continuation lines `CHANGE (cont.) ...` that together hold every blocker.
- **`resume` takes a reason (`coding-loop/FR-2065`).** Every form of `mix lagrange.loop resume` takes `--reason TEXT` and records it on the lift of the hold, as `pause --reason` records it on the hold; `status` prints it beside the lift.

## Non-Goals

- Changing what an ask or a blocker says.
- A machine-readable inbox format.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-2063` to `coding-loop/FR-2065`.

## Metric

- Lookups per hand answer: 2 (inbox, then the run id) on 2026-12-06. Target 1.
- Blockers missing from the watch journal: every blocker past about 1 KB on 2026-12-06. Target 0.

## Impact

- `lagrange_loop`: the `inbox` and `resume` commands of `mix lagrange.loop`, `Lagrange.Loop.Watch`'s waiting log, the hold's lift record.
- No migration: the lift's reason goes in the event's existing payload.
