## Why

Six loop tests were red on a loaded seat. Three of them waited by wall clock: a turn that had to start within 5 s, a unit that had to stop within 2 s, and a profile that named no database, so each read of it probed localhost for 2 s and `setup` then started Docker (`packages/lagrange_loop/lib/lagrange/loop/database.ex:28`). The other three are red on an idle seat too. One of them found a fault: a run that `stop` parks still holds its change, so `resume --change` starts nothing (`packages/lagrange_loop/lib/lagrange/loop/tasks.ex:118`, since the pick reads the waiting runs, 2026-12-21).

## What Changes

- **`testing/FR-12276`: a loop test waits for the event it is about**, not for a time in which the event should come.
- **`coding-loop/FR-12423`: a stopped loop's parked run holds nothing.** The hold and the claim are what keep the watch off, as `coding-loop/FR-396` and `coding-loop/FR-397` say. A change whose hold is lifted and whose claim is free starts again.
- Two tests of `coding-loop/FR-526` follow later requirements: a red in a file the run did not touch is main's (`coding-loop/FR-10187`), and a prompt quotes the rules that stopped recent tasks (`coding-loop/FR-1983`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-12276` (added).
- `coding-loop`: `coding-loop/FR-12423` (added).

## Non-Goals

- Other tests with a time bound: `design.md`, Risks.
- A longer bound, a sleep or a quarantine row.

## Metric

`loop_tests_red_on_a_loaded_seat_and_green_on_an_idle_one`, baseline 3 of the 6 named on 2026-12-29, target 0. Read from the seat runs of the four test files. Falsified if one of them is red on a seat over its load and green on the next run of the same tree.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Inbox.holding/1`, read by `Lagrange.Loop.Tasks.takeable/4` and by the watch's in-progress changes; four test files.
