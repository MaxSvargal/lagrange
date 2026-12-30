## Why

A loop holds its slot until its change has landed. After the last task's
commit the runner grades the change with the finish gate (`prepush` by
default, `packages/lagrange_loop/lib/lagrange/loop/config.ex:51`), runs the
reviewer and the archive, and then lands through the queue with
`Land.queued/5`, which polls once a second until the lander reaches its
entry and grades it again (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:473-655`,
`packages/lagrange_loop/lib/lagrange/loop/land.ex:56-80`). A host prepush
took 111 minutes on 2026-11-17 and a calm Mac one about 13 minutes
(`route-heavy-runs-to-the-seat-that-finishes-first`, Why). For that time the
slot codes nothing, and a red at the end sends the loop back into fix rounds
while it still holds the slot.

On 2026-11-19 the owner set the goal: development by agents never stops.
A loop does not wait for checks; finished work joins the next landing
train, trains may grow, and the steward fixes a red train while coding goes
on. The train itself is specified: one queue (`coding-loop/FR-155`), the
proof on the merge tree with no solo run for a queued lane
(`coding-loop/FR-454`), a cheap tier (`coding-loop/FR-455`), batches with
bisection (`coding-loop/FR-456`) and the steward's policy
(`coding-loop/FR-365`). What is missing is the loop's side: it still waits
for the train, and nothing says what happens to a culprit afterwards.

## What Changes

- **A converged change joins the train and its loop ends**
  (`coding-loop/FR-556`). After the reviewer passes and the archive commit,
  the loop enqueues the branch on the landing queue and ends with the new
  outcome `queued`. It runs no finish gate of its own and does not wait for
  the lander. The watch fills the slot at its next tick.
- **A returned entry comes back as a landing repair run**
  (`coding-loop/FR-557`). When the lander returns an entry (a cheap-tier red,
  a bisected culprit, a conflict), the watch starts a run on that change's
  branch whose first task carries the returned findings, ahead of new
  starts of the same priority. Its converged branch replaces the entry in
  place (`coding-loop/FR-458`). After `land_repairs` returns of one entry
  on the same step, the steward drops the entry from the queue and lists
  it in its digest; nothing else waits on it.
- **A dependent starts on its queued dependency** (`coding-loop/FR-558`). A
  change whose every unmet dependency has an entry in the queue starts
  from the merge of those entries' heads onto the base, and its own entry
  lands after them (`coding-loop/FR-459`). A returned dependency holds the
  dependent's entry in the queue, not its loop.
- **A blocked landing holds landing, never coding** (`coding-loop/FR-559`).
  While the lander takes nothing (a red base that stops the next landing, an empty
  seat pool), the watch keeps starting changes and loops keep enqueueing.
- **The wait is measured** (`coding-loop/FR-560`). `metrics` shows per day the
  slot-minutes loops spent on a finish gate or a land wait (target 0), the
  queue's depth, the entries per train, and the age of the oldest entry.

## Non-Goals

- The train's proof, cheap tier, batch size, bisection and order: they stay
  as `coding-loop/FR-454` to `FR-459` say. A larger queue feeds the same
  batches; this change sets no new cap on K.
- The per-task check of `coding-loop/FR-003`. Its findings go to the same
  coder and it stays in the loop; design.md, Open questions, names the
  follow-up if its slot wait is measured long.
- A speculative train that proves entry N on top of entry N-1 before N-1
  lands (`keep-a-run-whose-base-moved`, design D8).
- The steward's identity, budget and deny list (`coding-loop/FR-365` to
  `FR-368`). Dropping a culprit is one more entry of its policy.
- Capacity targets and refill of empty slots:
  `keep-each-seat-full-of-coding-sessions`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-556` to `coding-loop/FR-560` (added).

## Metric

- Slot-minutes a loop held while waiting on its finish gate or the land
  queue, per day (`coding-loop/FR-560`). Baseline: the `finish_gate` and
  `landed` events of the 7 days before task 1.1 lands, counted by task 4.1,
  `MEASURED <date>`. Target 0, falsified by one `finish_gate` event of a
  loop run under a configured queue (`coding-loop/FR-556/S1`).
- Changes started per day on the loop host. Baseline: the same 7 days.
  Target: higher over the 7 days after task 1.1 lands.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Runner` (the finish path ends at the
  enqueue; the `queued` outcome; the landing repair task), `Lagrange.Loop.Land`
  (an enqueue that does not wait), `Lagrange.Loop.Watch` (repair starts,
  stacked starts, no hold on a blocked lander), `Lagrange.Loop.Status`
  (the wait figures), `Lagrange.Loop.Steward` (the drop action) and the
  loop `Config` (`land_repairs`).
- `gatehouse_openspec`: `Gatehouse.OpenSpec.Land` (the returned entry's
  findings by step, the held state of a stacked entry).
- Depends on `land-every-lane-through-one-queue` (`coding-loop/FR-155`; the
  queue keeps a failed entry and skips it until its head changes,
  `coding-loop/FR-10394`, and "returned" names that state here),
  `prove-landings-in-measured-batches` (`coding-loop/FR-454` to
  `FR-459`) and `steward-the-loop-host-by-a-written-policy`
  (`coding-loop/FR-365`, `FR-368`).
