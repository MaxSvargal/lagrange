## Why

The systemic review of 2026-12-19 (test-architecture defects D1 to D3) found that a fault drill can touch a live loop: it injects and reads through whatever repo the mix task opened, it never compares the OS user with the copy's, and it misses an alert that was already open.

- `packages/lagrange_loop/lib/lagrange/loop/drill.ex:69` guards `profile.database` against the live list, then creates a Loop, TaskRun, Hold and Event through the default repo, which is the invoker's.
- `checker_stopped` and `disk_floor` run as whoever invokes the drill.
- `observe` counts only alerts inserted after the injection, so a fault whose key is already open reads "not detected".

## What Changes

- **`coding-loop/FR-10314`: a drill refuses unless the OS user is the profile's user and its own repo answers on the profile's database; every fault, event and poll of the drill runs on that repo, never the default one; an alert open when the fault goes in counts as detected at the injection.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-10314 (added).

## Non-Goals

- The vitals keep reading the loop's default repo: they report the live loop.
- Observing by `updated_at` or reopen events: an open alert and a close after the injection are what the loop records.

## Metric

- Drill faults landing in a live loop's database or host: 0.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/drill.ex`, `drill_repo.ex`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/drill_test.exs`.
