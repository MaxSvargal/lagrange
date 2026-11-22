## Why

The watch has recorded no `base_red` and no `base_green` event since 2026-11-16, so a `red_base` item opened before then never closes, and a red base after then opens none (MEASURED 2026-11-22 on dev1). `Lagrange.Loop.Health.red/3` (`packages/lagrange_loop/lib/lagrange/loop/health.ex:63`, `coding-loop/FR-274`) records a transition only when `Status.red_main/1` (`packages/lagrange_loop/lib/lagrange/loop/status.ex:137`, `coding-loop/FR-238`) changes, and that reads one file, `lagrange-green-failed`, through the checkout's `origin` as a local directory. The base verdict the platform already keeps, the verdict stream's `green-full` rows (`deployment/FR-359`), is not read.

## Evidence

- 2026-11-22, dev1: the newest `base_red` or `base_green` event in the loop store is from 2026-11-16; stale `red_base` items from before then are still open in the orchestrator's inbox.
- `red_main/1` returns `nil` whenever `origin` is not a readable local directory or the file is missing, and `Health.red/3` then records nothing unless the last event was a `base_red`. So a checkout whose `origin` is a URL, or a mirror the loop account cannot read, silently stops both events.
- The marker is written only by the nightly `lagrange-green` proof (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green`) and removed on its next pass; a red between nights, or a night the proof did not run, leaves the watch's view unchanged.
- A `red_base` item is keyed `red:SHA` and closes only on a `base_green`, never when `green` has moved past its sha.

## What Changes

- **The watch reads the base verdict from the verdict stream.** At each tick the watch takes the newest finished `green-full` row of the repository for a commit on the base from the verdict stream (`deployment/FR-359`), and the marker file only when the stream has no such row; it records `base_red` and `base_green` on each change of that verdict (`coding-loop/FR-274`, modified; `coding-loop/FR-238`, modified).
- **A watch that cannot read the verdict says so** (`coding-loop/FR-747`). When neither the stream nor the marker can be read, the watch records one `base_unknown` event and `status` shows `base verdict unknown: REASON`, instead of recording nothing.
- **A stale red item closes.** An open `red_base` item closes when `green` is at or past its sha, or when the base's newest verdict is green, with the reason in the close.

## Non-Goals

- Changing when or where the nightly proof runs.
- Changing `red_minutes` or what the item says.

## Capabilities

### Modified Capabilities

- `landing`: `coding-loop/FR-274` and `coding-loop/FR-238` read the verdict stream first and close a red item once `green` passes it; `coding-loop/FR-747` names a verdict the watch cannot read.

## Decisions

Each answer below is the orchestrator's pick under the person's standing grant 13, 2026-11-22.

- **The cause on dev1 is found by task 1.1, not asked.** Which of the three readings stopped the events since 2026-11-16 (an `origin` that is not a local directory, an unreadable mirror, or a marker no nightly pass removed) is the change's first task, run on dev1 before any code; it records the finding under the task and in `docs/agents/measurements.md`. The change covers all three either way; a fourth cause found there becomes an SCR before task 2.1.

## Metric

- Days since the last `base_red` or `base_green` event: 6 on dev1 on 2026-11-22 (since 2026-11-16, MEASURED 2026-11-22). Target: every change of the `green-full` verdict of the base is an event within one tick.
- Open `red_base` items whose sha `green` has passed: counted by task 1.1. Target 0 after one tick.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Health.red/3` (the verdict read, `base_unknown`, the close past `green`), `Lagrange.Loop.Status.red_main/1` and `status --json`, `Lagrange.Loop.Verdicts` (`read/1`, `latest/3`).
