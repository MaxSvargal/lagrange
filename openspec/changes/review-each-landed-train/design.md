# Design

- **State.** `lagrange/train-reviewed` under the common git directory, as the other after-landing steps keep theirs: the event store is pruned after 14 days and a quiet repository would lose its place.
- **Range.** First-parent commits of main past the mark. A landing whose `batch_reviewed` event holds a verdict is left out; one a live loop has landed and not yet reviewed ends the range before it, so neither is read twice.
- **One at a time.** The review holds a lock for its run, and the watch starts none while it is held: landings meanwhile are the next range.
- **Size.** 120 000 bytes of diff a session, at most 8 sessions. Library code comes first, grouped by top directory; what no session read is named in the event.
- **Failure.** Each start is recorded. A range is tried again after 15 minutes, twice, then becomes one inbox item and the mark moves on. A limit of the account does not count as a try.
- **Fix run.** `MainRepair.start/3` opens the branch and the run it already opens for a red main, with other files. The approval rule of its generated change is this requirement.
