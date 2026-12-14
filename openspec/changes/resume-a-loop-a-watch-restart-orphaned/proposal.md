## Why

On 2026-11-10 a converge on the dev server restarted the watch service to
load new code (`restart-a-loop-unit-onto-new-code`). `mix lagrange.loop
watch` runs each loop as a task inside its own BEAM, so the restart ended
seven running loops. The next watch found their owner process gone and
marked each `orphaned` and failed. `coding-loop/FR-015` starts only a
change that has no live or finished loop, so the watch never started
those seven approved changes again. Each change's work sat on its branch
until a person noticed.

## What Changes

- **An orphaned change starts again** (`coding-loop/FR-015`). A change
  whose every finished code loop ended `orphaned`, fewer than three of
  them, is startable again: the watch's next tick starts it within its
  usual limits, locks and holds.
- **It resumes from its branch.** The watch passes the branch of the
  change's newest orphaned loop that still exists to the runner as its
  start point, so the commits and the closed tasks there are kept, not
  redone. With no such branch it starts from the base.
- **The restart is bounded.** A change orphaned three times in a row
  stays failed; the watch opens an inbox item addressed to the person,
  naming the count and the `mix lagrange.loop run CHANGE --from RUN`
  command that continues it by hand.
- **A refused change starts again.** A loop that ended `refused` (on
  2026-11-10, 25 of 27 refusals named a red base) is decided before any
  coder turn. It counts as run only while the base is the commit the
  refused loop started from: once the base moves, the watch starts the
  change again, so a fix of a red base frees it without retrying on every
  tick.
- **An orphaned run resumes by rule up to the ceiling** (`coding-loop/FR-381`,
  hotfixed 2026-12-13 from the RESHER runs 0e84c5fd, 4ac5e6ae, 5aba091a and
  c61ae345, each "orphaned and waits on its ask; the watch answers it once,
  then a person" with its work kept at `refs/loop/<run>/<task>`). The watch
  answers a run's orphan ask by `rule:orphaned` each time the run is reaped
  back to it, while it answered fewer than three times, so a kept tree
  resumes with no person; the third repeat of the same failure addresses the
  ask to the person. An ask the coder parked on is never the rule's. The
  ceiling is the one of the change restart above.
- A change with any loop that ended for another reason (crashed, stalled,
  parked, failed in its own run) keeps today's rule: never started again
  by the watch.

## Non-Goals

- Draining a turn before a restart, or keeping a loop alive across the
  restart of the watch's BEAM.
- Removing the orphaned loop's worktree. It stays where it was, as it
  does today.
- Restarting plan runs: a plan run's change is replanned by the plan rule
  once no plan run is live, as before.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-015` gains scenarios S4 to S7.
- `loop-resources`: `coding-loop/FR-381` answers an orphan ask up to the ceiling
  and gains S8.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Watch` (which changes ran, the resume
  branch, the inbox item) and `Lagrange.Loop.Runner` (`:from` also takes
  the branch to resume by change); `Lagrange.Loop.Reap` (the orphan answers and
  their ceiling).

## Consumers

- Lagrange's and RESHER's loops on the dev server, whose converge
  restarts the watch.

Cost: about seventy lines in the watch and one clause in the runner.
Escape hatch: `mix lagrange.loop pause` holds every start; a change that
should not restart can be set back to draft.
