## Decisions

### D1: one definition of no verdict

`Gatehouse.StaticCheck.lost?/1` names the exits that say nothing of a tree: 75 (no room), 124 (a deadline), 137 and 143 (a kill). `MergeDrivers.regenerate/3`, `MergeDrivers.ash_sections/2`, `Landing.checks/2` and `Landing.guards/4` answer `{:lost, output}` beside their error, and `HotfixLand` ends with 75 at the first one. Reading the status was chosen over a second pattern on the text. The wait itself is the one `lagrange-mix` has, bounded by `LAGRANGE_MIX_MAX_WAIT_S`; the landing adds no loop of its own. A tree whose step is always killed stays "later" and never red; `lane_land_later` opens an item for it after an hour.

### D2: one check with two halves

`HandbackLand.check/3` takes `land: true` (only the landing), `land: false` (all but it) or neither (both). A host whose role was not converged runs `steward` with neither and lands as before, so the platform and the units need not move together. The pass of the unit has `--no-land`.

### D3: one landing at a time

The landing takes `REPO-wt/land.lock` with the pid lock the hand-back slot uses (`Gatehouse.Handback.Slot.lock/2`), and a second one ends with exit 4, which the steward already reads as "later". Without it the daily backlog landing of the pass would remove the worktree of a landing that runs. The backlog of a repository waits for a later pass while a landing of it runs.

### D4: a lane that moved on during the landing

Hours pass between reading a report and writing its outcome. An outcome is written only when the last line of the report still names the commit that was offered.

### D5: the timer counts from the end

`OnUnitInactiveSec` starts the next landing five minutes after the last one ended. A period such as `OnUnitActiveSec` would make the health pass report the timer as missed while a landing runs for longer than two periods.

### D6: the launch command is an argv

`lane_launch` is a list of strings run with no shell in the steward's checkout of the repository, the lane's name added last. A command line in one string was rejected, since a lane's name would then need quoting. `NAME.launch` of the lane still goes first.

## Forward review

### Related changes

`start-a-lane-cut-by-a-lost-connection-again` (`coding-loop/FR-12472`) and `coding-loop/FR-12441` start lost lanes: the pass keeps doing that, now by `lane_launch` too. `coding-loop/FR-12464` halves a batch on a red that names no lane: no room no longer reaches it.

### Options

Two-way door: without the timers and `--no-land` the pass lands as before.

### Load and time budget

One landing per repository at a time, at most four lanes, 5.5 hours of the unit's 6. The runs inside it still ask `lagrange-mix` for room, so two repositories do not load the host beyond its admission.

### Complexity

Constant work per lane of a batch of four.

### Resource bounds

One lock file and one worktree per repository.

### Recursion and re-entry

The unit is a oneshot and the lock covers the other callers of the landing.

### Failure and degraded mode

A landing killed by its wall leaves a lock whose process is gone, which the next one takes over, and reports with no outcome, which it reads again. The unit then counts as failed and the health pass names it.

### Security and tenancy

The unit runs as the steward's account with the environment files the pass has. The launch command is the host owner's, from the profile the role writes. No tenant data.

### Public interface

`mix lagrange.loop steward` gains `--land`, `--no-land` and `--repo`; the host profile gains `lane_launch`; `mix gatehouse.hotfix.land` ends with 75 where it ended with a red.

### Observability

`journalctl -u lagrange-landing@REPO`, `last-landing-REPO.log` and `landing-later-REPO` in the reports directory.

### Second and third step

A landing that starts again repeats every step from the merge. Keeping the passed proofs is a change of its own.
