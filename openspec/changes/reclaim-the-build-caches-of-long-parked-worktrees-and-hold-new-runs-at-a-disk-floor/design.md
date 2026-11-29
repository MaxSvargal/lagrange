## Context

`mix lagrange.loop gc` (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1286`) calls `Lagrange.Loop.Gc.plan/3`. A loop is kept when its outcome is `waiting` or `stalled` or one of its task runs is (`sort/2`, `parked_runs/1`); `classify/6` then skips the kept loops' worktrees and the parked runs' branches before `kind/6` and its age rule (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:92-96`). So a parked worktree is never touched, whatever its age, and gc prints `parked: run R of loop L waits on: ASK (kept)`. The watch's start rules are in `packages/lagrange_loop/lib/lagrange/loop/watch.ex:417-460`; none reads the disk. `Gatehouse.Disk.free/1` (`packages/gatehouse/lib/gatehouse/disk.ex:22`) reads the free bytes of the volumes under given paths with `df -Pk`.

## Evidence

MEASURED 2026-11-24 on 130.17.17.61, read-only, as `dev2`:

- `df -h /`: 296G size, 267G used, 14G available, 96% (the owner's reading earlier the same day: 99%, 5.4 GB free).
- One pass of `sudo -n nice -n 19 ionice -c3 du -xk /home/dev1/loops/_loop/worktrees` (10 min 46 s at load 40 to 44), filtered to the worktree totals and each outermost `_build` or `deps` directory (not those inside another `_build`, `deps` or `node_modules`):
  - Total under the root: 65.8 GiB in 116 entries at depth two (114 worktrees plus `lagrange/_loop` and a `tmp.*` dir; `lagrange` 59.7 GiB, `resher` 6.1 GiB). Largest entry 3.04 GiB.
  - `_build` and `deps`: 53.3 GiB, **81.0%** of the total. Lagrange `_build` 44.3 GiB (per-package `packages/*/_build` included), Lagrange `deps` 5.0 GiB, RESHER `_build` 2.5 GiB, RESHER `deps` 1.4 GiB.
- Park ages, read as `dev1` inside `BEGIN READ ONLY` from `lagrange_loop_dev1`: 90 loops with a `waiting` or `stalled` task run hold 77 of the worktrees (49 loops `waiting`, 28 `stalled`, 11 `failed`, 2 `refused` by outcome). Idle time, from the newest of the parked run's start and the loop's last event: median 1.4 days, oldest 9.5 days. By worktree:

| Parked idle | Worktrees | Size | `_build` + `deps` |
|---|---|---|---|
| under 1 day | 13 | 14.4 GiB | 12.6 GiB |
| 1 to 3 days | 45 | 40.8 GiB | 35.5 GiB |
| 3 to 7 days | 16 | 3.0 GiB | 1.5 GiB |
| 7 days or more | 3 | 0.4 GiB | 0.0 GiB |
| no parked loop names it | 39 | 7.3 GiB | 3.7 GiB |

- So a 24 h bound frees 37.0 GiB of caches now, a 3-day bound 1.5 GiB. The 3-day `worktree_ttl_days` default (`packages/lagrange_loop/lib/lagrange/loop/config.ex:136`) would miss the bulk.
- The rest, 12.5 GiB over 116 entries (about 0.1 GiB each), is source, `.git` files and other untracked or ignored files; FR-817 keeps all of it.

## Decisions

### D1. Reclaim caches, keep the worktree (FR-817)

Options: (a) remove only ignored `_build` and `deps` directories of a long-parked worktree; (b) remove the whole worktree after saving its changes to `refs/loop-attic/`, as `coding-loop/FR-353` does for worktrees of no run, and re-create it on answer (`coding-loop/FR-375`); (c) move the caches to a shared seed. Chosen (a): it keeps every file a person or an answer may need, needs no change to the answer path, and frees 81% of the space. (b) frees the last 19% but couples gc to the answer's restore and risks an untracked file that is not ignored. (c) is the warm seed's job (`start-loop-worktrees-from-a-warm-build`) and does not help a branch with its own lock.

Which paths: `_build` and `deps` at the root, under `packages/*/` and `apps/*/`, each removed only when `git check-ignore -q PATH` says ignored and `git ls-files PATH` lists nothing. A worktree with a live turn (the runner holds it: `answering?/1`, or a slot) is skipped. Removal reads owners as `Gatehouse.WorktreeRemoval` does (a file of another uid), and a file of another account skips that worktree and names it (`coding-loop/FR-511`).

Idle time is the newest of the parked run's `inserted_at` and the loop's last event, read from the store, not file times: a resumed compile would otherwise refresh the mtime. Default 24 h follows the table: a run answered within a day keeps its warm build; most space sits in parks of 1 to 3 days.

Cost: an answer to a reclaimed park recompiles from nothing, about 6 min at load 25 for Lagrange (measured on a fresh worktree on 2026-11-23). That is paid only by the parks answered after a day.

### D2. Hold new loops at a floor, reclaim first, warn at twice the floor (FR-818)

Options: (a) a watch start rule beside `slot_full/2` reading `Gatehouse.Disk.free/1` of the loop root; (b) a systemd timer that stops the watch; (c) only the gate's floor. Chosen (a): it stops before a new worktree and build are made, keeps answers and running loops going (the user rule: no running work is failed), and its wait reason shows in `status` and the inbox like every other wait. (c) refuses only after the worktree exists. Before refusing, the watch runs the FR-817 pass with no age bound, oldest park first, and stops at twice the floor, so the host frees itself when it can. Default floor 10 GiB: above the gate's prepush floor of 8 GiB (`packages/gatehouse/lib/gatehouse/disk.ex:17`), so a started loop can still reach its prepush.

### D3. Report and record (FR-819)

Each reclaimed worktree is one line with its idle hours and bytes, from `du -sk` of the removed paths read just before removal; the pass ends with the total and `df` before and after. The watch writes one `cache_reclaim` event with the same numbers, which the inbox and the steward read like other events. A dry run prints the same lines with `would reclaim`.

## Risks

- A path that is ignored but holds hand-made state a person needs (for example a `deps/x` patched by hand) is lost. Mitigation: only the two directory names are removed, the dry run lists them, and a patched dependency belongs in the lock.
- A slow `du` on a large tree: the sizes are read per removed path only, not over the worktree.
- The floor holds new loops while parks are not answered: the warn line names the largest parked caches and the person can answer or end parks.
