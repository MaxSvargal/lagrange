## Context

A pool (`coding-loop/FR-447`, `packages/lagrange_loop/lib/lagrange/loop/slot.ex:1`) holds slots `<pool>/1` to `<pool>/<size>`; a slot is held while `<n>.owner` names a loop (`packages/lagrange_loop/lib/lagrange/loop/slot.ex:35-41`). Three code paths clear that file or switch the slot: the end of a loop (`release_slot/1`, owner-checked), the end of an answered turn (`Gc.return_slot/3`, unchecked) and the watch's per-tick sweep (`Gc.plan/3` then `Gc.apply/3`, which decides from the store alone). A coder turn is run as another account through `sudo -n lagrange-as` (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:14-18`), so its process is invisible to the loop's account by `/proc/<pid>/cwd`.

## Evidence

MEASURED 2026-11-24 on 130.17.17.61, as dev2, read only: `sudo -n /usr/local/bin/lagrange-as -n dev1 psql -d lagrange_loop_dev1 -X -c "BEGIN READ ONLY" -c "select ..." -c "ROLLBACK"`, `sudo -n lagrange-as -n dev1 git -C <slot> reflog --date=iso`, and my own transcripts under `~/.claude/projects/-home-dev1-loops--loop-slots-resher-95382337-2/`. Event times are UTC; the host, the reflog and the process start times are +0300. Lagrange main 526adf831. Loop ids are the first 8 characters; RESHER pool 95382337, slot 2 is `/home/dev1/loops/_loop/slots/resher-95382337/2`.

The report:
- Event 21808 (verdict `waiting`, loop db59657d, change `226-keep-committed-test-rows-out-of-other-tests`, task 1.1, 07:14:22 UTC): `blocked: task 1.1: Slot .../resher-95382337/2 is in use by two coder sessions at once. The other is claude pid 3413814 (user dev2, started 2026-11-24 08:00:05 through lagrange-as, with a dev1 ...`. The closing note (event 21807) adds: a dev1 `mix format && MIX_ENV=test mix do compile + gatehouse.affected --since HEAD` ran in the directory at 08:31:36, the tree held uncommitted work on change 182 task 6.1, and the reflog showed the slot leaving the 182 branch at 06:21 and going to the 226 branch at 07:55.

Who the second session was:
- The transcript `61e9cf7a-2d5d-4729-9950-4f24767412a2.jsonl` (cwd slot 2) starts at 05:00:32 UTC (08:00 +0300) with the prompt `/openspec-apply-change 182-seed-demo-company 6.1` and ends at 06:22:26 UTC. Loop a1b74b57 (change 182) records event 21766, `turn` 6.1, at 06:22:27 UTC. The process 3413814 was loop a1b74b57's own coder turn for 182 task 6.1.
- Loop a1b74b57 has recorded slot 2 as its worktree since 20:01 UTC on 2026-11-23 (`loops.worktree`), `outcome` is null until event 21837 `loop_ended` `stalled` at 07:31:11 UTC, and its task 6.1 started at 04:33:57 UTC (event 21673). The loop was live the whole time.

