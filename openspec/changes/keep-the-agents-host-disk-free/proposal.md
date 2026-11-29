## Why

Owner, 2026-11-29 (translated): "We need to analyse the whole disk and understand what we can clean on the server globally; I do not think we need this much disk for the current work, surely there is dead weight." The root filesystem of the agents host 130 (296 GB) stood at 97% used, 8.5 GB free, at 06:40Z. The lane lgdiskaudit-1129 mapped it (design.md, `## Evidence`): most of the weight is build caches of quiet checkouts and the loop's slots and parked worktrees, which the platform already has rules for, and a set of host-wide caches (the apt cache, the container engines' build caches and dangling images, core dumps, old logs) that no pass removes.

The platform's passes today:

- The health pass alerts only under 10% free (`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:29`, `coding-loop/FR-1659`), and its service passes no floor (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-health.service.j2:14`). At 10% a host doing parallel builds is hours from full, too late for a person to act.
- The daily scratch sweep (`deployment/FR-357`) runs as each loop account: its own `/tmp` entries, `mix lagrange.loop gc` in each checkout (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-scratch:61`) and its own rootless engine's prune (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-scratch:74`). Nothing prunes the system engine, the apt cache, core dumps or the logs lanes and trains leave in `~/orch` and `~/lanes`.
- The worktree sweep (`deployment/FR-1622`, `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/account.yml:150`, every `lagrange_loop_worktree_sweep_every` at `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:126`) drops the build caches of quiet worktrees; the tmpfiles rules age `/tmp` (`loop_host_tmp_age` at `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:335`) and journald holds its ceiling (`loop_host_journal_max` at `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:333`). This change reuses them and adds nothing beside them.
- gc keeps every worktree a parked run uses (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:96`). Removing those worktrees was proposed and turned down by the owner on 2026-11-24 (SCR-004 of `keep-a-hosts-workspace-under-a-ceiling`, superseded by `reclaim-the-build-caches-of-long-parked-worktrees-and-hold-new-runs-at-a-disk-floor`, `coding-loop/FR-817` to `FR-819`, approved and not built). This change does not reopen it: the gc part of the owner's ask is that approved change, named in the lane's report for the orchestrator.

## What Changes

- **An hourly disk keeper (`deployment/FR-1673`).** The loop_host role installs `lagrange-disk-keeper`, a root oneshot service and an hourly timer: the apt cache, `docker builder prune` and `docker image prune` (dangling only) on the system engine and on every rootless engine's socket, core dumps older than 3 days, `*.log` files older than 14 days under each loop account's `~/loops/logs`, `~/orch` and `~/lanes`. Each step prints what it freed; a failed step is a journal warning and the pass goes on.
- **The health floor is a switch, 20% on a loop host (`coding-loop/FR-1908`).** `mix lagrange.loop health --disk-floor PERCENT`; the role passes `lagrange_health_disk_floor`, default 20, so the alert opens while the keeper and the sweeps still have room.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-1673` (added), beside `deployment/FR-357` and `deployment/FR-1622`.
- `coding-loop`: `coding-loop/FR-1908` (added), on top of `coding-loop/FR-1659`.

## Non-Goals

- Removing a parked run's worktree, or its caches: `coding-loop/FR-817` (approved) owns the caches; the owner kept the worktree (SCR-004 above).
- Pruning the loop's warm slots: the draft `prune-and-rebuild-stale-loop-slots` owns it.
- Container volumes, containers, tagged images, databases, git mirrors: never touched.
- Converging host 130: a person's act; the keeper lands with the next converge.

## Metric

- Free share of `/` on 130: 3% on 2026-11-29 06:40Z. Target: an alert before it falls under 20%, and no host-wide cache older than an hour past its rule.

## Impact

- The loop_host role of `lagrange_host`: a script, a task file, two unit templates, defaults, one argument of the health service.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: one switch of `health`.
- Tests: `packages/lagrange_host/test/loop_host_disk_keeper_test.exs` (new) and `packages/lagrange_loop/test/lagrange/loop/worktree_sweep_test.exs`.
