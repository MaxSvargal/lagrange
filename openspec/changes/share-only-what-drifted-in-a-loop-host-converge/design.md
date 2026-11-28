## Context

`repo.yml:136` shares "the checkout's directory" with the loop group for
pool users (`deployment/FR-264`). Its argument is `lagrange_repo_path |
dirname`, which on a loop host is `~/loops`, the parent of every checkout.
The script first runs one `find ... -print -quit` with the union of the
`deployment/FR-414` tests. Only when that finds an entry does it run the
five repairing `find`s. On a host where nothing drifted, the guard finds
nothing, so it reads every inode under `~/loops` before it says so.

Three things make that walk long and frequent:

1. `~/loops` holds the loop's own root `_loop` (slot pools of 305 and 33
   entries on dev1, warm seeds, worktrees, gate output) and the
   `<checkout>.loop` view roots. Each slot keeps `deps/` and `_build/`
   (`coding-loop/FR-447`), so these trees likely hold most of the 152 GB.
   No size per tree was measured.
2. `repo.yml` is included once per repository row (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/account.yml:164`),
   and every row of an account has the same parent directory. So dev1
   walks `~/loops` twice per converge.
3. The task comes before the setup and the restart of `deployment/FR-284`
   in `repo.yml`, so a pin raise's restart waits on it.

## Goals / Non-Goals

Goals: a converge where nothing changed finishes the `loop_host` role on
dev1 in under 5 minutes, and a moved checkout's unit restarts without
waiting on any walk. Pool users still find every entry they need shared.

Non-goals: see the proposal.

## Decisions

### D1. One share step per account, after the rows

The sharing script moves out of `repo.yml` into a task in `account.yml`
right after the "Each repository" include and before `pool_browser.yml`.
It takes the list of the account's checkouts. The per-row parts that are
about one repository stay in `repo.yml`: `core.sharedRepository` and the
home's access entries. They are cheap and need no walk.

### D2. What the walk reads

The walk runs from the directory that holds the checkouts, with the same
`-user "$me" ! -type l` filter and the same `deployment/FR-414` tests. It
prunes the loop's trees:

```
find "$shared" \( -path "$loop_root/*/*/*" -o -path "$shared/*.loop/*/*/*" \) -prune -o <tests> -print
```

`$loop_root` is the host profile root (`HostProfile` default `_loop` next
to the checkout, `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:413`).
Entries at most two levels below a loop tree, such as `_loop/slots/<pool>`
and `_loop/slots/<pool>/1`, are still tested. So a pool or slot directory
that lost its group or set-group-ID bit is repaired, and files a loop
creates inside it inherit the group from then on.

The checkouts themselves are walked in full. They are two trees with their
own `deps/` and `_build/`, against 338 pool entries below `_loop` on dev1. How
long the walk of the checkouts takes is not measured yet; task 3.2
measures it.

Alternative rejected: a marker file per checkout with `find -newer`. A
predicate does not save the stat of each entry, which is the cost. A
directory's ctime does not move when a file inside it is chmodded, so
pruning by ctime would miss drift.

Alternative rejected: keeping the whole-tree walk but running it in the
background after the play. The play would then report `ok` for a state it
has not checked, which breaks `deployment/FR-414`.

### D3. Why the inside of a slot can be left to the loop

The loop's unit runs with `UMask=0002`
(`packages/lagrange_loop/lib/lagrange/loop/service_unit.ex:90`), and a pool
user's turn runs with `umask 002` (`agent/cli.ex:26`). Every directory the
walk keeps shared is set-group-ID, so a new entry gets the loop group. What
can still drift inside a slot is a file the account wrote with a stricter
umask, such as a person's hand `mix` command in a slot.

So the take repairs the one slot it hands to a pool user
(`deployment/FR-525`), in `Lagrange.Loop.Slot.take/2`'s caller, before the
coder starts. It uses the same tests, the same `-user` filter and the
guard-then-repair order as the play's script, so a slot that is already
shared is only read. One slot is a few hundred thousand inodes at most.
The read happens only for a pool user's run, and it adds to the take's
`wall_ms` in the `prepared` event (`coding-loop/FR-451`), so its cost
shows in `mix lagrange.loop metrics`. The event gains `repaired`, the count.

Warm seeds and gate output are written by the loop's account and read by
it. A pool user's turn never writes there, so no step repairs them.

### D4. The order in the play

After D1, the sharing task runs after every `repo.yml` include, so each
row's detach, setup and restart (`deployment/FR-253`, `FR-284`) happen
before it. A share that cannot repair an entry (`chgrp` fails) prints a
`warning:` with the account and the entry and goes on (`failed_when:
false` with the stderr checked, as the setup does).

A pool user's turn that starts between the restart and the share finds the
checkout as the detach left it. `lagrange-as` sets no umask
(`packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2`),
so files the detach rewrote may be `0644` until the share repairs them. That
gap harms nothing: a pool user's turn writes in its slot or worktree, not in
the owner's checkout, and `0644` still gives the group read.

### D5. Failure cases

- **A slot that cannot be repaired** (an entry another user owns that
  lacks a bit): the `-user` filter skips it, as today. The turn may fail on
  it, and the gate output names the path.
- **A host profile with a custom `root`**: the play reads the root from
  the profile row it writes, so the prune follows it.
- **A host without pool users**: the task is skipped, as today.

## Reuse record

- The script body of `repo.yml:136`, moved, with one `-prune` clause
  added. No new shell file.
- `Lagrange.Loop.Prepared.record/…` for the repair count.
- The `deployment/FR-414` tests, unchanged.

## Enforcement

- `deployment/FR-524` and `FR-526` are tested in
  `packages/lagrange_host/test/loop_host_share_test.exs`, a fixture
  converge like `loop_host_no_change_test.exs`.
- `deployment/FR-525` is tested in
  `packages/lagrange_loop/test/lagrange/loop/slot_share_test.exs`.

## Risks / Trade-offs

- **A drifted file deep in a slot waits for the next pool take.** An owner
  run in that slot needs no group bits, so nothing breaks until a pool user
  takes it, and that take repairs it first.
- **The checkouts' own walk may still be long.** If task 3.2 measures the
  converge over 5 minutes, the next lever is pruning the checkouts'
  `_build` and `deps`, which the setup writes under the same umask. That
  would be a follow-up draft with that measurement.
