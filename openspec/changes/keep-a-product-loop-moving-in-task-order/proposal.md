## Why

MEASURED 2026-11-18 on dev1 (loop database `task_runs`, 7 days): the
Lagrange loop converged 78 to 113 tasks a day, the RESHER loop 0 tasks in 7
days. One RESHER loop (`8c6f3cf9`, 2026-11-16) shows the whole pattern
(design.md, Evidence):

- Task 1.1 of `15-build-print-forms-engine` stalled, 1.2 stalled, and the
  runner went on to 2.1, 2.2, ... 4.3, one after another. 11 of them parked
  with asks like "I can't do task 4.2 in this checkout because tasks 1.1 and
  4.1 haven't landed". `Lagrange.Loop.Runner.run_tasks/3` marks the change
  held after a park but only checks the holds of other changes, so every
  later task of the same change still runs. The approved change
  `run-a-task-after-the-tasks-it-builds-on` (`coding-loop/FR-465` to
  `coding-loop/FR-468`) fixes the order, but its dependency match has two
  holes this evidence exposes: every one of these asks begins with the
  runner's own prefix `blocked: task <own id>:`, so "names an open task of
  the same change by number" matches the parked task itself; and the
  backlog pass of `coding-loop/FR-467` only takes asks that begin with
  `blocked: task ID` or `blocked on an undone task`, a wording these asks do
  not have after the prefix.
- Task 2.1 parked because "`MIX_ENV=test mix compile` ran for more than 10
  minutes as a first full build". The runner compiles a run worktree when it
  is created, but not after the base merge it does at each task start, so a
  merge that moved `mix.lock` or many sources leaves the coder a cold build
  inside a Bash call capped at 10 minutes.
- On dev1 every Lagrange preparation in 7 days was cold: 95 `prepared`
  events, mean 1476 s, max 2346 s. The host profile has neither `slots` nor
  `lanes`, so `Lagrange.Loop.HostProfile.pool/1` returns no pool and the
  warm slots of `coding-loop/FR-447` are never used. The `loop_host` role's
  profile template cannot write `slots` at all.
- MEASURED 2026-11-18 21:17 on dev1: loop `8c6f3cf9` restarted on the same
  change and ended `waiting`, exit 10, with `held ... waits on a56a271c
  task=2.1`. Task 1.1 (run `a8bfbe9f`) was answered at 18:09Z and stays
  `stalled`; the asks of 2.1, 2.3, 3.1, 3.4, 4.1, 4.2 and 4.3 all say 1.1
  has not landed. `Lagrange.Loop.Runner.hold_parked/3` (`coding-loop/FR-363`)
  holds the whole change when any picked task has a waiting run, so the one
  task that could move, 1.1, never gets a turn. Loop `501ac85f` (change 152)
  is held the same way behind 2.3 while its 1.1 (`92a9bb00`) stalls.
- The nightly whole proof of RESHER is red every night: `lagrange-prepush
  --nightly` runs `mix test.tiers` after a green `mix prepush` (3069 s on
  2026-11-18), RESHER defines no such task, and the run fails with `The task
  "test.tiers" could not be found`. `lagrange-green-failed` in
  `/srv/git/resher.git` holds `e12babfa`, so RESHER's `green` never moves.
- Nothing told anyone that a product loop stood still for a week.
  `coding-loop/FR-272` opens a stall item only while no loop of the
  repository is live, and `coding-loop/FR-431` only when the host is idle;
  dev1 was busy (load 31 to 40 on 16 cores) with 12 Lagrange run units
  against the host's limit of 12, and 9 RESHER changes waited with "the
  machine's limit of 12 loops at once".

## What Changes

- **A dependency match reads other tasks' numbers in the whole ask
  (`coding-loop/FR-528`).** It extends `coding-loop/FR-466` and
  `coding-loop/FR-467`: the runner's `blocked: task ID:` prefix and the
  parked task's own id never count; any wording that names an unconverged
  predecessor (`coding-loop/FR-465`) is a dependency wait, in the live
  match and the backlog pass alike; a withdrawn run is not started again
  and its open `ask` and `raised` items close, until every task it named
  has converged.
- **A run's tree is compiled before each task's first turn
  (`coding-loop/FR-529`).** It extends `coding-loop/FR-447` and
  `coding-loop/FR-451`: after a base merge or restore that changed a tracked
  file, the runner runs the compile itself, outside the coder's turn, under
  a deadline, records a `prepared` event, and parks the task with cause
  `machine` (`coding-loop/FR-442`) when it fails, so no coder turn pays a
  cold build.
