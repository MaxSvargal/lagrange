## Why

A started run must reach a verdict and a recorded answer must reach its run. On the loop host 130 most runs end with neither: the host, its build or the harness ends them, and the loop counts that against the change, or waits on the wrong thing (`## Evidence`; the orphan record at `packages/lagrange_loop/lib/lagrange/loop/watch.ex:2018` and the ended delivery at `packages/lagrange_loop/lib/lagrange/loop/watch.ex:2685`).

## Evidence

- MEASURED 2026-12-04 on 130 (loop database `lagrange_loop_dev1`, exported 05:15Z), 7 days: Lagrange loop 10 converged and 234 failed, RESHER loop 9 converged and 164 failed (`loops-by-day.tsv`).
- MEASURED 2026-12-04, 7 days: 250 `orphaned` events. Of the 40 newest, 38 end on a host or build line the watch never classed: `lagrange-mix: the seat sent no build`, `Can't continue due to errors on dependencies`, `could not compile dependency`, `N idle cores of 64, below the floor of 16`. Each `orphaned` event reads systemd `Result=success` because the transient unit is already collected, so `Crashes.unit_class/1` never saw the failure, and each counted towards the orphan limit (`coding-loop/FR-015`) that ends the change.
- MEASURED 2026-12-04, 7 days: 188 `delivery_failed` events. 100 "its delivery lagrange-answer-H ended without a result" (no reason recorded), 67 "take a slot ... from branch" (49 of them `{:dirty, "?? packages/resource_tree/"}` on RESHER, fixed on `main` by b3ec846068 and not yet in RESHER's pin), 15 "no free slot ... in 30 minutes" that used up the decision's three tries. In the last 12 hours of delivery units: 67 `restore refs/loop/H/N: Your local changes ... would be overwritten` and 2 `cannot switch branch while merging`, each repeated every tick on the same run: an earlier delivery left the kept tree restored and uncommitted, and every later one refused on it.
- MEASURED 2026-12-04: run ead93a37 (`report-a-base-advisory-as-a-base-finding` 2.2) parked on a person ask "the repository's hook refused the task commit" after the hook printed "the gate on tree ... exited 0 but recorded no green verdict (stopped by a signal?)"; the runner judged it the hook's, not the harness's.
- MEASURED 2026-12-04, 40 newest `crashed` events: 27 of class `change`, every one the host's: `Postgrex.Error 57014 query_canceled` in `Hold.lift` (24), `UndefinedFunctionError ... Lagrange.Loop.Causes.cause_shape/1 is undefined or private` wrapped in `Ash.Error.Unknown` (1), a `MatchError` on "1 idle cores of 64, below the floor of 16" (1), and a `File.Error` on a slot path whose directory was gone (1). 12 events name a module "not available": `lagrange-mix` keeps the newest four builds of a repository and removed older ones with `rm -rf` while a loop VM still loaded modules from them.
- MEASURED 2026-12-04: 8 `session:waiting` alerts on `~dev2/.claude` "its loop resumes it after the reset at 2026-12-05T22:00:00Z" for turns of 2026-11-30 whose changes ran again on 2026-12-02 on other accounts; `Sessions.pass/1` resumed a stopped lane session only on its own account after that account's reset.

## What Changes

- A loop unit's end is classed from its journal tail too: a build, gate-host or disk line is a platform end (`coding-loop/FR-324`). A change whose newest loops ended so waits the crash backoff from the newest end and starts again; such ends count towards no orphan limit (`coding-loop/FR-015`).
- A crash whose message names a Lagrange module not available, a cancelled query, a busy gate host or a file whose directory is gone is a platform crash (`coding-loop/FR-324`).
- `lagrange-mix` holds a shared lock on the build a loop VM runs on for the VM's life, and evicts only builds no VM holds (`deployment/FR-1676`).
- A delivery always records its result: an answer that raises records `delivery_failed` with the error, an ended delivery unit records its last journal lines, and a delivery that waits for a slot or that the host ended waits in line without using up a try (`coding-loop/FR-462`). Before switching to the run's branch the answer keeps whatever an earlier delivery left in the worktree under `refs/loop/RUN/left-MS` and cleans it, so the kept tree restores (`coding-loop/FR-375`).
- A runner commit the hook refused because its gate exited 0 with no verdict is made once more; refused again, the run parks as a harness fault, never as the change's red or the hook's ask (`coding-loop/FR-826`).
- A lane session stopped on a usage limit resumes at once on another pool account with no hold, and a `limited` slot turn record moves off its reset while an account has room, so no alert says the work waits for one account's reset (`coding-loop/FR-013`, `coding-loop/FR-1886`).

## Consumers

- The Lagrange loop on 130, through its watch, `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: a run the host or its build ended waits the crash backoff and starts again instead of failing the change, and every answer records a result.
  - Cost: none; `mix lagrange.loop health` passes the profile's account pool to `Sessions.pass/1`.
  - Escape hatch: `mix lagrange.loop resume --change` still restarts a change by hand; the orphan limit still ends a change whose loops end on its own errors.
- RESHER's loop, once its pin of Lagrange reaches this change: the same on its runs, and its delivery units stop refusing on a tree an earlier delivery left.

## Non-Goals

- The busy check host itself: seat count, the idle-core floor and the light-gate local rule stay as they are; this change only stops a busy host from ending a run.
- RESHER's pin of Lagrange: the dirty-slot fix it lacks is on `main` already.
