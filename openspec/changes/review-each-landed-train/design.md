# Design

- **State.** `lagrange/train-reviewed` under the common git directory, as the other after-landing steps keep theirs: the event store is pruned after 14 days and a quiet repository would lose its place.
- **Range.** First-parent commits of main past the mark. A landing whose `batch_reviewed` event holds a verdict is left out; one a live loop has landed and not yet reviewed ends the range before it, so neither is read twice.
- **One at a time.** The review holds a lock for its run, and the watch starts none while it is held: landings meanwhile are the next range.
- **Size.** 120 000 bytes of diff a session, at most 8 sessions. Library code comes first, grouped by top directory; what no session read is named in the event.
- **Failure.** Each start is recorded. A range is tried again after 15 minutes, twice, then becomes one inbox item and the mark moves on. A limit of the account does not count as a try.
- **Fix run.** `MainRepair.start/3` opens the branch and the run it already opens for a red main, with other files. The approval rule of its generated change is this requirement.

## Forward review

### Related changes

- `review-each-landed-batch-and-prove-each-tick` (`coding-loop/FR-10456`): reviews the batches the loop lands. This change extends it to every other landing and leaves out what it covered.
- `replace-prepush-with-an-async-mix-check`: its red main repair opens the run this change reuses through `MainRepair.start/3`.

### Options

Two-way door: `train_review: [start: false]` ends it, and the mark file can be removed.

### Load and time budget

One review by hand took 87 000 tokens and 11 minutes for 62 files (MEASURED 2026-12-24). A tick adds one `git rev-list` over the landings since the mark.

### Complexity

Linear in the changed files of the range; at most 8 sessions of 120 000 bytes of diff.

### Resource bounds

One unit and one detached worktree per repository, held by a lock and admitted by `Lagrange.Loop.Room`; the next run removes a worktree a crash left.

### Recursion and re-entry

A fix run lands on main and is itself a landing. Its own batch review covers it, so it starts no second review.

### Failure and degraded mode

A range without a verdict is tried twice, then becomes one inbox item. No landing waits on any of it.

### Security and tenancy

The review session only reads. A fix run is of radius critical and passes the gates of any run.

### Public interface

`mix lagrange.loop review --train`; optional `severity`, `area`, `input` and `unread` in a reviewer's result.

### Observability

Events `train_review_started`, `train_review_failed` and `train_reviewed`.

### Second and third step

Move the review by hand of the consumers to this one, then count the high findings per landing.
