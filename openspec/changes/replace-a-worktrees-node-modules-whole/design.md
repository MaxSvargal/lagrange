## Context

`Gatehouse.OpenSpec.LaneNew.node_modules/3` gives a worktree the checkout's `assets/node_modules` (`testing/FR-1184`). `mix gatehouse.lane.new` and the loop's `Lagrange.Loop.Worktree.warm/3` and `placed/3` call it; `testing/FR-1184` already says a failed install is a note and does not fail the preparation.

## Evidence

- Slot 1 of `/home/gate/loops/_loop/slots/resher-e2d10ba6` on host 178, read on 2026-12-08 as a member of its group: `assets/node_modules` is a plain directory owned by `gate:loopers`, mode `drwxrwsr-x`, no symlink, no mount, no read-only or foreign-owned entry. It holds `.bin` and a whole `playwright-core` (141 entries, as the checkout's), and lacks `.package-lock.json`, `playwright`, `pngjs` and `pixelmatch`, which the checkout's `/home/gate/loops/resher/assets/node_modules` holds. Every directory's mtime is the checkout's (2026-11-20 16:47), which `cp -p` sets when it ends a directory: a copy finished after a removal deleted entries of the same target. Slots 2 to 8 hold the whole set.
- `File.rm_rf/1` (Elixir 1.20.4, its `do_rm_rf/3`) drops each child's error and reports only the last `rmdir` of the top directory; `:file.del_dir/1` reports `ENOTEMPTY` as `:eexist`, the message "file already exists".
- Host 178's deployed `deps/lagrange` reclaims a held slot by `Gc.gone_holder?/1` alone (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:549`), without `Slot.live?/1`; `coding-loop/FR-2245` adds that check on `main`. That is how a second run warms a slot a live run is still warming.
- `mix lagrange.loop log dce42e33` and a `sudo -n ls` of the slot were refused to the lane's session; the cause above comes from the slot's files and the code.
- Tests, 2026-12-08, `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/lane_new_node_modules_test.exs`: on the base S1 raises the same `File.Error` ("file already exists") and S2 raises a `MatchError` from the fallback copy; both green with the change.

## Goals / Non-Goals

Goals: no warm crashes a run's placement; a worktree's `node_modules` is never half a copy. Non-goals: a lock across warms, a retry, the `deps/` and `_build/` clone.

## Decisions

- **D1. Build aside, rename in.** The clone is copied to `<target>.new-<os pid>-<unique>`, the old directory renamed to `<target>.old-<same>`, and the new one renamed to `<target>`; both private names are removed after. A rename is atomic on one file system, and the private names are on the same one as the target. No process ever writes into a directory another one removes.
- **D2. A concurrent winner stands.** When the last rename finds `<target>` again (`:eexist`), another clone was renamed in between: it is whole, so this one is dropped and the call ends `:ok`.
- **D3. Fail closed, as a note.** A copy or rename that fails leaves the old `node_modules` in place, removes the private names and prints `note: <target> was not replaced: <reason>`; the call still returns `:ok`, as `testing/FR-1184` asks of a failed install. Gates that need a package then fail on it with their own message.

## Risks / Trade-offs

- [A process killed between the renames leaves `<target>.new-*` or `.old-*`] -> they are untracked files under `assets`, which the next `Slot.switch/4` cleans (`git clean -ffdx`).
- [Twice the disk for one clone while it is built] -> the copy is copy-on-write where the file system allows (`--reflink=auto`, `cp -c`).

## Forward review

### Related changes

- `take-the-slot-that-holds-the-branch`: kept; its `coding-loop/FR-2245` stops the reclaim that put two runs in one slot. This change makes the clone safe under any other writer too.

### Options

Two-way door: one private function in `LaneNew`.

### Load and time budget

Two renames and one extra `rm -rf` of the old directory per warm; the copy is the same.

### Complexity

O(files of `node_modules`), as before.

### Resource bounds

At most two copies of `node_modules` per worktree for the length of one warm.

### Recursion and re-entry

Re-entrant by design: any number of calls on one worktree end with one whole clone.

### Failure and degraded mode

A failed clone keeps the old directory and says so on stderr; nothing raises.

### Security and tenancy

None: one worktree of one account.

### Public interface

None changed: `node_modules/3` keeps its signature and `:ok`.

### Observability

The `note:` line on stderr, in the loop's log of the placement.

### Second and third step

`clone_in/2` may take the same build-aside rename once a concurrent writer of `deps/` is seen.

### Grounding

`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:328-400`.
