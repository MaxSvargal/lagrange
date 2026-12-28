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