- **A product loop that converged no task for hours raises one held ask
  (`coding-loop/FR-530`).** It extends `coding-loop/FR-272` and
  `coding-loop/FR-431`: after `progress_hours` (default 2) without a
  converged task while approved work is open, the watch keeps one
  `no_progress` item for the orchestrator naming one cause class
  (`same_task`, `parked`, `red_gate`, `no_slot`, `refused`, `other`) with
  its evidence, open while loops are live, reopened if closed by hand,
  closed by the next converged task, and the health pass keeps one
  `stall:REPO` alert beside it. Hotfix 2026-12-02: the RESHER loop on 130
  converged 1 of 23 task runs in 24 hours (17 waiting, 91 failed loops)
  with no alarm; the default falls from 6 to 2 hours and the `parked`
  class names the top park cause (`coding-loop/FR-530/S6`).
- **A waiting later task does not hold an earlier task of its change
  (`coding-loop/FR-531`).** It narrows `coding-loop/FR-363`: a waiting run
  holds its own task and the tasks that build on it, not the change; the
  earliest unticked task without a waiting run, such as an answered or
  stalled 1.1, runs first, and a loop does not end `waiting` before it ran.
- **A nightly proof of a repository with no tiers is judged by its prepush
  (`deployment/FR-426`).** It extends `deployment/FR-295`: `mix test.tiers`
  runs only when the clone defines it; otherwise the verdict is the
  prepush's and names `tiers=none`.
- **The loop host role writes the warm-slot pool into the profile
  (`deployment/FR-425`).** The profile template writes an account row's
  `slots`, defaulting to the sum of the account's `turns`, so a converged
  host runs loops from warm slots.

## Non-Goals

- The default task order. `coding-loop/FR-465` makes the previous task the
  default predecessor, so a task waits for every task of the groups before
  it, transitively; group order is implied. A barrier only at group
  boundaries is a looser rule (design.md, Open questions).
- A guaranteed share of the host's run units per product. No setting gives
  one today (design.md, Evidence, "Run units per product"); it is a
  separate change.
- The warm tooling of lanes: `mix gatehouse.worktree.warm`,
  `mix gatehouse.worktree.check` and the warm step of `mix
  gatehouse.lane.new` (changes `warm-a-worktrees-build-from-a-sibling` and
  `run-the-worktree-check-first-and-warm-new-lanes`, archived on
  `land/1117e`, not yet on `main`) cover lanes, not the loop's run
  worktrees. This change reuses their link check, it does not repeat it.
- The stall of 1.1 and 1.2 ("the turn moved no line",
  `coding-loop/FR-282`). This change only stops it from starting the tasks
  after them and makes it visible.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-528` to `coding-loop/FR-531`.
- `deployment`: ADDED `deployment/FR-425` and `deployment/FR-426`.

## Impact

- `packages/lagrange_loop`, the app `lagrange_loop`:
  `Lagrange.Loop.Runner` (the match of `park_kept/6`, the compile after
  `bring_base/4`), `Lagrange.Loop.Worktree` (the compile step on its own),
  `Lagrange.Loop.Watch` (the backlog pass, the closing of withdrawn items),
  `Lagrange.Loop.Health` (the `no_progress` item), `Lagrange.Loop.Config`
  (`prepare_minutes`, `health: [progress_hours:]`), and the per-task hold of
  `hold_parked/3`.
- `packages/lagrange_host`, the app `lagrange_host`: the `loop_host` role's
  `host_profile.exs.j2` and its defaults (`lagrange_loop_slots`), and the
  nightly step of `files/lagrange-prepush`.
- No resource, attribute or migration.

## Metric

- RESHER tasks converged a day on dev1: 0 over 2026-11-11 to 2026-11-18.
  Target at least 3 a day in the first week after the landing.
- Runs parked with an ask that names an unconverged predecessor: 11 of 13
  in loop `8c6f3cf9`. Target 0.
- Coder turns that run a full compile: unmeasured today; the `prepared`
  events of `base_merge` give it. Target 0 turns ending on a compile limit.
- Mean wall time of a run preparation on dev1: 1476 s, all cold. Target a
  `slot` or `seed` source in 90 percent of preparations.
- Loops that end `waiting` while the change's earliest unticked task has
  no waiting run: 2 on 2026-11-18 (`8c6f3cf9`, `501ac85f`). Target 0.
- Nightly RESHER whole proofs red on a missing task: every night since the
  timer was installed. Target 0; `green` moves on the first green prepush.
- Hours a product loop stood without a converged task before an item said
  so: 168 for RESHER. Target at most `progress_hours` plus one tick.
