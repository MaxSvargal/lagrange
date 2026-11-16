## Context

`Lagrange.Loop.Runner.finish/3` finishes a change only when the run
converged at least one task of it (`mine != []`); then `settle/3` runs the
radius's `finish:` commands, `review/3` the reviewer, `archive/3`
`Lagrange.Loop.Finish.archive/2` (`openspec archive CHANGE --yes`, the lock
when `openspec: [lock:]` is set, one runner commit) and `land/3`
`Lagrange.Loop.Land.land/5`, which rebases on the base head, grades with
`finish_gate`, merges `--no-ff` and swaps the base. A refused archive, a
conflict or a red landing gate goes to `fix/6`, a repair run bounded by
`finish_repairs`, then `park/4`, which opens a person item keyed
`finish:CHANGE:KIND`.

A change whose tasks were all ticked before the run starts gives `pick/2`
no task; `start/7` ends the loop `converged` with nothing done
(`outcomes == [] and tasks == []`). The watch then counts the change in
`ran` (`Lagrange.Loop.Watch.ran/2`, every code loop not only orphaned) and
`decide/2` drops it from `approved` with no waiting reason. Its dependents
wait on it with "waiting on CHANGE" until someone archives it.

## Decisions

### D1. A change that arrives finished goes straight to the archive

In `finish/3`, a change with no outcome in this run whose `tasks.md` in the
worktree holds at least one task and every task ticked (`Tasks.all/2`, box
`:ticked`) takes a new path, `arrived/3`:

1. `Gatehouse.OpenSpec.ArchiveReady.reasons/2` on the worktree. Any reason
   (strict validation, a delta title the living spec lacks or another open
   change adds, an undecided SCR, a ticked task without its notes) parks the
   change through `park/4` with key `finish:CHANGE:archive_ready` and the
   reasons joined. None of these is a coder's to fix without a decision.
2. `archive/3`, then `land/3`, unchanged. Their findings go to `fix/6` as
   for any finish, so a coder repairs on the run's branch.

No `finish:` commands and no reviewer run here: the change's code reached
the base through a lane, a person or an earlier run, each with its own
review, and the diff against the base is empty. The landing's grade of the
archived tree is the gate. The events are the finish's own: `archived`,
`landed`, `finish_repair`, `finish_parked`, so `mix lagrange.loop log` and
the staging deploy's reading of `archived`/`landed`
(`Lagrange.Loop.Staging`) need nothing new.

### D2. The watch starts a finished change again, once per base commit

`Watch.read/2` gives each row `finished:`, the D1 test on the base's view.
`decide/2` keeps a finished approved row in `approved` even when it is in
`ctx.ran`, unless `ctx.tried` holds it: the changes a code loop started at
this base commit (`Loop.commit`). A run that parks leaves its person item
open, and while an open person item names the change (`ctx.person_items`,
read from `Lagrange.Loop.Inbox.items/1`) the row waits with the reason
"waiting on the person's item: REASON". Closing or answering the item lets
the next base commit try again. A crashed or refused finished run is
retried only on the next base commit, so a broken archive costs one run per
commit, not one per tick.

A finished row of radius `critical` waits with "a critical change with
every task ticked; archive it after your review with mix lagrange.loop run
CHANGE", and the tick opens a person item keyed `archive:critical:CHANGE`
for it, closed once the change is no longer an open finished critical row.
A person's `mix lagrange.loop run CHANGE` takes D1's path, so their command
is the consent. `critical` changes the loop codes itself keep
`coding-loop/FR-020`'s path with the mutation finish.

The rest of the start rule applies unchanged: pause, claims, priority hold,
stream cost, the machine's limit, locks. A finished change in a line with
open dependents runs first, so a dependent starts in the same line when
`line_tasks` allows it (`join/4`), or on the next tick after the landing.

### D3. The product's archive steps

`loop: [archive: [String.t()]]`, default `[]`, validated in
`Lagrange.Loop.Config` as a list of commands, as `staging: [smoke:]` is.
`Finish.archive/3` takes the list: after `openspec archive` and the lock,
before `git add`, it runs each with `sh -c` in the worktree, in order. The
first that exits non-zero undoes the archive (`checkout -- .`, `clean -fdq`,
as a refused archive does) and returns one finding naming the command, its
exit status and its output's last 2000 bytes. Both finishes call it, so a
change the loop codes runs the same steps. A product without the key
archives as today. The package names no product: the commands are the
product's text in its own `.gatehouse.exs`.

### D4. Contract tests move with the change; the grade proves them

`openspec archive` moves `openspec/changes/CHANGE/` to
`openspec/changes/archive/YYYY-MM-DD-CHANGE/`, `contract/` with it. The
runner neither edits, promotes nor deletes those files. What proves them is
what the product runs on the archived tree: the archive steps (D3), then
the landing's `finish_gate` before the base moves. A test that reached a
helper or a fixture by a path relative to its file fails there, and its
finding goes to a repair run.

`Finish.repair_task/4` for kind `:archive` or `:gate` on a change that has
an archived directory adds one line to the prompt: the archive moved the
change's directory to the archived path, a file under it must work from
there, and a test the product's checks want promoted (`testing/FR-080`)
moves to the live test it grades with its ledger row. The coder fixes the
open change (archive findings, after the undo) or the archived one (gate
findings, on top of the archive commit).

### D5. Enforcement

- D1: `coding-loop/FR-269/S1` to `S3` in
  `packages/lagrange_loop/test/lagrange/loop/finish_arrived_test.exs`, over
  the fixture repository and scripted agent of `finish_test.exs`.
- D2: `coding-loop/FR-269/S4` and `S5` in
  `packages/lagrange_loop/test/lagrange/loop/watch_finished_test.exs`,
  calling `Watch.decide/2` with rows and a context (pure).
- D3 and D4: `coding-loop/FR-270/S1` to `S3` in
  `packages/lagrange_loop/test/lagrange/loop/finish_archive_steps_test.exs`.

## Reuse record

- `Gatehouse.OpenSpec.ArchiveReady.reasons/2` (`verification/FR-1073`):
  the readiness reasons, used as is.
- `Lagrange.Loop.Finish.archive/2`: the archive and lock commit, extended
  with the steps argument; `Finish.repair_task/4`, extended with one line.
- `Lagrange.Loop.Runner`: `archive/3`, `land/3`, `fix/6`, `park/4`, used as
  is; only `finish/3` gains the arrived branch.
- `Lagrange.Loop.Land.land/5` (`coding-loop/FR-032`): the landing and its
  grade, used as is.
- `Lagrange.Loop.Watch.decide/2`, `read/2`, `ran/2`; `Lagrange.Loop.Inbox`
  `open/2`, `close/3`, `items/1`, as `exhausted/3` uses them.
- `Lagrange.Loop.Config`: `staging!/1`'s list-of-commands validation shape.
- `Gatehouse.OpenSpec.ArchivedScenarios` (`testing/FR-080`): not called;
  where a product enables it, its finding reaches the coder through the
  landing's grade.
- Considered and not taken: `mix gatehouse.land --archive-done`
  (`land-every-lane-through-one-queue`, draft, not built) and a new archive
  module beside the runner; both would copy the landing and repair path the
  runner already has.

## Risks

- A finished change whose landing gate stays red costs up to
  `finish_repairs` coder runs per base commit until the person item opens;
  after that it waits on the person.
- `finish_gate` on the archived tree takes as long as a landing does; the
  watch runs it in the change's own unit, never in the tick.
- Another lane edits `Watch.tick/2` (the base fetch) and the loop's health
  checks; this change touches `decide/2`, `read/2` and one call in `tick/2`.
