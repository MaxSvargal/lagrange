## Context

The loop grades every rebased tree before the base moves, so a red base
means one of three things: a flaky test, an interaction no single run
saw, or a commit that did not come through the loop. Only the second is
the loop's to undo.

## Decisions

- **Find it when it happens.** The watch already reads each new base
  head; running the base check there, not only in a start's preflight,
  puts the red-base handling next to the finish that caused it. A head
  the finish recorded with its tree hash counts as green without a run.
- **Rerun before blaming.** `Gatehouse.Tests.Repeat` confirms a flake.
  Quarantine is a dated `@tag` in the test's source, owned by a person,
  and the quarantine check refuses a tag on a test the push changed, so
  the loop asks a person to add it rather than adding it.
- **Bisect over the recorded heads, not over commits.** A finish
  fast-forwards, so the base holds no merge commits: a change is several
  task commits plus its archive commit, and a first-parent bisect would
  land on task commits no gate graded. The heads each finish recorded
  are the units; bisecting them runs only the failing steps in a scratch
  worktree. It holds the merge lock, and the finish gate `prepush` takes
  `Gatehouse.HeavyRun`, so a bisect blocks other loops' finishes; that
  is the price of not reverting a good change.
- **Revert only what the loop merged.** A person-approved change keeps
  its approval: the person approved the intent, and the revert only says
  this attempt broke the base. A rule-approved change does not: the rule
  approved a diff it judged safe, and the base says it was not, so the
  change goes back to a person and the rule records a miss
  (`coding-loop/FR-029`). A person's commit is a person's call.
- **The next run starts from the base.** Rerunning from the change's old
  branch would rebase onto a base that holds the revert, and the rebase
  drops the patches already upstream. So the run starts from the base,
  reverts the revert as its first commit, and gets the stored findings.
- **Park on conflict.** A revert touching specs, the archive or a
  migration a later change also touched conflicts; the loop leaves the
  base as it is and asks.
- **Cost is measured per stream, in converged tasks.** Tokens per task
  vary by task, so the breaker reads a median over a window, and the
  share of parked tasks catches a stream that converges cheaply because
  it parks everything hard. A product sets `cost_ceiling` from its own
  numbers; no default would fit.

## Reuse record

- Landing under the merge lock and its recorded heads and tree hashes
  (`coding-loop/FR-032`, `Gates.tree_hash/1`); holds (`coding-loop/FR-011`).
- The base check (`coding-loop/FR-021`) and per-turn usage
  (`coding-loop/FR-022`).
- `Gatehouse.Tests.Repeat` and the quarantine tag; the rule breakers
  (`coding-loop/FR-029`).

## Risks / Trade-offs

- **A revert lands with no person awake.** It only ever returns the base
  to a head the gate passed, and it is a run event and a digest line.
- **Bisect blocks the machine's finishes.** It runs only the failing
  steps over a few recorded heads.

## Enforcement

The bisect and the revert are runner code tested per scenario; the
revert is graded by the finish gate before the base moves.

## Overlaps

Where a change already on `main` builds the same part, that change owns
it.

- `spend-fewer-heavy-runs` (`testing/FR-1006`) reruns a failed test
  alone and calls it `fails alone` or `passes alone`; that change owns
  the classification, so the red-base rerun takes its verdict instead of
  its own `Gatehouse.Tests.Repeat` pass, and the ask names a `passes
  alone` test, not a flake.
- `learn-from-each-incident` (`verification/FR-1013`) journals every
  failed gate step; that change owns the failure record, so a red base
  reaches the journal through the base check's gate and this change
  keeps no failure log of its own.

## Open Questions

None.
