## Context

A loop ends `stalled` when a task repeats a finding without progress. `Lagrange.Loop.Stalls.held/4` groups the identical stalls of a change and gives the head a case: `:moved` starts it again from the stalled loop's branch through `resume_from/4` and the `stalled:` start option, which `Prompt.stall/1` renders as "## Earlier stall"; `:final` keeps a person item `stalled:CHANGE:LOOPID` (`coding-loop/FR-478`). `Decide.locked/3` only builds a hold item for a waiting run, so an answer to a stalled run fails.

## Decisions

### D1. Record the decision on the stall's item

In `Decide.locked/3`, a run in state `stalled` that is its change's newest loop takes the open `stalled:CHANGE:LOOPID` item when one is open, else upserts a hold item with target `restart:RUN` and kind `stalled`, addressed as the stall item would be. The decision is recorded on it with the same lock, actor and addressee checks as an ask. A stalled run that is not its change's newest loop is refused with `superseded by loop LOOP`. `answer` prints `run RUN: restart queued` and, when no watch is live, the same "kept until mix lagrange.loop watch runs" line as for an ask.

### D2. An answered head

`Stalls.held/4` reads the decided open items of D1 and gives their head the case `:answered`, ahead of `:final`, `:cooling` and `:unmoved`. `Watch.stalled/3` treats `:answered` like `:moved`: the change leaves `ran`, resumes from the answered loop's branch, and its start carries `stalled:` with the finding plus `answer:` with the decision text and the item id.

### D3. The answer opens the first prompt

`Prompt.stall/1` renders, when `answer` is set, "## Answer to the stall" with the answer text before the finding, and leaves out the base-moved sentence. The start event records the item id; the watch closes the item when the loop starts.

### D4. The count starts again

`Stalls.identical/3` stops at a loop whose start event carries `answer:`, so the stalls after an answered restart count from 1 and the retries of `coding-loop/FR-476` apply again. The answered restart itself counts no retry.

### D5. A decision that cannot run closes

When the tick finds the decided item's change with a newer loop, not approved, or its run ended by command (`coding-loop/FR-503`), it closes the item with the reason and starts nothing.

## Risks / Trade-offs

- An answer that does not help stalls again; the count of D4 then asks the person again after the retries, as today.
- The restart waits for room; with `resume-answered-runs-before-new-starts` it is a start, not a delivery, so it gets no precedence over due deliveries.

## Migration Plan

None.

## Open Questions

None.

## Forward review

### Related changes

- `retry-a-stalled-change-when-its-base-moves` (`coding-loop/FR-476` to `FR-479`): the resume path and the `stalled:` item this draft reuses.
- `end-and-repair-parked-runs` (`coding-loop/FR-503`): a run ended by command closes the decision.
- `hand-an-answer-back-to-the-watch` (`coding-loop/FR-463`): `--runs` counts a stalled run as recorded.
- `resume-answered-runs-before-new-starts`: room order; independent.

### Options

Two-way door: the `answer` command starting the run itself, as `run --from --no-wait` does: rejected, it bypasses the watch's room and claims.

### Load and time budget

One more item read per tick in `Stalls.held/4`.

### Complexity

O(stalled heads) per tick.

### Resource bounds

One restart per decided item; the item closes when it starts.

### Recursion and re-entry

An answered restart that stalls again opens a new stall head; it does not reuse the closed item.

### Failure and degraded mode

When the branch of the answered loop is gone, `resume_from/4` starts from the base, as for a moved head, and the prompt still carries the answer.

### Security and tenancy

The decision passes the same addressee checks as an ask.

### Public interface

`answer` accepts a stalled run and prints `restart queued`; a new hold item target `restart:RUN`.

### Observability

The start event's `answer` field; the closed item's reason.

### Second and third step

The steward may answer `stalled:` items with a rule of its own.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/decide.ex:285`,
`packages/lagrange_loop/lib/lagrange/loop/stalls.ex:143`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1860`,
`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:441`.
