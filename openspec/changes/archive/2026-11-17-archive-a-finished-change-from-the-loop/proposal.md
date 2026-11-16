## Why

On 2026-11-11 a product on the loop had three approved changes with every
task ticked on its base and its gates green, still open. Two other changes
depend on one of them, and the watch logged them "waiting on" it for a day.
Nothing in the loop archives a change whose tasks were ticked outside the
run that finishes it (a lane, a person, or a run whose finish stopped
short): the runner's finish (`coding-loop/FR-020`) needs a task the run
converged itself, a code loop started on such a change converges with no
work and archives nothing, and the watch never starts a change again once a
code loop of it ran.

The orchestrator archived them by hand with `openspec archive` and the
product's own checks, and pushed. The next prepush failed: each archived
change's tests under `contract/` had moved one directory deeper, with paths
relative to the test file and no `test_helper.exs` beside them. Archiving by
hand graded nothing on the archived tree before it reached the base.

## What Changes

- **The runner finishes a change that arrives finished
  (`coding-loop/FR-269`).** In a code loop, a change with no open task and
  at least one ticked task skips the coder, the finish commands and the
  reviewer: its code is already on the base. The runner checks it with
  `Gatehouse.OpenSpec.ArchiveReady`, archives it in one runner commit and
  lands it through `Lagrange.Loop.Land`, which grades the archived tree with
  `finish_gate` before the base moves. A finding of the archive or of the
  landing's gate goes to a repair run as in `coding-loop/FR-020`; a reason
  `ArchiveReady` gives parks the change with an inbox item naming it.
- **The watch starts it again.** An approved change with no open task is
  started by the watch even when a code loop of it ran before, once per base
  commit, unless an open person item of the inbox names it. A `critical` one
  is not started: it opens a person item that names
  `mix lagrange.loop run CHANGE` as the way to archive it after their review.
- **A product's archive steps (`coding-loop/FR-270`).** `loop: [archive:]`
  in `.gatehouse.exs` lists shell commands the runner runs in the worktree
  after `openspec archive` and the lock, before the archive commit, in both
  finishes. A failing command undoes the archive and is a finding with its
  output's tail.
- **What `contract/` tests become.** The archive moves them with the change
  directory and changes nothing in them. The archive steps and the landing's
  `finish_gate` run on the archived tree, so a test the move breaks is a
  finding before the base moves. The repair prompt of an archive or landing
  finding states the move, `openspec/changes/CHANGE/` to
  `openspec/changes/archive/DATE-CHANGE/`, so the coder makes such a test
  run from there, or promotes it where the product's checks ask for that
  (`testing/FR-080`).

## Non-Goals

- Archiving a change whose base holds an unticked task, or a `critical`
  change without a person.
- Reviewing work that is already on the base. A lane's own review, or the
  person's, covered it before it landed.
- A separate sweep command. `land-every-lane-through-one-queue` keeps its
  `--archive-done` sweep (`coding-loop/FR-157`) for lanes; this change is
  the loop's path and reuses the same `openspec archive` call.
- Promoting contract tests or rewriting their paths by the platform. Where
  a test lives after the archive is the product's rule; the platform grades
  the archived tree and hands a failure to a coder.
- Pushing. `push: true` keeps its meaning from `coding-loop/FR-020`.
- Reading the verdict record of `testing/FR-1034` as a green base; the
  landing's grade proves the archived tree instead.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-269` and `coding-loop/FR-270`.

## Consumers

- Lagrange's own server loop, through `.gatehouse.exs`: its changes ticked by local lanes archive without the orchestrator; it sets no `archive:` steps, since `finish_gate` already runs `mix openspec.check`.
- RESHER's loop host: its finished changes archive themselves, and its `loop: [archive:]` lists `openspec validate --all --strict`, `mix resher.contract.verify` and `mix resher.coverage --check`.

Cost: one branch in the runner's finish, one key in the loop's settings, one start-rule clause and one prompt line.
Escape hatch: `mix lagrange.loop pause` holds every start; a product that wants archives by hand claims the change (`mix lagrange.loop claim CHANGE`), which keeps the watch off it.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Runner` (the finish of a change that
  arrives finished), `Lagrange.Loop.Finish` (archive steps, repair text),
  `Lagrange.Loop.Watch` (the start rule for finished changes),
  `Lagrange.Loop.Config` (`archive:`).
- A product: one optional `loop: [archive: [...]]` list in its
  `.gatehouse.exs`. A product without it archives as today.
