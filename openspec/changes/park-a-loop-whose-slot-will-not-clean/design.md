## Context

A loop on a pooled host takes a warm slot at its start (`coding-loop/FR-447`). `Slot.switch/3` resets, switches, cleans and checks the slot (`packages/lagrange_loop/lib/lagrange/loop/slot.ex:156-168`); any failed git step comes back as `{:error, {STATUS, OUTPUT}}`, and a slot whose status is not clean as `{:error, {:dirty, STATUS}}`. `Runner.place/6` handles `:ok`, `{:ok, slot}` and `{:error, :slot_timeout}`, and reads every other result as `{:ok, slot}` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:286`).

## Evidence

MEASURED 2026-11-24 on 130.17.17.61, as dev2, on Lagrange main 526adf831:

- Reported by the orchestrator, not re-counted here: 33 of 38 Lagrange loops crashed from 2026-11-22 20:50 to 2026-11-23 12:15 with `worktree: is invalid, Value: {1, "warning: failed to remove packages/lagrange_host/priv/ansible/.collections/... Permission denied"}`. dev2 has no SELECT on `loops` or `events` of `lagrange_loop_dev1` (`ERROR: permission denied for table events`) and cannot read dev1's journal (`journalctl _UID=1000`: no entries), so the 33 could not be checked from the journal. No file under `/home/dev1/loops/logs` or `/home/dev1/loops/_loop/gates` holds `is invalid` for a loop.
- The value in the error is exactly what `Git.run/3` returns for a failed `git clean`: `{:error, {status, out}}` (`packages/lagrange_loop/lib/lagrange/loop/git.ex:19-22`), unwrapped by `elem(created, 1)`. Git prints `warning: failed to remove PATH: Permission denied` and exits 1 when it cannot unlink a file in a directory the caller cannot write.
- 58 logs under `/home/dev1/loops/logs` and `/home/dev1/loops/_loop/gates` name an `.collections` path of a loop checkout, for example lines 86 and 95 of /home/dev1/loops/logs/prepush-a1962e3d.log (`Installing 'community.general:10.7.0' to '/home/dev1/loops/_loop/worktrees/lagrange/54dd31de/packages/lagrange_host/priv/ansible/.collections.2523261-21906/...'`).
- On 2026-11-22 the evidence of `run-loop-turns-as-the-worktree-owner-and-add-a-loop-operator` counted 227 896 files under loop worktrees owned by `dev2` in directories `dev1` owns.
- Every result of `Worktree.create/5` that is neither `:ok` nor `{:ok, path}` crashes `place/6`: `{:error, {1, _}}` from `git clean`, `git reset`, `git switch` or `git worktree add`, `{:error, {:dirty, _}}` from a dirty status, and `{:error, {:prepare, _, _}}` from a failed preparation (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:197`).
- Four more reset and clean pairs raise through `Git.run!/3` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1789-1790`, `:2308-2309`, `:2673-2674`, `:3350-3351`).

## Goals / Non-Goals

**Goals:** a slot the runner cannot switch or clean ends the loop or the run as `waiting` with the git output in an event and an inbox item, and no later loop takes that slot until it switches again.

**Non-Goals:** who owns the files (`deployment/FR-1520` to `deployment/FR-1522`); retrying a switch.

## Decisions

### D1. `place/6` matches the error

`place/6` returns `{:slot_failed, slot, reason}` for `{:error, reason}`. Its caller records `slot_failed` with `slot`, `step`, `status` and `lines` (the first 20 lines of the output), ends the loop `waiting` as `slot_timeout/4` ends it `stalled`, and opens the inbox item `slot_failed:<slot>`. The paths git named after `failed to remove` go into the item's reason, so the person sees what to fix.

Alternative rejected: return the slot to the pool and let the next loop try. The 33 crashes in about 15 hours show the same slot fails every loop that takes it.

### D2. The slot is set aside, not deleted

`Worktree.create/5` already returns the slot (`Slot.return/2`). On a switch error it writes `<slot>.unusable` with the lines. `Slot.wait/3` passes over a slot with that file. `gc` lists such slots with their first line and, for each, tries `Slot.switch/3` once; on success it removes the file. A person can also remove it.

Alternative rejected: `File.rm_rf!` the slot. The files that git could not remove are the ones `rm_rf` cannot remove either, and the slot's warm build is lost.

### D3. Reset and clean in a running loop

The four `Git.run!/3` pairs become `Git.run/3`. A failure parks the run through `park_kept/6` with the ask `the runner could not clean the worktree: LINES` and data `"slot_failed" => true`, and sets the slot aside as D2 does.

## Risks / Trade-offs

- A pool whose every slot is set aside makes loops wait for a slot: `Slot.wait/3` then ends with `{:error, :slot_timeout}`, which the loop already reports. The inbox item names each set-aside slot, so the cause is visible.
