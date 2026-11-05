## ADDED Requirements

### Requirement: `coding-loop/FR-158` - each landing sweeps every landed lane, worktree and branch

After each landing entry ends, landed or returned, the lander SHALL run
the sweep, and `mix gatehouse.lanes.sweep [--dry-run]` SHALL run the
same on request. The sweep SHALL first remove worktrees by
`testing/FR-1060`, then delete with `git branch -d` each local branch
matching `lanes: [branches:]` (default `lane/*` and `loop/*`) whose tip
the base holds, as `testing/FR-1060` defines held, and that no worktree
has checked out. It SHALL never pass `--force` or `-D`, and SHALL keep a
branch the base does not hold whatever its age. It SHALL print the
counts of worktrees and branches removed and kept and the bytes freed.
A failure of the sweep SHALL be printed and SHALL NOT change the
entry's outcome. `--dry-run` SHALL print what would go and change
nothing.

#### Scenario: a merged branch without a worktree {#coding-loop/FR-158/S1}
- **GIVEN** a fixture repository with `lane/a` merged into the base and no worktree for it, and `lane/b` with one commit the base lacks
- **WHEN** `mix gatehouse.lanes.sweep` runs
- **THEN** `lane/a` is gone, `lane/b` remains, and the output counts one branch removed and one kept

#### Scenario: the lander sweeps after a landing {#coding-loop/FR-158/S2}
- **GIVEN** a landing queue with one entry, and two other lanes already merged into the base, one with a clean worktree and one without a worktree
- **WHEN** the lander lands the entry
- **THEN** the landed lane, the two merged lanes and the clean worktree are gone, and the landing's summary prints the sweep's counts

#### Scenario: the sweep never forces {#coding-loop/FR-158/S3}
- **GIVEN** a merged lane whose worktree holds an untracked file, a `git` on the path that records its argument lists, and a branch the base does not hold
- **WHEN** `mix gatehouse.lanes.sweep` runs
- **THEN** no recorded call holds `--force` or `-D`, the worktree, its file and both branches remain, and each kept item is printed with its reason

#### Scenario: a failed sweep does not fail a landing {#coding-loop/FR-158/S4}
- **GIVEN** a queue entry that lands, and a sweep whose branch deletion git refuses
- **WHEN** the lander runs the entry
- **THEN** the entry's outcome is `landed`, and the output names the branch git refused

#### Scenario: a dry run {#coding-loop/FR-158/S5}
- **GIVEN** the repository of S1
- **WHEN** `mix gatehouse.lanes.sweep --dry-run` runs
- **THEN** it prints `lane/a` as would go, and every ref and worktree is as before

### Requirement: `coding-loop/FR-159` - the sweep reports the stale unlanded lanes by age

The sweep SHALL end with the unlanded lanes, branches matching `lanes:
[branches:]` whose tip the base does not hold, whose tip commit is older
than `lanes: [stale_after_days:]` (default 3), oldest first. Each row
SHALL give the branch, its age in whole days, its commits ahead of and
behind the base, its worktree state (`none`, `clean` or `unclean`), the
OpenSpec changes its tree holds that the base lacks, and its last
commit's subject. With none, it SHALL print `stale lanes: none`. The
section SHALL change no ref, index or worktree file.

#### Scenario: oldest first {#coding-loop/FR-159/S1}
- **GIVEN** three unlanded lanes whose tips are 1, 4 and 9 days old, the 9-day one with a worktree holding an uncommitted file
- **WHEN** `mix gatehouse.lanes.sweep` runs
- **THEN** the stale section lists the 9-day lane then the 4-day lane, the first with `unclean`, and not the 1-day lane

#### Scenario: a lane's own change is named {#coding-loop/FR-159/S2}
- **GIVEN** a stale lane whose tree holds `openspec/changes/x/` and a base without it
- **WHEN** the sweep runs
- **THEN** the lane's row names `x`

#### Scenario: nothing stale {#coding-loop/FR-159/S3}
- **GIVEN** a repository whose unlanded lanes are all under a day old
- **WHEN** the sweep runs
- **THEN** it prints `stale lanes: none`

### Requirement: `coding-loop/FR-160` - an abandoned lane is one person item with a recommended answer

`mix gatehouse.needs_person` SHALL list each unlanded lane whose tip is
older than `lanes: [abandon_after_days:]` (default 7) as one
`stale-lane` item anchored at `branch:<name>`, with blast radius
`contained`. When `git merge-tree --write-tree` of the lane and the base
reports no conflict, its recommendation SHALL be `hand it back and land
it` with the command `mix gatehouse.handback` in the lane's worktree,
or `git worktree add` then that command when it has none. Otherwise its
recommendation SHALL be `close it` with the reason naming the
conflicting paths and the command `git branch -D <name>`, which no
command of the platform runs. The items of other types that only that
lane holds (`verification/FR-1119`) SHALL be folded into the lane's item
and named in its `covers`.

#### Scenario: a clean old lane {#coding-loop/FR-160/S1}
- **GIVEN** an unlanded lane 9 days old that merges with the base without conflict, with no worktree
- **WHEN** `mix gatehouse.needs_person` runs
- **THEN** it lists one `stale-lane` item for it, recommending `hand it back and land it`, with a command that adds a worktree and runs `mix gatehouse.handback`

#### Scenario: a conflicting old lane {#coding-loop/FR-160/S2}
- **GIVEN** an unlanded lane 12 days old that conflicts with the base in two paths
- **WHEN** `mix gatehouse.needs_person` runs
- **THEN** its item recommends `close it`, names both paths, and prints `git branch -D <name>`, and the branch still exists after the command

#### Scenario: a lane's own items fold in {#coding-loop/FR-160/S3}
- **GIVEN** a 9-day-old lane whose tree alone holds an open SCR
- **WHEN** `mix gatehouse.needs_person --json` runs
- **THEN** the SCR is not listed apart, and the lane's item names the SCR's id in `covers`

#### Scenario: a young lane is not an item {#coding-loop/FR-160/S4}
- **GIVEN** an unlanded lane 4 days old
- **WHEN** `mix gatehouse.needs_person` runs
- **THEN** no `stale-lane` item names it
