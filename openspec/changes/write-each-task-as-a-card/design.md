## Context

`Gatehouse.OpenSpec.Tasks` reads a task's markers; `Lagrange.Loop.Schedule` builds the order of `coding-loop/FR-348`
from `{after:}`, task numbers in the text and shared paths. `Lagrange.Loop.PlanCheck` already requires `{tokens: N}`
within `task_share` of `session_tokens` on every open task that waits on no one.

## Decisions

- **D1. Markers, not a new file.** The card lives on the task line as markers the parser already reads, so a task stays
  one line plus its Verify text and no second source can drift from it.
- **D2. `after`, not `needs`.** The request named the field "needs"; `{needs:}` already means a host resource
  (`coding-loop/FR-443`, 25 uses), and `{after:}` already means a task edge (527 uses). The card reuses `after` and
  widens it to `CHANGE#ID`.
- **D3. One turn is the plan check's bound.** "Fits one turn" is `{tokens: N}` within `task_share` of `session_tokens`,
  the bound `PlanCheck` already holds; no second size rule.
- **D4. Filled fields are marked.** `{filled: writes reads}` lets a reviewer see what the planner inferred and lets a
  person overwrite it; the planner never rewrites a field without the mark.
- **D5. A write path either exists or is `new:`.** That is the only way the lint can tell a typo from a new file.

## Risks / Trade-offs

- [Longer task lines] -> the markers replace prose that today names the same paths; the fill keeps the cost off the
  author.
- [A wrong inferred edge] -> it is marked `filled` and visible in `run --dry-run`; a person edits it.

## Evidence

MEASURED 2026-12-06 by the orchestrator (brief of lane lgconveyor-1206), RESHER: 204 open changes, 6562 task lines,
4170 (64%) naming a file path, 75 lines declaring a dependency, 79% of task time waiting on a dependency, longest
chain 18.

MEASURED 2026-12-06 by lane lgconveyor-1206 in this repository at `baca39ef6`, first lines of open tasks
(`- [ ] N.M`) of `openspec/changes/*/tasks.md`: 3515 open tasks; 420 with `{after:`, 379 more naming a task by
number (`after N.M`), 1912 with `{tokens:`, 1934 naming a file with an extension in backticks, 1665 naming a scenario
id; no `{writes:` or `{reads:` marker anywhere. Marker counts over all open tasks.md: `{tokens:` 3379, `{after:` 527,
`{person:` 90, `{needs:` 25.

## Forward review

### Related changes

- Builds on `run-a-task-after-the-tasks-it-builds-on` (task edges inside a change). Feeds
  `check-a-change-ready-before-it-is-approved`, `start-the-task-with-the-longest-chain-first` and
  `stack-the-next-task-on-a-running-gate`. Lane lgtaskpar-1206 (file-level edges, batching) reads the cards.

### Options

Two-way door: the markers are additive; a task without them is read as today.

### Load and time budget

The lint reads the change's tasks and `git ls-files` of the base once: under 1 s for a change of 50 tasks. The fill
runs inside the plan run's turn.

### Complexity

O(tasks + edges) per change; the cycle walk is O(tasks + edges) over all open changes.

### Resource bounds

No process, no store; the markers live in `tasks.md`.

### Recursion and re-entry

A second fill pass changes nothing: filled fields carry the mark and are recomputed only from the tree.

### Failure and degraded mode

A field the plan run cannot fill stays missing and is named by the lint; nothing is guessed.

### Security and tenancy

n/a: reads the repository only.

### Public interface

New task markers `{writes:}`, `{reads:}`, `{proves:}`, `{filled:}`, and `CHANGE#ID` in `{after:}`;
`Gatehouse.OpenSpec.Card.lint/2`. Compatible: no marker changes meaning.

### Observability

`run --dry-run` prints each task's card; the lint's findings print in the plan check.

### Second and third step

A product's planner reads the same markers; the console can draw the task graph from them.
