## Why

A change the loop codes that touches the loop's accounting parks at
its finish. The `loop.rehearsal` gate step (`coding-loop/FR-246`)
fails it for a missing `rehearsal.txt`, and the finish hands that
finding to a repair coder, who cannot rehearse: a rehearsal starts a
real agent turn and needs the loop's database. A person then rehearses
by hand. The finish runs on the loop host, where both exist, so it can
rehearse the change itself.

## What Changes

- When the finish gate of a converged change, or the gate of its
  landing, fails only on `loop.rehearsal` for that change, the finish
  rehearses the change on its own worktree (the code path of `mix
  lagrange.loop rehearse`), commits `rehearsal.txt` on the loop branch
  and runs the gate again.
- A rehearsal that does not converge becomes the finding in place of
  the step's, carrying the rehearsal's outcome; a repair task opened
  from it carries that outcome to the coder.
- A coder never receives a `loop.rehearsal` finding for the change it
  repairs; when other findings remain, they go without it.
- A rehearsal of an archived change writes into the archived
  directory, where `loop.rehearsal` reads it.

## Non-Goals

- Repairing a red first finish gate. It still leaves the change
  waiting, as for any other red finish gate; only the landing's gate
  opens repair tasks.
- Rehearsing a change other than the one being finished, or a
  `loop.rehearsal` finding that names no change.
- Changing what `loop.rehearsal` checks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-252`.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Runner` (the finish's two gate
  runs), `Lagrange.Loop.Rehearsal` (the agent it is given, and the
  archived directory).
