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

## Evidence

- RESHER loop on gate@178, `mix lagrange.loop log` in `~/loops/resher`, 2026-12-15: `refused_start` for
  `19-build-settlements-engine` (13651b0a8650, `Task: 5.3`, subject ending `(partial)`),
  `178-load-reference-data-from-official-sources` (7d1f22cda85a, 7161be6c2203, `Task: 8.2`) and
  `18-add-stock-ledgers-and-moving-average` (`lane/rs18d-1214`, `lane/rsland-1214`, both conflicting with `main`).
- `packages/lagrange_loop/lib/lagrange/loop/preflight.ex`: before this change `carried/1` returned every finding of
  `Gatehouse.OpenSpec.Carried` as a refusal.

## Forward review

### Related changes

- `refuse-to-restart-work-a-landed-or-handed-back-branch-holds` (`coding-loop/FR-10011`, approved): narrowed for the loop's run by SCR-002 there.
- `count-only-agent-work-in-gaming-and-carried-refusals` (`coding-loop/FR-10024`, draft): drops the no-task arm; this change keeps its reader.
- The returned-landing repair (`coding-loop/FR-641`) and the standing merge turn (`coding-loop/FR-470`): reused, not changed.

### Options

Two-way door: reverting `Preflight.carried/1` to the reader's findings restores the refusals; no stored format changes.
Considered and dropped: a separate conflict-resolution turn for hand-backs, which would duplicate FR-470 and FR-641.

### Load and time budget

One `git merge-tree` per hand-back carrying a started change, once per loop start; milliseconds on a repository the
size of RESHER.

### Complexity

One reader function, one runner function, one preflight clause.

### Resource bounds

None: the notes are one line per carrying commit or hand-back.

### Recursion and re-entry

None. A continued hand-back that lands is held by `origin/main`, so the next start does not see it.

### Failure and degraded mode

A `git merge-tree` that cannot run counts as no conflict, so the hand-back refuses as before.

### Security and tenancy

None: the run starts from a branch of the product's own `origin`, as `--from` does.

### Public interface

`Gatehouse.OpenSpec.Carried.loop_start/2` (new); the preflight start map takes an optional `carry`.

### Observability

The notes are in each coder prompt; the run's start ref is in its `loop_started` event's `branches`.

### Second and third step

The same continuation for `mix gatehouse.lane.new --change`, if the orchestrator's lanes hit conflicting hand-backs.
