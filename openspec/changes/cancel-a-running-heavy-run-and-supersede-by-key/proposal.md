## Why

MEASURED 2026-11-17 on the Mac seat: a prepush started on a known-bad
base held the seat for 45 minutes. The correct run waited behind it until
the orchestrator killed the BEAM by pid. `mix gatehouse.heavy cancel ID`
refused the running run with "only a queued run can be cancelled"
(`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:149`), and a new enqueue of the same
worktree or branch did not end the older run: the queue supersedes only a
queued run of an ancestor sha on its branch (`deployment/FR-386`).

No person or agent should kill a process by pid to free a seat.

## What Changes

- **Cancel stops a running run (`testing/FR-1324`).** `cancel ID` on a
  running run stops its command's whole process tree (TERM, then KILL
  after a grace), frees the seat at once, and records the run as ended
  with exit 130 and the note in its log. A queued run is cancelled as
  before; an ended or lost run is still refused, exit 2.
- **A new enqueue supersedes an older run of its key (`testing/FR-1325`).**
  `enqueue --supersede` cancels each queued or running run of the same
  command whose worktree or branch (other than `main`) is the new run's,
  with a note naming the new ticket, before it records the new one.

## Non-Goals

- A run of another command in the same worktree, and any run of `main`:
  never superseded.
- The ancestry supersede of queued runs (`deployment/FR-386`): kept, and
  it needs no flag.
- The prepush helper's own unit handling (`lagrange-prepush`): it keeps
  stopping its unit through `cancel_unit`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: ADDED `testing/FR-1324` and `testing/FR-1325`.

## Impact

- `gatehouse`: `Gatehouse.HeavyRun.Queue` (`cancel/2`, `enqueue/2`), its
  `Runner` and `mix gatehouse.heavy`.

## Overlap with existing changes

This extends, and does not duplicate, two approved changes:
`run-one-prepush-per-branch-and-reattach-its-wait` gave `cancel` for a
queued run (`deployment/FR-393`, task 1.3) and a `--supersede` flag on
`lagrange-prepush`; this change lifts the queued-only limit of that
`cancel` and gives the queue its own `--supersede`, which that helper
passes through. `queue-heavy-runs-and-wait-on-them-by-id` owns the queue
and its tickets.

## Risks and decided questions

- Decided: `--supersede` is opt-in, because `deployment/FR-393` refuses a
  sibling start by default; the train and orchestrator wrappers pass it.
- Open: whether the flag should become the default for a start that
  carries `--branch`. The pick is no, until the refusal of
  `deployment/FR-393` has run for a week.

## Metric

- Seat-holding minutes of a run its owner meant to end: 45 on 2026-11-17.
  Target: under 1 after a cancel, and no manual `kill` of a heavy run.
