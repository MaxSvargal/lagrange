## Why

The watch has recorded no `base_red` and no `base_green` event since 2026-11-16, so a `red_base` item opened before then never closes, and a red base after then opens none (MEASURED 2026-11-22 on dev1). `Lagrange.Loop.Health.red/3` (`packages/lagrange_loop/lib/lagrange/loop/health.ex:63`, `coding-loop/FR-274`) records a transition only when `Status.red_main/1` (`packages/lagrange_loop/lib/lagrange/loop/status.ex:137`, `coding-loop/FR-238`) changes, and that reads one file, `lagrange-green-failed`, through the checkout's `origin` as a local directory. The base verdict the platform already keeps, the verdict stream's `green-full` rows (`deployment/FR-359`), is not read.

## Evidence

- 2026-11-22, dev1: the newest `base_red` or `base_green` event in the loop store is from 2026-11-16; stale `red_base` items from before then are still open in the orchestrator's inbox.
- `red_main/1` returns `nil` whenever `origin` is not a readable local directory or the file is missing, and `Health.red/3` then records nothing unless the last event was a `base_red`. So a checkout whose `origin` is a URL, or a mirror the loop account cannot read, silently stops both events.
- The marker is written only by the nightly `lagrange-green` proof (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green`) and removed on its next pass; a red between nights, or a night the proof did not run, leaves the watch's view unchanged.
- A `red_base` item is keyed `red:SHA` and closes only on a `base_green`, never when `green` has moved past its sha.

## What Changes

- **The watch reads the base verdict from the verdict stream.** At each tick the watch takes the newest `green-full` and `green-move` rows for the mirror's `main` from the verdict stream (`deployment/FR-359`), and the marker file only when the stream has no row; it records `base_red` and `base_green` on each change of that verdict (`coding-loop/FR-274`, modified; `coding-loop/FR-238`, modified).
- **A watch that cannot read the verdict says so.** When neither the stream nor the marker can be read, the watch records one `base_unknown` event and `status` shows `base verdict unknown: REASON`, instead of recording nothing.
- **A stale red item closes.** An open `red_base` item closes when `green` is at or past its sha, or when the base's newest verdict is green, with the reason in the close.

## Non-Goals

- Changing when or where the nightly proof runs.
- Changing `red_minutes` or what the item says.

## Capabilities

### Modified Capabilities

- `landing`: `coding-loop/FR-274` and `coding-loop/FR-238` read the verdict stream first.

## Open questions for the person

- Which of the three readings above stopped the events on dev1 since 11-16 (an `origin` that is not a local directory, an unreadable mirror, or no nightly proof)? The first task of the change finds it on dev1 and records it here; the change covers all three either way.

## Impact

`packages/lagrange_loop` (`Lagrange.Loop.Health`, `Lagrange.Loop.Status.red_main/1`, the verdict stream reader `Lagrange.Loop.Verdicts`).

## Consumers

- The Lagrange and RESHER loops on dev1, whose `red_base` items have been stale since 2026-11-16: they close once the base is green (`packages/lagrange_loop/lib/lagrange/loop/health.ex`).
  Cost: one verdict stream read per tick.
  Escape hatch: `loop: [health: [red_minutes: nil]]` opens no item, as now.
- Axonn's loop on host 217, which runs the same nightly proof: its red base shows the same day (`packages/lagrange_loop/lib/lagrange/loop/status.ex`).
  Cost: the same.
  Escape hatch: the same.
