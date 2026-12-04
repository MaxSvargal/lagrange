## Why

`tell-a-caller-when-its-signal-missed-the-run` and `configure-flows-as-rows-over-coded-steps` left four gaps around signals, reported by their lanes on 2026-11-05:

- **Platform signals drop every refusal silently.** `Lagrange.Engine.Run.Changes.NotifyParent` (`notify_parent.ex:19`) and `Lagrange.ModelAccess.Media.signal/1` (`media.ex:425`, called at `:140` and `:156`) discard the answer of `Signals.child_finished/1` and `Lagrange.Engine.signal/4`. `{:error, {:run_finished, state}}` is normal there, but any other error vanishes too, and `NotifyParent`'s moduledoc says "a refused signal is logged", which it is not. A parent that never hears its child stays waiting with nothing in the logs.
- **`engine/FR-572`'s race test does not tell the right fix from a wrong one.** Its D4: the variant that re-reads the run after the engine call "also answers `:run_finished` in this window; its own defect, a false refusal for a signal written just before the run ended, lies ... outside `engine/FR-572`'s scenarios". A caller told "refused" for a signal the run took would send it again.
- **The engine test kit leaves a run's listener jobs undrained.** A run's ending emits `run_completed` and its siblings (`engine/FR-559`); a product listener delivered by `AshOban.Signals` queues one `:effects` job per run. `Lagrange.Engine.Test`'s drive drains `[:stages, :run_reconcile, :experiments]` and jobs naming the run (`test.ex:49`, `:620`), so the listener never runs in a product's test and the test passes without it.
- **The upgrade notice merges two calls on one line.** `Upgrade.call_sites/2` collects `{path, line}` with `uniq: true` (`upgrade.ex:408`; that change's D5: "Two calls on one line share one notice"). The notice reads as one call; a person fixes one and the second stays.

## What Changes

- **A refused platform signal is logged.** `:run_finished` at debug with the run and its state; any other refusal at warning with telemetry `[:lagrange, :engine, :signal, :refused]`, naming the sender, the run and the reason.
- **A signal written before the end is acknowledged.** A new scenario places the run's end after the signal's write commits and before the call returns; the call answers `:ok`.
- **A drive runs the run's listener jobs.** After the run ends, the drive drains the jobs its terminal signals queued, so a product's listener runs inside the test that drove the run.
- **A notice names how many calls a line holds.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: `engine/FR-593` (acknowledged when written), `engine/FR-594` (refusals logged), `engine/FR-595` (the drive runs listener jobs).
- `platform`: `platform/FR-212` (a notice counts the calls on its line).

## Impact

- `lagrange_engine`: `Run.Changes.NotifyParent`, `Flow.Signals`, `Lagrange.Engine.Test` (drive).
- `lagrange_model_access`: `Media.signal/1`.
- `lagrange_kernel`: `Lagrange.Product.Upgrade.call_sites/2` and `notice_calls/3`.
- Products: tests that drove a run now also run its listeners; a test that relied on a listener not running fails and names the listener.

## Non-Goals

- Retrying a refused signal. A finished run takes nothing, by `engine/FR-572`.
- Draining unrelated `:effects` jobs. Only jobs the driven run's terminal signals queued.
- Changing `platform/FR-141`'s notice text beyond the count.

## Assumptions

- Telemetry is the platform's existing event shape; no new metric store.
- A listener job is attributable to a run by its signal's `run_id` argument.

## Consumers

- Axonn: child flows and media jobs log refusals; its flow tests run their listeners. Reelsberry: media jobs. RESHER: its listener tests (change 151).

Cost: two log calls and one telemetry event, one test seam, one drain filter, one count.
Escape hatch: a product test that must not run listeners passes `listeners: false` to the drive, which logs that it skipped them.
