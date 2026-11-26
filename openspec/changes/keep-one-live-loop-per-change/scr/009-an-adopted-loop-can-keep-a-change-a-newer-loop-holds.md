# SCR-009: an adopted loop can keep running on a change a newer loop holds

Status: accepted

Recommended: accept option A; the adoption takes all the keys of a loop's changes or none, in one transaction, and a loop left without a key is stopped as a duplicate in the same tick.

<!-- Written by the agent that detected the problem (lane livefix6-1126, the open question of task 2.3 in lane livefix5-1126). -->

Owner's standing order of 2026-11-25, quoted: "apply the recommended option of each open question as the owner's decision".

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-293`, `coding-loop/FR-293/S4`, design D5
Iterations affected: 1 (lane/livefix5-1126, task 2.3)
Cost to date on this criterion: $0.00

## Current text

`coding-loop/FR-293`:

> The migration SHALL only add the key table. Each watch tick, after it
> settles waiting loops, SHALL take the keys of the loops live by this
> rule that hold none, newest first, and only then stop the live loops
> left without a key.

design.md D5:

> `LoopMove.adopt/1` takes one lease per change of each loop live by
> `coding-loop/FR-293` (no outcome, or `waiting` with a task run that
> waits or runs) that holds none, newest first, through the `take` action,
> epoch 1; a change already held is skipped, not raised.

## Why the loop cannot satisfy it

Take loop A over changes C and D, and a newer loop B over C, both started
before the key table. The adoption runs newest first: B takes C, then A
takes D and skips C, as D5 says
(`packages/lagrange_loop/lib/lagrange/loop/store/loop_move.ex:150`, each
change taken on its own, the loop counted adopted when any key was taken).
The duplicate stop takes only the live loops that hold no key at all
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1507`, through
`LoopMove.keyless/1`), so it leaves A alone: A holds D.

A then keeps running its task over C while B holds C. Two live loops work on
C, which the requirement's first sentence forbids: "The loop's store SHALL
hold at most one live loop per change". The fence does not end it either.
It refuses a write of a loop that does not hold every key of its changes
(`packages/lagrange_loop/lib/lagrange/loop/store/fence.ex:76`), but only in
a process that holds a fence (`Lagrange.Loop.Store.Fence.hold/2`, taken in
the runner's start). A loop started before the key table was started
without one, and its unit's writes are not fenced. And A keeps D out of
every other start until A ends.

## Fault layer

Spec

## Proposed replacement

Option A (recommended): a loop takes all its keys or none. FR-293's sentence
becomes

> The migration SHALL only add the key table. Each watch tick, after it
> settles waiting loops, SHALL take the keys of the loops live by this
> rule that hold none, newest first, all the keys of a loop's changes or
> none of them, and only then stop the live loops left without a key.

D5's "a change already held is skipped, not raised" becomes "a loop one of
whose changes is already held takes no key: its takes run in one
transaction, which a refused take rolls back". The duplicate stop is
unchanged: A holds no key, so it is stopped, its running runs' diffs are
kept under their refs, it is finished `failed`, and the item names B as
the holder of C. D is free for the next start. Code: `adopted?/1` takes
the keys inside `Ash.transaction/2` (or one `Repo.transaction`) and
rolls back on the first refused take. A new task 2.4 builds it, with a
second `coding-loop/FR-293/S4` test in `live_loop_test.exs`.

Option B: keep the partial adoption, and let the duplicate stop also take a
live loop that holds some of its changes but not all. It gives the keys
back in its `failed` finish. Same end state as A, one tick later for D's
key, and the adoption still writes keys the same tick takes back.

Option C: keep the literal text. A runs on C beside B until it ends on its
own, and D stays held by A. Two live loops of one change can exist, but only
for loops started before the key table, and only while they last.

## Behavior change?

**YES** under option A: a loop that the adoption covered in part is now
stopped as a duplicate.
**YES** under option B: the same, through the duplicate stop.
**NO** under option C.

## Blast radius

local
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md (`coding-loop/FR-293`, the adoption sentence)
- [x] design.md (D5: all keys or none, in one transaction)
- [x] tasks.md (new task 2.4: the all-or-none adoption and its test)

## Alternatives considered

- Option B. Not recommended: it takes keys only to give them back in the
  same tick, and the duplicate stop has to read held keys as well as
  missing ones.
- Option C. Not recommended: it leaves the two live loops FR-293 exists to
  prevent, and a change held by a loop that should have been stopped.

## Decision

By: person
Date: 2026-11-26
Rationale: option A, as recommended, decided by the orchestrator under the owner's standing order of 2026-11-25 ("apply the recommended option of each open question as the owner's decision"). The adoption takes all the keys of a loop's changes or none, in one transaction; a loop left without a key is stopped as a duplicate in the same tick, and its free changes are free for the next start.
