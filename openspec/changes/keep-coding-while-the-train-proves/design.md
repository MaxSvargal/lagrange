## Context

See proposal.md, Why. Today `finish_change/3` in `Lagrange.Loop.Runner`
grades the change with the finish gate (`graded/4`, which also runs the
rehearsal) and records `finish_gate`, then `settle/3` runs the finish
commands, the reviewer (`review_rounds`), the archive and `land/3`.
`land/3` calls `Lagrange.Loop.Land.queued/5`, which enqueues the branch as
its owner (`Gatehouse.OpenSpec.Land`), runs the queue's steps for the
entries before it, and polls each second until its own turn, where it
grades the change again under the lander lock. So a change is graded at
least twice on the full gate, and the slot is held for both and for the
wait between. A red or a conflict comes back into `fix/6` while the slot
is still held.

The queue side is approved and partly specified: the merge-tree proof
with no solo run (`coding-loop/FR-454`), the cheap tier (`FR-455`),
batches and bisection (`FR-456`), adaptive K (`FR-457`), replace in place
(`FR-458`) and order (`FR-459`). The runner already cuts a dependent's
branch from its dependency's branch inside one run (`cut_from_dependency/3`).

## Goals / Non-Goals

**Goals:** a slot never waits on a full gate or the lander; one proof of
each change, on the train; a culprit is repaired by its own change's run,
and the train goes on without it.

**Non-Goals:** a new proof, tier or batch rule; a cap on queue length (the
cheap tier and K bound what one train proves); moving the per-task check
(`coding-loop/FR-003`) out of the loop.

## Decisions

- **D1. The enqueue ends the loop.** When the queue has proof steps,
  `finish_change/3` skips `graded/4` and goes to `settle/3`; the last step
  of `settle/3` is a new `Land.enqueue/4`, which is `Queue.enqueue` without
  `turn/3`, and the runner records `queued` and returns the outcome
  `queued` (exit 0, ranked with `converged`). The proof steps already run
  the rehearsal and the full gate on the merge tree, so the gate moves, it
  is not dropped. *Alternative:* keep `Land.queued/5` and run it in a
  detached process. Rejected: the process would still hold a worktree and
  its results would have no loop to go back to; the repair run of D2 is
  that loop.
- **D2. A returned entry is a run, not a callback.** The queue records a
  returned entry with its step, findings and base (the queue's own record
  for an entry it takes out, extended by these fields). The watch reads
  returned entries before ready changes of the same priority and starts a
  run on the change's branch whose first task is the landing repair task,
  built by the prompt code that today builds the `fix/6` turn from the
  same findings. A converged repair re-enqueues, which replaces the entry
  in place. *Alternative:* the lander fixes the culprit itself. Rejected:
  the lander holds the queue lock, and a coder turn under it stops the
  train.
- **D3. The drop is a steward policy entry.** `land_repairs` (loop config,
  default 2) counts returns of one entry on one step. Past it the queue
  marks the entry `exhausted`; the steward's policy entry
  `drop_exhausted_entry` dequeues it and writes the digest entry, under
  its budget and decision log (`coding-loop/FR-365` to `FR-368`). With the
  steward paused, the entry stays out of the train (exhausted entries are
  never proved) and the digest still gets one entry from the watch, so the
  train never waits on the steward.
- **D4. Stacked starts reuse the dependency cut.** The watch's startable
  check treats a dependency with a live queue entry as met for start; the
  runner's `cut_from_dependency/3` cuts from the merge of the entries'
  heads (one octopus merge in a scratch worktree when there are several)
  instead of one dependency branch. The entry records `after: [branches]`;
  the lander proves it only in a batch that holds those entries or after
  they land, and holds it while one of them is returned or exhausted.
  Stack depth is bounded by the existing chain ceilings (`verification/FR-1295`).
- **D5. A blocked lander is the lander's state.** The watch has no check of
  the lander's state today except through `Land.queued/5`'s park; with D1
  nothing in the loop reads it. `status` reads the queue's held reason.
- **D6. The figures come from events.** Slot-minutes on a finish gate or a
  land wait are the spans from `finish_gate` start to `landed`,
  `land_conflict`, `land_red` or `queued`; queue depth and entry age come
  from the queue store; train size from the lander's batch records.

## Risks / Trade-offs

- [More reds reach the train, since no solo gate filters them] -> the
  cheap tier (`FR-455`) runs per entry in parallel, and bisection (`FR-456`)
  isolates the culprit; the measured red rate sets K (`FR-457`).
- [A dependent built on a head that a repair then changes] -> its entry is
  proved on the merge with the repaired head; a conflict returns the
  dependent through D2 like any other entry.
