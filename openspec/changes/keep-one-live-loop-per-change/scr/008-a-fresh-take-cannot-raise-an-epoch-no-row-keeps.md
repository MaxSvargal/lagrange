# SCR-008: a fresh take cannot raise an epoch that no row keeps

Status: accepted

Recommended: accept option A; an epoch counts the tenures of one loop's key (a take starts it at 1, a resume raises it), the fence compares the loop and its epoch, and the `fenced` event names the loop and epoch that hold the key.

<!-- Written by the agent that detected the problem (lane livefix5-1126, review finding 6 of lane livefix4-1126). -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-301`, `coding-loop/FR-301/S3`, design D7
Iterations affected: 1 (lane/livefix4-1126, task 3.2, review finding 6)
Cost to date on this criterion: $0.00

## Current text

`coding-loop/FR-301`:

> Taking a lease, and resuming a `waiting` loop, SHALL set a new holder and raise
> the epoch by one.

> A write whose epoch is not the lease's
> current one SHALL change nothing, SHALL record a `fenced` event naming
> the loop and both epochs, and SHALL return `{:error, :fenced}`

`coding-loop/FR-301/S3`:

> - **GIVEN** loop A reaped from change C, loop B holding C at epoch 2, and A's runner still running with epoch 1

design.md D7:

> Every store write it makes (the
> `Loop` and `TaskRun` transitions, events, renewals) goes through an
> action with an `epoch` argument and a validation that the loop's lease
> row has that epoch

## Why the loop cannot satisfy it

A key is a row per change, unique on the repository and the change
(design D1). A loop that ends gives its keys back by deleting the rows
(`packages/lagrange_loop/lib/lagrange/loop/store/loop_move.ex:241`), so the
next take inserts a new row, whose epoch is the column default 1
(`packages/lagrange_loop/lib/lagrange/loop/store/lease.ex:56`). Nothing
keeps the epoch a given-back key had, so "raise the epoch by one" has no
number to raise at a take. Only `resume` raises it, on a row its loop still
holds (`packages/lagrange_loop/lib/lagrange/loop/store/loop_move.ex:235`).

Fencing is still safe, because the fence compares the loop id as well as
the epoch (`packages/lagrange_loop/lib/lagrange/loop/store/fence.ex:85`):
a reaped loop's runner is fenced whatever epoch the new holder has. But S3's
B never holds C at epoch 2 unless the test writes it
(`packages/lagrange_loop/test/lagrange/loop/lease_test.exs:140`), and in a
real reap the `fenced` event can name epoch 1 twice, which tells a reader
nothing. D7's `epoch` argument was also not built: the runner holds its
epoch for its process (`Lagrange.Loop.Store.Fence.hold/2`), and a fenced
write fails with an `Ash.Error.Invalid` naming both epochs, which the
runner's `Ash.update!` raises.

## Fault layer

Spec

## Proposed replacement

Option A (recommended): the epoch counts the tenures of one loop's key.
`coding-loop/FR-301`'s first sentence after the holder becomes

> Taking a lease SHALL set a new holder at epoch 1, and resuming a
> `waiting` loop SHALL set a new holder and raise the epoch by one.

and its fencing sentence becomes

> A write by a loop that no longer holds every key of its changes, or
> holds one at another epoch, SHALL change nothing, SHALL record a `fenced`
> event naming the loop, its epoch, and the loop and epoch that hold the
> key, and SHALL fail the write; the runner SHALL stop on it without
> further writes.

S3's GIVEN becomes "loop B holding C at epoch 1", and its THEN "one
`fenced` event names A at epoch 1 and B at epoch 1". D7 says the runner
holds `{loop, epoch}` for its process and the fence checks both under row
locks in the write's transaction. Code: the `fenced` event gains a
`holder` field (the loop id of the key), one line in
`Lagrange.Loop.Store.Fence`, and S3's test drops its epoch `UPDATE`.

Option B: keep the epoch per change across tenures. `give_back` clears the
row's loop and holder and keeps it, instead of deleting it; `take` becomes
an upsert on the identity that raises the epoch and succeeds only on a row
with no loop; `loop_id` becomes nullable (an expanding migration), and
every reader of `Lease` (`holding/2`, `held_out/2`, `keyless/1`, the lapse
sweep, `renew/3`, the fence) filters out the vacant rows. The spec text
stays as it is.

Option C: compare loop ids only. The epoch column and `resume`'s raise are
dropped, the fence checks only that the loop holds every key of its
changes, and the event names the loop and the holder. Simplest, but a
runner of a loop that was parked and resumed by another process (the
answer unit) is no longer fenced from its own loop's rows: same loop id,
and only the epoch tells the two processes apart.

## Behavior change?

**NO** under option A: the fence refuses exactly the writes it refuses
now; only the event and the spec's numbers change.
**YES** under option B: the store keeps vacant key rows.
**YES** under option C: a resumed loop's stale process is no longer fenced.

## Blast radius

local
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md (`coding-loop/FR-301`, two sentences; `coding-loop/FR-301/S3`, GIVEN and THEN)
- [x] design.md (D7: the epoch held by the runner's process, the loop and epoch compared, the event's `holder`)
- [x] tasks.md (3.2: the `holder` field and S3's test without the epoch `UPDATE`)

## Alternatives considered

- Option B. Not recommended: the smallest complete change rule; it adds a
  migration, vacant rows every reader must skip, and an upsert, for a
  number the fence does not need, since the loop id already decides.
- Option C. Not recommended: it loses the one case the epoch exists for,
  a resumed loop whose earlier process wakes up.

## Decision

By: person
Date: 2026-11-26
Rationale: option A, as recommended, decided by the orchestrator under the owner's standing order of 2026-11-25 ("accept the recommended"). An epoch counts the tenures of one loop's key; the fence compares the loop and its epoch, and the `fenced` event names the loop and epoch that hold the key.
