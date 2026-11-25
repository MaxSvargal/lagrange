## Why

`mix lagrange.loop answer RUN TEXT` puts the parked task's kept diff back on
its worktree before it resumes the coder (`coding-loop/FR-005`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2918-2931`). The kept
diff goes back with a bare `git cherry-pick --no-commit REF`
(`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:259-264`). When the
worktree already holds uncommitted files, that cherry-pick refuses to
overwrite them. `restore_kept/4` then only names them and returns an error
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1110-1122`, the text
`; uncommitted changes in PATHS`), and the answer ends with `answer: restore
refs/loop/RUN/TASK: ...; run RUN still waits on its ask`
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3024`). A dirty tree
also skips the base merge on the way
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1081-1082`).

On 2026-11-23 the answers to RESHER runs `f787e304` (203 task 1.1) and
`be564f44` (203 task 6.1) failed this way: each worktree held an uncommitted
edit of the change's `tasks.md`. The person or orchestrator answering cannot
reach that worktree as `dev1` from another account, so the run stayed parked
and the ask stayed open. Nothing in the files was wrong; the loop could have
kept them aside, as it already keeps a parked task's own diff under a ref
(`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:247-255`).

## What Changes

- **`coding-loop/FR-790`: an answer keeps the worktree's uncommitted files
  and names them.** Before it switches the branch and restores the kept
  diff, the answer saves any uncommitted or untracked files of the run's
  worktree as a commit under `refs/loop/RUN/TASK-uncommitted`, cleans the
  tree, restores the kept diff as today, and then puts the saved files back
  on top. Files that come back cleanly are named on the answer's output and
  in its `worktree_restored` event; files that conflict with the kept diff go
  to the answer's turn as a conflict (`coding-loop/FR-382`), with the saved
  ref named. When the uncommitted files already equal the kept diff (an
  earlier answer restored it and then failed), the restore is skipped and
  said so. Nothing is ever discarded.

## Non-Goals

- Who may answer and how the command reaches the loop: approved
  `cut-the-orchestrators-load-found-on-1122` (`coding-loop/FR-757`,
  `coding-loop/FR-758`, branch `person/approve-lessons-1122`). They change the
  transport, not what the answer does to the worktree.
- Closing an ask the run can no longer take: approved
  `close-every-ask-its-run-can-no-longer-take` (`coding-loop/FR-740`).
- Why a `tasks.md` edit was left in the worktree. The answer keeps whatever
  it finds, from any source.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-790` (added). It extends the restore of
  `coding-loop/FR-005` and `coding-loop/FR-375` without modifying them.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (`answer/4`,
  `restore_kept/4`), `packages/lagrange_loop/lib/lagrange/loop/worktree.ex`
  (a `set_aside/2` beside `keep/2`).
- `packages/lagrange_loop/test/lagrange/loop/answer_uncommitted_test.exs` (new).

## Consumers

- RESHER and Lagrange loops on `dev1`. Cost: none. Escape hatch:
  `loop: [answer_keeps_uncommitted: false]` restores today's refusal.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Answers refused for uncommitted files | 2 on 2026-11-23 (REPORTED) | 0 |
| Uncommitted files lost by an answer | 0 | 0 |
