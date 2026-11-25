# SCR-003: the steward records the retry; the delivery merges the base

Status: accepted

Recommended: accept; tasks 2.1 and 2.2 stay open until it is decided.

<!-- Written by a lane agent at the start of task 2.1, after `coding-loop/FR-620`. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-793`, design D2, against `coding-loop/FR-366` and `coding-loop/FR-620`
Iterations affected: 1 (lane/fr620-1125)
Cost to date on this criterion: $0.00

## Current text

> For a run still waiting on that ask, the steward SHALL merge the current base into the run's kept branch and record a `retry` decision with `decided_by: steward`, which the watch delivers as it delivers an answer, starting the task again on the merged branch with no coder text.

Design D2: "`HostActions.retry/2` runs in the run's repository root (the per-repository root of `coding-loop/FR-620`): fetch, merge the base into the kept branch `refs/loop/RUN/TASK` in a scratch worktree, push the merge to the run's branch".

## Why the loop cannot satisfy it

- The run's repository root and the per-repository root of FR-620 are two checkouts. `refs/loop/RUN/TASK` and the branch `loop/CHANGE/ID` are local to the loop account's checkout (the `ask` row's `root`); the steward's checkout is a clone of the mirror (`deployment/FR-441`, `coding-loop/FR-624`), which holds neither.
- Pushing the merge to the run's branch writes the loop account's repository from the steward's account, across the boundary of `coding-loop/FR-366`, and git refuses a push to a branch checked out in a worktree, which is where a run's branch is.
- The delivery already brings the base in: `Lagrange.Loop.Runner.answer/4` calls `bring_base/4` in the loop's own account, and a conflict there becomes the coder's turn (`coding-loop/FR-382`). A merge by the steward would be a second one.
- A run of `resher` is in that loop account's database. The steward writes one database (`coding-loop/FR-366`); where they differ no retry decision can be recorded. That is the account setup's to decide, and the retry needs the answer.

## Proposed text

> For a run still waiting on that ask, the steward SHALL record a `retry` decision with `decided_by: steward`, which the watch delivers as it delivers an answer: the delivery merges the base into the run's branch and starts the task again with no coder text. Before it records, the steward SHALL test the merge of the current base with the run's branch, read in the loop's checkout and changing nothing there. A merge that conflicts SHALL, for kind `base_moved`, be recorded as the answer that asks the coder to resolve the merge with the base commit named, and SHALL, for any other kind, escalate once. A run whose ask the steward cannot find in its database, or whose checkout it cannot read, SHALL escalate once, naming which.

Task 2.1's oracle "merges nothing fails S1's branch assertion" then holds at the delivery, after the watch ticks, as S1's THEN already reads.

## Question for the decision

Whether the steward's database and read access reach each loop account whose runs a `retry` entry names (recommended: an entry is refused as "cannot read" until they do), or a steward pass runs per loop account.

## Interim

Nothing of 2.1 and 2.2 is built. `Lagrange.Loop.Steward.Policy` still refuses the action `retry`, and the watch retries on a moved base (`coding-loop/FR-795`, SCR-002).

## Decision

By: orchestrator for the owner
Date: 2026-11-25
Rationale: the owner's standing order of 2026-11-25 to apply the orchestrator's picks (ISO 9: "Prinimay rekomendovannoe") takes the Recommended line: the steward records the retry and the delivery merges the base. The question is answered as recommended: a retry entry is refused as "cannot read" until the steward's database and read access reach that loop account.
