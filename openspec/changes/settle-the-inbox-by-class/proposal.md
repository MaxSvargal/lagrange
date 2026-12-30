## Why

On 2026-12-29 the loop database held about 1500 open inbox rows and perhaps 30 decisions. The approved change
`keep-the-inbox-to-decisions` takes waits and claims out of the printed inbox and folds asks of one shape. Read against
the counts of that day, three things stay open:

- **The rows of a machine state stay one per change.** `Inbox.waits/2` (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:500`) keys on `wait:CHANGE`: 499 rows said "no free
  slot of" the same pool, and `status` prints a line for each.
- **Rows outlive their condition.** `Inbox.clear/1` leaves every row addressed to the person (101 `raised` rows,
  "limit refused", all of 2026-12-15, long after the limit's reset). `Inbox.close_ended/1` reads one checkout's rows, so
  an ask in a checkout this host lacks stays after its run ended. 44 rows named one failed `session-N.scope`.
- **There is no act on a class.** `decide` takes ids. Closing a hundred rows of one cause means a hundred ids.

## What Changes

- **`coding-loop/FR-12419`: one row per machine cause and repository**, with the count and the changes.
- **`coding-loop/FR-12431`: a row whose condition is over closes at the next tick**, whoever it is addressed to.
- **`coding-loop/FR-12432`: `decide --match KIND[,KEY-GLOB] ANSWER --dry-run|--apply`** settles a class in one call.

## Consumers

- The orchestrator, whose inbox call is its most frequent one.
- The person, who no longer finds rows of a limit that reset two weeks ago.

## Non-Goals

- What the printed inbox lists, and in which form: `keep-the-inbox-to-decisions`.
- An answer to runs by class. An answer starts a turn for each run; `--match` settles items only and counts the asks it
  leaves.
- Several named targets in one call: `coding-loop/FR-12411` of `batch-the-loops-verbs-and-its-tick`. `--match` selects by
  class where nobody has the ids.

## Metric

- Open undecided rows of the loop database: about 1500 on 2026-12-29. Target: under 60, read with
  `mix lagrange.loop decide --match '*' close --dry-run` on the loop host.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-12419`, `coding-loop/FR-12431` and `coding-loop/FR-12432`.

## Impact

- `lagrange_loop`: `Inbox.waits/2`, `Inbox.clear/1`, `Inbox.close_ended/1`, the watch's tick, `Decide`,
  `mix lagrange.loop decide`. No new command, table or setting.
