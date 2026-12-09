## Why

On host 178 every hourly pass of `lagrange-disk-keeper.service` (`deployment/FR-1682`, draft change `keep-the-agents-host-disk-free`) fails on 2026-12-07 with "start operation timed out" at `TimeoutStartSec=30min`, so no pass completes. The journal shows each step done in seconds except "logs in /home/<user>/lanes": `/home/gate/lanes` took 16 minutes, `/home/dev1bel/lanes` 6 minutes, `/home/dev2bel/lanes` did not finish. FR-1682 removes `*.log` files older than `lagrange_disk_keeper_log_days` "under each directory of `lagrange_disk_keeper_logs`" with no depth rule, so the script walked every lane worktree under `~/lanes` (the role passes each account's `~/lanes`, `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:435`), millions of files of deps, `_build`, `node_modules` and git objects, under `TimeoutStartSec=30min` and `IOSchedulingClass=idle` (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-disk-keeper.service.j2:9-11`) on a host at load 60 to 90. Journal and unit as read on 178: design.md, `## Evidence`.

The logs that rule targets sit near the top: `~/lanes/NAME.log`, `~/lanes/tmp/NAME/*.log`, `~/loops/logs/...`, `~/orch/...`. The build caches of worktrees are the worktree sweep's (`deployment/FR-1622`).

## What Changes

- **The log pass stays where logs live (`deployment/FR-2300`).** Under each `lagrange_disk_keeper_logs` directory the keeper looks at most three levels deep and never enters a git checkout (a directory holding `.git`), `.git`, `deps`, `_build` or `node_modules`. The age, the `*.log` pattern, the MiB report, the vanished-path rule and the failed-step rule of `deployment/FR-1682` stay as specified.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-2300` (added), bounding the log step of `deployment/FR-1682`.

## Non-Goals

- Logs inside a worktree or a build tree: the worktree sweep (`deployment/FR-1622`) and gc own a worktree's contents.
- The service's timeout, nice level or IO class.
- Converging 178: a person's act; the fix lands with the next pin bump and converge.

## Metric

- The duration of a keeper pass on 178: over 30 minutes (killed) on 2026-12-07. Target: under a minute.

## Impact

- The loop_host role of `lagrange_host`: the log step of `lagrange-disk-keeper`.
- Tests: `packages/lagrange_host/test/loop_host_disk_keeper_test.exs`.
