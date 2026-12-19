# Design

`handed_off/2` settles each change's newest `land_queued` event. An entry
of an older hand-off of the same change is named by no such event, so its
failed outcome reached no one. The sweep runs before the settling, over the
queue the watch already reads, and dequeues as `loop_returned/4` does.

## Evidence

- `.git/lagrange/land/log.jsonl` of `~/loops/lagrange` on 217, 2026-12-07:
  300 of the last 300 outcomes are `failed` at step `lane` for
  `loop/keep-a-running-loop-off-a-rebuilt-checkout/84643179`, queued
  2026-12-05T04:25Z; the newest `landed` outcome is from 2026-12-01.
- The queue held 30 entries; the same change also had a newer entry,
  `loop/keep-a-running-loop-off-a-rebuilt-checkout/40db511a`.

## Forward review

### Related changes

- `keep-one-live-loop-per-change`: fewer double hand-offs of one change;
  this one settles those that still happen.

### Options

Two-way door: the lander could also drop an entry that fails at `lane`, but
the queue's owner decides what a failure means (`coding-loop/FR-641`), so the
sweep sits in the watch, next to the settling.

### Load and time budget

One pass over the queue and the outcomes the watch already holds per tick.

### Complexity

O(queue x outcomes), both bounded (the outcome window is 200).

### Resource bounds

None new; it frees a lane's worktree.

### Recursion and re-entry

None.

### Failure and degraded mode

A dequeue or a lane removal that fails is tried again on the next tick.

### Security and tenancy

None: one repository's queue.

### Public interface

None.

### Observability

The land log keeps the failed outcome; the queue no longer shows the entry.

### Second and third step

None planned.
