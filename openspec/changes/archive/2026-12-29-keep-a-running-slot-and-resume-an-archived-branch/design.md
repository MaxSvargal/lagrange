## Evidence

- The branches `loop/<change>/43e8124c` of
  `count-ash-builder-calls-in-the-package-surface`,
  `exit-non-zero-when-a-waiting-gate-is-terminated` and
  `hand-the-heavy-seat-on-when-a-run-goes-idle` hold "<change>: archive" and
  "repair gate"; main has the change directories open and never got the
  landings. `Preflight.run/2` validated each in an extract of its branch,
  where the directory is under `archive/`: "Unknown item". The runner can land
  such a branch (`coding-loop/FR-1541`); it was never reached.
- Run cd03bedb, 2026-12-28 16:43:25 to 16:43:37 UTC: slot 1 of its pool was
  gone while its `1.key` and `1.cgroup` stayed, and the run crashed in
  `Runner.bring_base/5` with "not a git repository". What removed it left no
  trace. Three paths could remove a live run's slot: `git worktree remove` of
  a clean slot on a landed head by `Gatehouse.Worktrees`, which leaves
  exactly the files found; `Slot.place/3`, which read any failed git call as
  "not placed" and deleted the tree; and a rehearsal given its caller's
  profile, whose scratch product took slots of the live pool.
- The crash was a `RuntimeError` of a git call, so its class was `change`, and
  every change of the batch got a merits failure.

## Decisions

- D1: The preflight skips the validation only for a change absent from
  `openspec/changes/` and present in its archive at the change's own branch. A
  change its branch neither holds nor archived is still refused.
- D2: A slot is gone only when its directory, its `.git` or the git directory
  that names does not exist. A slot git cannot read for another reason is held
  as broken with its files, and the run takes another one.
- D3: The runner looks for its tree where it is about to use it for a change,
  before each task. A tree lost inside a step ends that run as a platform
  crash, which is started again.
- D4: The merits already recorded for the five changes stay in the history.

## Forward review

### Related changes

- `answer-in-a-slot-no-other-run-holds` gives an answered run a slot of its own; this change keeps that slot's tree in
  place while the run lives.
- `end-a-runs-processes-and-locks-with-it` clears what an ended run leaves in a slot. It is the opposite end of the same
  life and does not touch a live run.
- `free-a-change-its-held-loop-keeps` frees a change of a stopped loop; the resume of FR-12299 is what such a change then
  meets at its start.
- It extends `coding-loop/FR-447` (the warm pool), `coding-loop/FR-1541` (landing an archived branch) and
  `testing/FR-1060` (the worktree prune).

### Options

Two-way door: no stored data and no public interface change; reverting the two commits restores the old behaviour.

### Load and time budget

One read of a `.git` file and one stat per task start; one `git cat-file` per archived change at a start. No hot path.

### Complexity

O(changes of a start) for the preflight and O(1) per task for the look at the tree.

### Resource bounds

It starts no process that lives on. A slot held as broken keeps its files until the slot sweep of `Lagrange.Loop.Gc`
takes it, so the disk it uses is bounded by the pool's size.

### Recursion and re-entry

A replaced tree is looked at again before the next task. A tree lost again is replaced again, and each time costs one
task start.

### Failure and degraded mode

When no new tree can be placed the run ends with the lost path, the branch and the reason; the branch keeps the work.
When git cannot read a slot, the run takes another slot, and a pool with no free slot makes it wait as before.

### Security and tenancy

n/a: working trees of the loop host only; no secret and no tenant data.

### Public interface

A new event kind `worktree_replaced` with the lost path, the new path and the branch. Nothing else changes for a reader.

### Observability

The `worktree_replaced` events, and the absence of `refused_start` events with "Unknown item" for the three changes of
the evidence.

### Second and third step

The next step is to name the remover: a `worktree_replaced` event gives the time to look at. At ten times the slots the
cost per task stays the same.
