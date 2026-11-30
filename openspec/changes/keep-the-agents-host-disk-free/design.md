## Context

The agents host 130 runs the loop (dev1), the lanes and trains of the orchestrator (dev2), the gates' shadows and the products' databases on one 296 GB root filesystem. The platform has four removal passes: gc (`coding-loop/FR-026`, `FR-352`, `FR-353`), the daily scratch sweep per account (`deployment/FR-357`), the worktree sweep of quiet build caches (`deployment/FR-1622`) and the health pass's disk alert (`coding-loop/FR-1659`). This change adds the host-wide caches no pass owns and moves the alert up.

## Evidence

Measured on 2026-11-29 by the lane lgdiskaudit-1129 on 130, read-only, with `sudo du -xh --max-depth=3 /` (niced, idle I/O) and per-directory `du -xsm`:

- `df /` at 06:40Z: 8.5 GB free (97%). `du` mapped 220 GB; the rest are the paths a lane may not measure below (one line each: `/home/dev1/loops/_loop/slots/lagrange-8671cc63` 32 GB, `/home/dev1/1c-dump` 4.6 GB, `/home/dev1/RESHER_2027_2` 681 MB).
- Build caches (`_build`, `deps`, `node_modules`) of quiet checkouts: 8.4 GB in 13 Axonn worktrees under `/home/dev2/core-1124/wt`, 3.6 GB in 27 cache dirs of finished lane and train checkouts in `/home/dev2/orch`. The worktree sweep's roots are `~/lanes`, `~/trains`, `~/orch` and the loop's worktrees (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:127`); its timer is not installed for dev2 on 130 (`systemctl --user list-timers` lists only a launchpad timer), so the host has not been converged with it.
- Dead worktrees: 140 source-only worktrees in `/home/dev2/orch` (19.1 GB), each clean and its HEAD on a ref of `/srv/git/lagrange.git` or `/srv/git/resher.git`.
- `/tmp`: 11.2 GB in 4417 entries, 2.9 GB of them dev2's; 660 dev2 entries untouched 3 days and held by no process: 2.8 GB.
- Host-wide caches: the apt cache 121 MB, journal 537 MB (under its 500M ceiling plus the active file), the rootless engine of dev1 3.3 GB of unused images (none dangling), the build cache 1.1 GB all in use, `/var/log/syslog.1` 1.3 GB, `/var/crash` 1.5 MB. No pass prunes the system engine or the apt cache, and `lagrange-scratch` prunes only the account's own engine, daily.
- The health pass alerted all morning at 3% free (its floor is 10%), and nothing acted on it: the alert's act names the worktree sweep, which is not installed.

## Goals / Non-Goals

Goals: every host-wide cache has an hourly rule; the alert opens at 20% free. Non-goals: the proposal's.

## Decisions

- **D1. One root script, not a second sweep per account.** The account passes already own their files (`lagrange-scratch`, the worktree sweep); the keeper runs only what needs root or spans every account: apt, every engine socket, core dumps, logs. As root it reaches each rootless engine through its socket under `/run/user/UID/`, so one pass covers accounts the scratch sweep does not run for.
- **D2. Dangling images only.** `docker image prune --force` without `--all`: a tagged image may be a product's base image that a rebuild would pull again over a slow link. The scratch sweep keeps its 48 h `--all` rule for the account's own engine.
- **D3. Logs by name and age.** Only `*.log` files older than 14 days in the configured directories; reports (`*.md`), bundles and patches stay, because a person reads them.
- **D4. Each step reports what it freed** as the difference of `df -Pm` before and after; a step that fails is a `<4>` journal line and the pass goes on, the scratch sweep's rule.
- **D5. The floor is a switch with the old default.** `coding-loop/FR-1659` stays as written (10% without the switch); the role passes 20.

## Risks / Trade-offs

- [A log a lane still appends to is older than 14 days] -> its mtime moves with each write, so it is not old.
- [Hourly prune under load] -> the unit runs at `Nice=19` and idle I/O class; an empty prune is a socket round trip.
- [Freed MiB includes other writers] -> the figure is a df difference, labelled as such; the scratch sweep has the same shape.

## After review (2026-11-29)

- The lane's own step-2 cleanup of `/tmp` removed `/tmp/mix_lock_user1001`, the Mix build lock of every dev2 build, under live trains; two trains went red (train208 and train210-1129). Its "held by no process" test read cwd, fds and maps, but a Mix 1.20 lock holder keeps a TCP socket and no file inside the lock directory, so the lock looked free. The same holds for the role's tmpfiles age rule of `/tmp` (`deployment/FR-357`, SCR-003), which keeps only the entries of `lagrange_loop_scratch_tmp_keep`.
- D6. **`/tmp/mix_lock_*` joins the keep list**, so no tmpfiles pass ages it, whatever its mtime.
- D7. **Held entries are kept by an `x` file the keeper rewrites each hour.** tmpfiles has no notion of a holder; the keeper, as root, reads every process's cwd and fds and writes `x /tmp/NAME` for each held top entry into `/run/tmpfiles.d/lagrange-held-tmp.conf`, moved into place whole. The daily `systemd-tmpfiles-clean` reads it with the role's rules. An entry held for less than the hour between two passes and aged 3 days is the remaining gap.
- D8. **The scratch sweep checks its own processes** before removing an old `gl-*`, `loop-base-*` or `~/loops/_wt/*` entry.
- `deployment/FR-1673` was taken on main by `prove-the-loop-end-to-end-every-hour` without a claim ref, while the mirror's `refs/ids/deployment/FR-1673` names this lane; this change moved to `deployment/FR-1682`, claimed on the mirror.
