## ADDED Requirements

### Requirement: `deployment/FR-2300` - the disk keeper's log pass stays out of checkouts and build trees

The log step of `lagrange-disk-keeper` (`deployment/FR-1682`) SHALL look for `*.log` files at most three levels below each directory of `lagrange_disk_keeper_logs` and SHALL NOT enter a directory that holds a `.git` entry (a git checkout or worktree) nor one named `.git`, `deps`, `_build` or `node_modules`. Within those bounds it SHALL remove the same files as `deployment/FR-1682` (older than `lagrange_disk_keeper_log_days`), print the same MiB line, take a path that vanishes as no failure, and report a failure the same way.

#### Scenario: a lanes directory with a deep worktree {#deployment/FR-2300/S1}
- **GIVEN** under a log directory, 20-day-old logs at its top, in `tmp/lane/` and in `x/y/`, a log 1 day old at its top, a worktree `wt` holding a `.git` file, old logs in `wt`, `wt/a`, `wt/deps/x` and `wt/a/b/c/d/e`, an unreadable directory `wt/locked`, and old logs in `x/y/z`, `x/y/z/w`, `x/node_modules`, `x/_build` and `x/deps`
- **WHEN** the keeper runs
- **THEN** the three old logs near the top are gone, every other log remains, no step fails and no `Permission denied` is printed, so the worktree was not walked
