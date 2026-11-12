## Why

On the dev server on 2026-11-09, loop 0e583487 ran
`fix-three-load-and-selection-holes-found-on-1109` from a base that lacked
`name-the-load-flakes`, which landed later at b1f753462. Two tasks parked
asking for it. The person answered "main has it now; merge main into this
loop branch". The coder refused: its prompt's stop rule says the runner
commits and the coder makes no commit. The turn ended `stalled - the turn
moved no line`. Nothing in `Lagrange.Loop.Runner` brings a moved base into a
loop branch; only a dependent's branch is cut from its dependency's. So an
answer that needs work landed after the loop started cannot be acted on.

## What Changes

- `coding-loop/FR-253`: before a task's turn and before an answer's turn,
  the runner fetches the base's remote and, when the base holds commits the
  loop branch lacks, merges the base into the branch as the runner and
  records `base_merged`. A conflict leaves HEAD and the tree as they were,
  records `base_conflict` and parks the task with the conflicting paths. An
  answer's kept diff goes back on top of the merged branch; a kept diff that
  conflicts with the base is a conflict too.
- The coder's stop rule says the runner merges the base before each turn, so
  the coder makes no merge of its own.

## Non-Goals

- The finish stage and the landing keep their own base handling
  (`Lagrange.Loop.Land` rebases on the base head).
- No merge of a dirty tree or of one with a merge in progress; see design D2.
- The watch's start rule is untouched.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-253`.

## Impact

- `lagrange_loop`: `Runner` (task start and `answer/4`), `Git`
  (`fetch_base/2`, moved from `Watch`), `RolePrompt` (the coder's stop rule).

## Consumers

- Axonn, Reelsberry, RESHER: a loop run of theirs picks up landed work
  before each turn. Cost: none in code.