How the slot changed hands (slot 2 reflog, +0300, with the events):
- 22:56:43 (19:56:43 UTC): slot 2 checked out to `loop/11-create-item-catalog-and-spreadsheet-import/6518486f`. This is the answer to RESHER change 11 task 3.8 (intervention `answer` 21364 at 19:56:36 UTC). Loop 6518486f has outcome `refused`; the answer's run stays `waiting` until the `answered` event 21380 at 20:03:08 UTC.
- 22:59:52 (19:59:52 UTC): slot 2 detached at bdf34311. Event 21367, `slot_returned` for loop 6518486f, slot 2, run ce21354b (an older parked run of 3.2, not the run being answered, 4a38e14e). The return fell 3 min 9 s after the take and 3 min 16 s before `:resume`, inside the window of `answered/4`'s restore and prepare (`prepared` 21378 at 20:03:06 UTC, `wall_ms` 308983). The owner file was gone; the answer went on and switched the slot again at 23:03:07 (`Worktree.switch` at `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2931`) without an owner.
- 23:05:36 (20:05:36 UTC): slot 2 checked out to `loop/182-seed-demo-company/a1b74b57`, 2 min 29 s after the answer's turn started. From then the answered turn of 6518486f (`answered` 20:03:08 UTC, `turn` 21422 at 21:00:52 UTC, `stopped` 21607 at 03:21:21 UTC) and the loop of 182 (`prepared` 21382 at 20:18:17 UTC, task 1.1 started 20:57:12 UTC, `turn` 21667 at 04:30:48 UTC) both used slot 2: 7 h 15 min 45 s with two loops in one tree.
- 06:21:21 and 06:21:24 (03:21:21 and 03:21:24 UTC): `reset: moving to HEAD`, then `checkout: moving from loop/182-seed-demo-company/a1b74b57 to main`. That is 3 s after event 21607, the end of 6518486f's answered turn: `Gc.return_slot(root, worktree, loop.base)` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2992`) ran on the slot 182 held, with the owner file naming a1b74b57. No `slot_returned` event follows, because the event is written only when the owner has a parked run (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:302-322`) and 182 had none. The return reset the slot and removed 182's owner file.
- 07:55:08 (04:55:08 UTC): slot 2 checked out to `loop/226-.../db59657d`; `2.owner` (mtime 07:55:08) names db59657d today. Loop 226's `prepared` is event 21695 at 04:57:55 UTC. Loop a1b74b57 was live, in its task 6.1, which had started at 04:33:57 UTC.
- 08:00:05 (05:00:05 UTC): loop a1b74b57 started its coder turn (pid 3413814) in slot 2. No code reads the owner file before a turn: `Slot.owner/1` is read only at `packages/lagrange_loop/lib/lagrange/loop/runner.ex:299`, `:447` and `:3137`.

What it cost:
- Loop db59657d (226) task 1.1: verdict `waiting` (event 21808). Loop a1b74b57 (182): verdict `stalled`, "the turn moved no line" (event 21811 at 07:15:14 UTC), `loop_ended` `stalled` (event 21837). Loop 6518486f lost its slot's hold under its turn for 7 h 15 min.
- On 2026-11-22 `prune-and-rebuild-stale-loop-slots` already recorded the same symptom on dev1: "a slot was taken for another loop while a turn of the first still ran in it". This is its first measured mechanism.

Can the process check of FR-746 see a dev2 turn?
- `mount` shows `/proc` without `hidepid`. As dev2, `ls -l /proc/$$/cwd` works. Through `sudo -n lagrange-as -n dev1`, the same `ls -l /proc/<that pid>/cwd` prints `cannot read symbolic link ...: Permission denied`. The loop's runner is dev1's BEAM; its turns are dev2's processes. The process 3413814 had its cwd in slot 2 and the loop's account could not have read it.
- `TurnSlots` already records the runner's own pid in a file (`packages/lagrange_loop/lib/lagrange/loop/turn_slots.ex:58-62`; `/home/dev1/loops/_loop/turns/slot-3374738-5058` holds `<0.94.0>`), and its liveness test, `kill -0`, is false for another account's pid (EPERM). Neither source answers "is a turn running in this slot" across accounts; `ps -p` does for existence.

Causes ruled out:
- A stale lock after a killed turn: the take lock was not involved (`Slot.take/2` found the owner file absent), and no turn was killed: each turn above ended with its own `turn` or `stopped` event (21607, 21766).
- A second turn started while the first held the slot: true of 182's turn 6.1, but the first holder had lost its owner file to a return, not kept it.
- A pid check that cannot see another account's process: not the cause today (no check exists); it will be the cause once FR-746 is built as designed.