- [Exhausted entries pile up] -> each is one digest entry; the branch is
  kept (deleting unmerged work is not the steward's).
- [Review stays in the slot] -> one model turn, minutes, not a gate; the
  metric of `FR-560` shows it if it grows.

## Migration Plan

The behaviour is keyed on the queue having proof steps, so a repository
without them is unchanged. Turn it on for Lagrange first, read the
`FR-560` figures for 7 days, then for products. Rollback: remove the proof
steps from the queue's settings; loops go back to the finish gate.

## Open Questions

- The per-task check (`coding-loop/FR-003`, `FR-004`) stays synchronous in
  the loop: its findings go to the coder in the same session, and
  `make-the-commit-the-gate` made the commit hook run it. If the `FR-560`
  figures show the per-task check above 10% of slot time, a follow-up runs
  only its guards in the loop and leaves the rest to the cheap tier.
  This does not change the specs here.

## Reuse record

- `Lagrange.Loop.Land.queued/5` and `Gatehouse.OpenSpec.Land` (enqueue,
  dequeue, steps, the store): the enqueue is reused without `turn/3`; the
  returned record extends the store's entry.
- `Lagrange.Loop.Runner.settle/3`, the reviewer and the archive: reused
  unchanged; only `land/3` is replaced by the enqueue.
- `Lagrange.Loop.Runner.fix/6` and the prompt of its fix turn: reused as the
  landing repair task's text.
- `Lagrange.Loop.Runner.cut_from_dependency/3`: extended for queued heads.
- `Lagrange.Loop.Steward` policy entries, digest and audit: the drop is one
  more entry.
- `coding-loop/FR-458` replace in place and `coding-loop/FR-459` order: the
  repair's re-enqueue and the stacked entry's place.
- `Lagrange.Loop.Status` and the `metrics` task: the figures of D6.
- Considered and not used: `Lagrange.Loop.Rehearsal` as a pre-enqueue
  filter; the cheap tier is the filter, and a solo rehearsal is the run
  `coding-loop/FR-454` removes.

## Forward review

### Related changes

- Extends `land-every-lane-through-one-queue` and
  `prove-landings-in-measured-batches` with the loop's side; depends on both.
- Uses `steward-the-loop-host-by-a-written-policy` for the drop.
- Related, unchanged: `keep-a-run-whose-base-moved` and
  `refresh-a-queued-prepush-on-a-moved-main` (the lander's proof on a moved
  base), `route-heavy-runs-to-the-seat-that-finishes-first` (where the
  train's heavy tier runs), `act-on-every-red-verdict-at-once` (red
  verdicts of main, not of entries).
- `keep-each-seat-full-of-coding-sessions` reads the slot the enqueue frees.

### Options

One-way door: the `queued` outcome and the returned-entry record are read
by the watch, `status`, the steward and the orchestrator.

Criteria, in order: no slot waits on a gate; one proof per change; a
culprit never stops the train; the least new code.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Enqueue and end; a returned entry becomes a repair run (extends `Land.queued/5`, `fix/6`) | runner finish path, watch pick, steward entry | queue depth grows, K bounds the proof | more reds on the train | ~400 |
| B. Keep the finish gate, run it on another seat while the slot codes the next change | a detached gate per change | two proofs per change, double heavy load | the gate finishes after the slot moved on | ~300 |
| C. The lander fixes its own culprits | a coder under the lander lock | the train stops per fix | one stuck fix stops all landing | ~250 |
| Choice | A | | | |

Switch if: the heavy tier's red rate on the train stays over 30% for a
week, measured by `coding-loop/FR-457`'s ledger.

### Load and time budget

Removes one full gate per change from the slot: 50 to 111 minutes on dev1,
about 13 on a calm Mac (`route-heavy-runs-to-the-seat-that-finishes-first`,
Why). The enqueue is one store write, under 1 s. Baseline `MEASURED` by
task 4.1.

### Complexity

The watch's pick is O(entries + ready changes) per tick; today under 20
of each.

### Resource bounds

No new process. A repair run takes a slot like any run. One scratch
worktree per stacked start with several dependencies, removed after the
cut.

### Recursion and re-entry

A repair run's convergence re-enqueues, which may be returned again; the
count of `land_repairs` ends the cycle. A stacked dependent of a repaired
entry is not restarted; its entry is re-proved on the new merge.

### Failure and degraded mode

A store write that fails parks the loop as today's queue error does. A
steward that is paused leaves exhausted entries out of the train with a
digest entry. A lander that is down leaves entries queued and the watch
starting.

### Security and tenancy

n/a: no secret, no tenant data; the steward acts under its own identity
(`coding-loop/FR-366`).

### Public interface

New outcome `queued` (exit 0), new events `queued` and `landing_repair`,
new loop setting `land_repairs`, new steward policy entry
`drop_exhausted_entry`. `Land.queued/5` stays for repositories without
proof steps.

### Observability

`metrics` slot-minutes waiting on landing (target 0), queue depth, train
size, oldest entry age; `status` the lander's block. Alarm: an entry older
than one day is a digest entry.

### Second and third step

`keep-each-seat-full-of-coding-sessions` refills the freed slot. At 10x
entries, trains grow to K and the cheap tier's parallelism is the bound;
a speculative train (`keep-a-run-whose-base-moved`, D8) is the next step.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/runner.ex` (`finish_change/3`,
`land/3`, `graded/4`, `cut_from_dependency/3`),
`packages/lagrange_loop/lib/lagrange/loop/land.ex` (`queued/5`, `turn/3`).
