## ADDED Requirements

### Requirement: `coding-loop/FR-817` - gc reclaims the rebuildable caches of a worktree parked longer than a bound

For a worktree `mix lagrange.loop gc` keeps for a parked run (`coding-loop/FR-374`), that is not a warm slot and that no turn holds, and whose park is idle longer than `loop: [parked_cache_hours:]` (default 24, `nil` turns it off), gc SHALL remove the `_build` and `deps` directories at the worktree's root and directly under `packages/*/` and `apps/*/` that git reports as ignored and that hold no tracked file. It SHALL keep every tracked file, every untracked file that is not ignored, the index, the worktree, its branches and the run's kept ref. Idle time SHALL be read from the store: the newest of the parked run's start and the loop's last event. A worktree holding a file of another account SHALL be skipped whole and named. With `--dry-run` gc SHALL remove nothing and list what it would remove.

#### Scenario: a long park loses its caches and keeps its source {#coding-loop/FR-817/S1}
- **GIVEN** a loop with a `waiting` run idle 30 h, its worktree holding a committed file, an uncommitted edit, an untracked file `notes.txt`, and ignored `_build`, `deps` and `packages/a/_build`
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the three cache directories are gone, the committed file, the edit and `notes.txt` are unchanged, `git status --porcelain` prints the same lines as before, and the loop is still listed `parked ... (kept)`

#### Scenario: a short park and a held worktree keep their caches {#coding-loop/FR-817/S2}
- **GIVEN** one parked worktree idle 2 h and one idle 30 h whose run an answer has set back to `running`
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** both keep `_build` and `deps`

#### Scenario: a tracked or unignored directory is never removed {#coding-loop/FR-817/S3}
- **GIVEN** a parked worktree idle 30 h whose `deps` directory holds a tracked file, and whose `_build` is not ignored by `.gitignore`
- **WHEN** `mix lagrange.loop gc` runs, then `mix lagrange.loop gc --dry-run` on a copy
- **THEN** neither directory is removed, and the dry run lists nothing for that worktree

### Requirement: `coding-loop/FR-818` - the watch starts no new loop below a disk floor and warns before it

Before the watch starts a loop it SHALL read the free bytes of the loop root's volume. Below `loop: [disk_floor_gb:]` (default 10, `0` turns it off) it SHALL first run the reclaim of `coding-loop/FR-817` with no idle bound, oldest park first, stopping once free is at least twice the floor, then read again; if free is still below the floor it SHALL start no new loop and give each ready change the wait reason `disk: N GiB free, below the floor of F GiB`. Below twice the floor it SHALL print one `warn: disk` line per tick naming the free space and the five largest parked caches. It SHALL NOT stop a running loop or an answer to a parked run. An unreadable disk SHALL start loops as before and print one `warn: disk unreadable` line.

#### Scenario: below the floor after the reclaim, no loop starts {#coding-loop/FR-818/S1}
- **GIVEN** a floor of 10 GiB, free readings 6 GiB then 7 GiB after the reclaim, one ready change and one running loop
- **WHEN** the watch ticks
- **THEN** the reclaim ran once, no loop starts, the ready change waits with `disk: 7 GiB free, below the floor of 10 GiB`, and the running loop goes on

#### Scenario: the reclaim lifts the floor, and the warn band {#coding-loop/FR-818/S2}
- **GIVEN** a floor of 10 GiB and free readings 6 GiB then 25 GiB after the reclaim, then on the next tick 15 GiB
- **WHEN** the watch ticks twice
- **THEN** the first tick starts the ready change, and the second prints one `warn: disk` line with `15 GiB` and starts loops as usual

### Requirement: `coding-loop/FR-819` - a cache reclaim reports what it freed

Each cache reclaim of `coding-loop/FR-817` and `coding-loop/FR-818` SHALL print one line per worktree, `reclaimed caches of PATH (parked Nh): X GiB` (`would reclaim` in a dry run), and one total line with the free disk before and after, and the watch SHALL record one `cache_reclaim` event holding the worktrees, the bytes and the two readings. A worktree skipped for another account's file SHALL be named with the owner.

#### Scenario: the report and the event {#coding-loop/FR-819/S1}
- **GIVEN** two parked worktrees idle 30 h with caches of 1 GiB and 2 GiB, and a third holding a `deps` file owned by another account
- **WHEN** the watch's reclaim runs
- **THEN** it prints two `reclaimed caches of` lines with `1.0 GiB` and `2.0 GiB`, a total of `3.0 GiB` with free before and after, a line naming the third worktree and the owner, and one `cache_reclaim` event with the same numbers