## Goals / Non-Goals

**Goals:** no return clears a slot its caller does not own; an answer's slot is held from its take; the check that a turn lives in a slot works for turns run as another account.

**Non-Goals:** the owner read before a turn (FR-746); pool size; lock files.

## Decisions

### D1. Return by owner, as a compare and return

`Gc.return_slot(root, path, base, loop_id)` reads `Slot.owner/1` once under the pool's take lock (`Warm.take_lock/2`, `packages/lagrange_loop/lib/lagrange/loop/warm.ex:471`) and returns only when it equals `loop_id`. A mismatch records `slot_return_refused` with `slot`, `by` and `owner` and returns `:ok` without touching git. The lock makes the read and the return one step against a concurrent take. `release_slot/1` already checks; it passes its id so the check happens at the one place. `Gc.apply/3` passes the owner it listed.

Alternative rejected: add the same `if` at line 2992 only. The sweep has the same blind spot (it plans, then returns, with a take between), and a third caller would copy the bug again.

### D2. The hold is a file the taker writes, beside the owner file

`Slot.take/2` writes `<n>.hold` as `OSPID START` (`ps -o lstart= -p OSPID` text, or `/proc/OSPID/stat` field 22 where it exists) of the calling process, and `Slot.return/2` removes it. The taker of a loop is its unit's BEAM, of an answer the `mix lagrange.loop answer` process or the watch. `Gc.plan/3` drops from `slots` every slot with `Slot.live?/1` true. When the process exits without returning (a kill), the hold is dead, and the plan decides by the store as today, so a killed loop's slot is still returned.

Alternative rejected: mark the answer's run `running` before the restore. The restore can fail and wait for a slot for `slot_wait_minutes`; a `running` run with no turn would block `Gc` and count as a loop that holds a slot (`coding-loop/FR-588`, `packages/lagrange_loop/lib/lagrange/loop/slot.ex:55-72`), the failure `free-the-slots-parked-loops-hold` removed.

### D3. Liveness is `ps -p` plus the start time

`Slot.live?/1` reads the hold file and asks `ps -o lstart= -p PID`; it is true only when the process exists and its start text equals the recorded one. `ps -p` lists every account's processes with no privilege; `kill -0` does not (EPERM reads as dead), and `/proc/PID/cwd` is unreadable across accounts (Evidence). The hold names the loop's own process, not the turn's child, which is enough: a turn runs only while its runner lives, and a runner whose process ended has no turn to protect (`PoolReap` ends the processes a turn started as the pool user, `coding-loop/FR-475`, `packages/lagrange_loop/lib/lagrange/loop/pool_reap.ex:3-8`).

Alternative rejected: `lsof -d cwd` as the `prune-and-rebuild-stale-loop-slots` design says. It needs the same privilege as `/proc/PID/cwd` and is slow on a busy host (load 58 to 94 on 16 cores during the incident).

### D4. FR-746 keeps its owner read

The runner's owner read before each turn and commit stays task 2.2 of `prune-and-rebuild-stale-loop-slots`. After this change it does not have to scan processes: it reads the owner file, and `Slot.live?/1` answers whether a holder of another loop is still there.

## Risks / Trade-offs

- A slot taken before the deploy has no hold file: `Slot.live?/1` is false and `gc` judges it by the store, as today. The gap closes as slots turn over.
- A runner that lives while its loop is parked keeps its slot held; today's parked loops end their process, so none is affected (`coding-loop/FR-587`).
- `ps` is spawned once per held slot in a plan: at most the pool size (11 on RESHER's pool) per watch tick.
- A hold file left by a killed BEAM whose pid is reused by an unrelated process with the same start text is not possible: the start text includes the second.

## Migration Plan

Land, then pin. No data migration. The first `gc` after the deploy writes no hold files; each take writes one. Rollback: revert; hold files are ignored by the old code.

## Open Questions

None.
