## Why

A parked run (a task run in state `waiting` or `stalled`) has no end but
an answer. Nothing withdraws it by command, by age, or when a newer run
of the same task replaces it, so parked runs pile up and gc keeps their
loops. A run whose answer died mid-effect, or whose restored diff was left
in the worktree, blocks the next answer with no command to clear it.
Evidence: the measurements below, recorded in design.md, `## Evidence`.

MEASURED 2026-11-16, triage of 233 parked runs on the loop host (source:
`~/loops/logs/parked-triage-2026-11-16.tsv` on dev1), by the point numbers
of the triage:

- (1) No CLI command ends a parked run: 9 runs were ended through the
  store's `:fault` action under `mix run`. `Lagrange.Loop.Inbox.withdraw/2`
  (`coding-loop/FR-248`) covers only a task the picker now skips
  (attended, waiting on an unlanded change), not a ticked task or an
  archived change.
- (2) Nothing moves a run out of `stalled`, and gc keeps every loop with a
  stalled run (`coding-loop/FR-374`): 43 runs, 26 "the turn moved no line"
  and 17 "one finding failed three times".
- (3) Parked runs have no age limit: 233 had piled up, the oldest from
  2026-11-11.
- (4) Two parked runs of one change and task can coexist: 3 found.
- (9) Restoring a kept diff leaves it uncommitted in the loop's shared
  worktree; when that run ends without parking or converging, the loop's
  other runs fail with "local changes would be overwritten": 6 loops.
- (10) An answer killed mid-effect leaves its decision set. The reaper
  (`coding-loop/FR-381`) returns the run to `waiting`, retries report
  `already applied`, and no CLI command clears the decision: 4 runs.
- (11) Several `mix lagrange.loop` commands started in one checkout stood
  on the Mix build lock at 0 CPU for 7 minutes.

## What Changes

- **`withdraw` ends a parked run by command** (`coding-loop/FR-503`).
  `mix lagrange.loop withdraw RUN|--change CHANGE [--task T] [--reason
  TEXT] [--hold] [--by orchestrator]` moves each named `waiting` or
  `stalled` run to a new state `withdrawn`, closes its inbox item, records
  who and why, and keeps its branch and kept ref.
- **A parked run whose task is done or whose change is gone is withdrawn**
  (`coding-loop/FR-504`): at each watch tick and on `status` and `inbox`,
  beside the skip rule of `coding-loop/FR-248`.
- **A parked run expires** (`coding-loop/FR-505`) after
  `loop: [parked_ttl_days:]` (default 3) with no live loop of its change.
  Its change may start once more from the run's branch; a second expiry of
  the same task and ask asks the person once.
- **One parked run per change and task** (`coding-loop/FR-506`): a newer
  park or a converged run of the same task withdraws the older parked run,
  and the store refuses a second one.
- **A decision whose effect died does not stick** (`coding-loop/FR-507`):
  a repeat answer on a run that still waits takes effect, and `mix
  lagrange.loop undecide RUN|ITEM` clears a decision by hand.
- **A restored diff is never left behind** (`coding-loop/FR-508`): a run
  that ends unparked and unconverged keeps its worktree's changes under an
  attic ref and resets the tree; an answer that finds another run's
  changes in the worktree does the same first and names it.
- **Loop commands in one checkout do not stand on the build lock**
  (`coding-loop/FR-509`).

### Already covered (cited, not re-specified)

| Point | Count | Covered by | State |
| --- | --- | --- | --- |
| (1) end a run by command | 9 runs | `coding-loop/FR-248` (picker skip only); `coding-loop/FR-395` stops a whole loop, not a run | gap: FR-503, FR-504 |
| (2) stalled forever | 43 runs | `coding-loop/FR-476`/`FR-478` retry a stalled change and ask once; the run stays `stalled` | gap: FR-505, FR-506 |
| (3) no age limit | 233 runs | `coding-loop/FR-353` ages out worktrees, but keeps every parked run's | gap: FR-505 |
| (4) duplicates | 3 | `coding-loop/FR-363` stops a new session on a parked task (implemented) | gap: FR-506 (store and supersede) |
| (9) restore leftovers | 6 loops | `coding-loop/FR-494` moves aside untracked files a ref adds, not a run's own restored diff | gap: FR-508 |
| (10) decision stuck | 4 runs | `coding-loop/FR-462` redelivers a recorded decision (approved, 0 of 5 tasks); nothing clears it by hand | gap: FR-507 |
| (11) build lock | 0 CPU, 7 min | `coding-loop/FR-450` private build for declared read-only gate commands (approved, open); `testing/FR-1229` covers test lanes | gap: FR-509 |
| (12) answer inline | median 29 min | `coding-loop/FR-461`, `FR-462` (`hand-an-answer-back-to-the-watch`, approved) | covered |

Points (5) to (8) are gc's and are in
`free-finished-loops-and-report-gc-truthfully`.

## Non-Goals

- Deciding an ask's content: withdrawing ends a question, it does not
  answer it.
- Deleting a withdrawn run's branch or kept ref. gc's rules decide that
  (`coding-loop/FR-352`, `coding-loop/FR-353`).
- Moving answers out of the CLI: `hand-an-answer-back-to-the-watch`.
- Rewriting the rows already in `failed` with a `withdrawn:` ask; they
  read as withdrawn by their ask, as today.
- Fixing Mix's build lock itself.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-503` to `coding-loop/FR-509`.

## Impact

- `packages/lagrange_loop` (app `lagrange_loop`):
  `Lagrange.Loop.Store.TaskRun` (state `withdrawn`, action `withdraw`,
  identity `one_parked_run_per_task`), `Lagrange.Loop.Inbox`
  (`withdraw/2` takes the new transition and the closed-task and
  gone-change reasons), `Lagrange.Loop.Watch` (the expiry pass and the
  restart once), `Lagrange.Loop.Reap` and `Lagrange.Loop.Decide` (the
  decision of a reaped run), `Lagrange.Loop.Runner` and
  `Lagrange.Loop.Worktree` (the attic keep), `Mix.Tasks.Lagrange.Loop`
  (`withdraw`, `undecide`, the lock wait), `Lagrange.Loop.Config`
  (`parked_ttl_days`), one migration for the identity.
- Skills: `lagrange-orchestrator` names `withdraw` and `undecide`.

## Metric

- Parked runs on the loop host: 233 on 2026-11-16; target none older than
  `parked_ttl_days`, and at most one per change and task, read from the
  store a week after the deploy.
- Hand ends through `mix run`: 9; target 0.
