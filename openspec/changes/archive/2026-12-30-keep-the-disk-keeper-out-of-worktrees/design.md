## Context

`deployment/FR-1682` (draft change `keep-the-agents-host-disk-free`) gives the keeper one log step per directory of `lagrange_disk_keeper_logs`, by default each loop account's `~/loops/logs`, `~/orch` and `~/lanes`. The step ran one unbounded `find DIR -type f -name '*.log' -mtime +N -delete`. `~/lanes` holds the lane worktrees themselves, so the step walked every worktree's deps, `_build`, `node_modules` and git objects.

## Decisions

- **D1. Three levels, no checkout.** The logs the rule targets are `~/lanes/NAME.log` (level 1), `~/lanes/tmp/NAME/*.log` (level 3) and the loop's and orchestrator's logs at the same depths. A log inside a worktree belongs to the worktree and its sweep (`deployment/FR-1622`).
- **D2. A bash walk lists the directories, one `find -maxdepth 1` removes.** A `find -exec test -e {}/.git` prune forks once per directory; 200 passes over the churning tree of `deployment/FR-1682/S7` then ran past the test's three minutes on 178. A glob walk tests `.git` with the shell's own `test` and forks one `find` per log directory. `-delete` stays, so the vanished-path and MiB rules of `old_files` are unchanged.
- **D3. Names left out:** `.git`, `deps`, `_build`, `node_modules`, any directory holding `.git`, and symlinks (the walk never leaves the tree it was given).

## Risks / Trade-offs

- [An old log deeper than three levels or inside a worktree stays] -> none is written there by the platform's lane, train or loop tools today; the worktree sweep and gc own a worktree.

## Evidence

MEASURED 2026-12-07 on 178, read-only copy of `journalctl -u lagrange-disk-keeper` (orchestrator's brief of lane lgdiskkeep-1207): the 15:00 pass printed "logs in /home/dev3bel/orch" at 15:00:15, "logs in /home/gate/lanes" at 15:16:02, "logs in /home/dev1bel/lanes" at 15:22:08, "logs in /home/dev2bel/lanes" never; at 15:30:00 systemd wrote "start operation timed out. Terminating."; the 14:00 pass ended the same way at 14:30:00. Every other step of a pass took under 10 seconds. The unit: `TimeoutStartSec=30min`, `Nice=19`, `IOSchedulingClass=idle`.

MEASURED 2026-12-07 on 178 in `/home/dev3bel/lanes`: the `*.log` files at most three levels down sit at level 1 (`NAME.log`, 16 files) and level 3 (`tmp/NAME/precommit.N.log`, 4 files).

## Forward review

### Related changes

- Bounds the log step of `keep-the-agents-host-disk-free` (`deployment/FR-1682`, draft). The worktree sweep (`deployment/FR-1622`) keeps the build caches of worktrees.

### Options

Two-way door: the bound narrows what one step looks at; widening it back is one line.

### Load and time budget

One pass reads the directories at most two levels under each log directory outside checkouts: on 178 a few hundred directories, under a second per log directory, against 16 minutes before.

### Complexity

O(directories within two levels, outside checkouts) per log directory; independent of a worktree's size.

### Resource bounds

One `find` per log directory; the directory list is held in one bash array.

### Recursion and re-entry

A second pass finds nothing older to remove; the timer starts no pass while one runs (oneshot).

### Failure and degraded mode

A directory that vanishes is no failure, as before; an unreadable directory outside a checkout fails the step as before, and the other steps still run.

### Security and tenancy

n/a: the keeper runs as root over the same directories; the walk follows no symlink.

### Public interface

None: the script's switches and the role's variables are unchanged.

### Observability

The step's `freed N MiB: logs in DIR` line, and the pass's duration in the journal.

### Second and third step

None planned.
