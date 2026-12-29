## Why

On 2026-12-06 four Axonn changes sat in progress on the 217 watch with no
live run for over a day. Each newest loop had ended `failed` before its
first task: a cold or seeded slot failed to prepare (`prepared` with
`status: failed`, exit 20). `Lagrange.Loop.Failures`
(`packages/lagrange_loop/lib/lagrange/loop/failures.ex`) retries a failed
change only while it is `approved`, so a change that had already ticked a
task got one orchestrator item and no retry, and a failed preparation read
as a failure on the change's merits (`## Evidence` in the design).

## What Changes

- The watch reads the failure heads of `in-progress` changes as it does
  for `approved` ones, so a failed in-progress change is retried or parked
  by the same rules (`coding-loop/FR-665`, `coding-loop/FR-570`).
- A `prepared` event with `status: failed` makes the loop's failure
  `transient`: the slot or the host failed, not the change.

## Impact

`Lagrange.Loop.Watch`, `Lagrange.Loop.Failures`. No setting, no data.
