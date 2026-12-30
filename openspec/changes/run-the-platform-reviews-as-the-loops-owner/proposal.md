## Why

`lagrange-review-daily` and `lagrange-review-weekly` failed on each run from 2026-12-14 to 2026-12-29. The inbox got one
item per day, `report not written`, sixteen in all, and none said why. Three faults stood behind it:

- The units ran as the steward. That account holds no agent sign-in, so the reviewer's session could not start (inferred:
  the units ended with status 1 and left only the `.json` of the figures, all of them empty).
- `Lagrange.Loop.Review` (`packages/lagrange_loop/lib/lagrange/loop/review.ex:60`) threw the session's error away, so neither the item nor the output named it.
- The output went to the journal, which neither the loops' owner nor the steward may read.

The figures were empty for the same reason as the first fault: they are read by the checkout's path, and the steward's
checkout is not the one the loops record.

## What Changes

- **`deployment/FR-12265`: the review units run as the loops' owner and log to a file its group reads.** They run from the
  owner's checkout, write under `_loop/reviews`, and the health unit reads the reports there and names the log.
- **`coding-loop/FR-12433`: a review without a report says why, in one item.** The item's reason and the last line of the
  output hold the session's error. A later miss takes the place of the earlier one; an item with a report stays.

## Consumers

- The orchestrator: one item with a cause in place of one per day with none.
- The person who reads the daily report, which exists again.

## Non-Goals

- An agent sign-in for the steward: a second account to hold and renew, for a job the loops' owner can do.

## Metric

- Age of the newest `/home/OWNER/loops/_loop/reviews/daily/*.md`: none since 2026-12-14. Target: under 26 hours.
- Open `review` items without a report: 16 on 2026-12-29. Target: at most one per kind.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-12265`.
- `coding-loop`: adds `coding-loop/FR-12433`.

## Impact

- `lagrange_host`: the `loop_host` role's review and health units, `tasks/steward.yml`, `defaults/main.yml`. It takes effect
  with the next converge of the loop host.
- `lagrange_loop`: `Lagrange.Loop.Review`, `Lagrange.Loop.Turn.Review`, `mix lagrange.loop review` and `health --reviews`.
