## Context

`Gatehouse.OpenSpec.Carried` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/carried.ex`) finds what carries a
change: unlanded `lane/*` hand-backs and landed commits whose `Task:` trailer names an open task. Before this change
`Lagrange.Loop.Preflight.carried/1` turned every finding into a refusal of the run.

## Decisions

- D1. A landed commit carrying an open task never refuses the loop. It holds a part of the task (a `(partial)`
  subject, a gates task still to confirm) or all of it; the coder can tell from the tree and its records, a refusal
  cannot. The note goes through the run's existing `:notes` option, which every coder prompt prints under "Notes for
  this run" (`Lagrange.Loop.Prompt`).
- D2. A hand-back blocks only while it can land: `git merge-tree --write-tree` of its head into `origin/main` with
  `--attr-source` of the empty tree, so no merge driver runs (as `landed?/4` does), exits 1 on a conflict.
- D3. A conflicting hand-back is continued through the run's existing `from` map (`--from`): the change's branch starts
  at `origin/lane/NAME`. The runner already brings the base before each task (`coding-loop/FR-253`); a conflict goes
  to the standing merge turn (`coding-loop/FR-470`) or, at a landing, to the returned landing's repair
  (`coding-loop/FR-641`, `land_returned`). No second conflict path is added. An explicit `--from` for the change wins.
- D4. Of several conflicting hand-backs the newest is continued; an older one whose work the newer holds lands with it
  (`landed?/4` then holds it), any other is continued by the next run.
- D5. The reader runs once per start: the runner passes its result to the preflight as `start.carry`.

## Risks / Trade-offs

- A run continuing a hand-back starts from an older base; the base merge before its first task brings `main`. Under
  `standing: [base_moved: :ask]` that conflict parks with an ask instead of a merge turn, as any base conflict does.
- A landed commit that holds a whole task gets one coder turn to tick it instead of a refusal; a false refusal held the
  change for good.
