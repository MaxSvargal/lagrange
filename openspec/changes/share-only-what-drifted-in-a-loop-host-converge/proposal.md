## Why

A `loop_host` converge of dev1 takes about 30 minutes, and about 25 of
them go to one task: "The checkout's directory is shared with the loop
group and the owner's home lets the group through, as the account"
(`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:136`).
That task runs `find` over the directory that holds the checkout, which on
a loop host is all of `~/loops`: both checkouts, the loop's own root
`~/loops/_loop` with its slot pools, warm seeds, worktrees and gate
output, and the watch views under `~/loops/resher.loop` and
`~/loops/lagrange.loop`. Its guard stops at the
first unshared entry, so on a host where nothing drifted it reads every
inode, and it does so once per repository row, not once per account.

The task sits in `repo.yml` before the setup and before the restart of a
moved unit (`deployment/FR-284`), so every pin raise of RESHER or Lagrange
waits on that walk before the watch runs the new code. The measurements are
under `## Evidence`.

## Evidence

MEASURED 2026-11-22 on loop host dev1, reported by the orchestrator:
`mix host.converge --host dev-server --tags loop_host` took about 30
minutes, about 25 of them in the sharing task. It walked `~/loops`, about
152 GB, with `find`, `chgrp` and `chmod`, on a converge where nothing had
changed.

MEASURED 2026-11-22 02:57 MSK on dev1, read only (`ls` and `stat`):
`~/loops` holds the checkouts `resher` and `lagrange`, the loop root
`_loop` (`accounts`, `gates`, `proofs`, `slots`, `turns`, `warm`,
`worktrees`), the watch view roots `resher.loop` and `lagrange.loop`, and
other files and directories. The slot pool `_loop/slots/lagrange-8671cc63` holds
305 entries and `_loop/slots/resher-95382337` holds 33. `~/loops` and both
pool directories are in group `resher` with mode `drwxrwsr-x`.

## What Changes

- **`deployment/FR-524`: the share walks the checkouts, once per account.**
  The sharing task runs once per account after all of its repository rows,
  not once per row. It walks each checkout in full. Below the loop's own
  trees (`_loop` and each `<checkout>.loop`) it checks only the top two levels: the pool and
  slot directories, not their contents. The predicate of
  `deployment/FR-414` stays as it is, so it still repairs only what
  drifted.
- **`deployment/FR-525`: the loop shares a slot when it hands it to a pool
  user.** A loop already creates its trees under its unit's `UMask=0002`
  inside set-group-ID directories, so they get the right group. Before a
  turn runs in a slot as another Unix user, the take applies the same
  predicate to that slot alone and repairs what it finds. The take's
  `prepared` event names each repair. This keeps `deployment/FR-264`'s
  shared state inside the trees the converge no longer walks.
- **`deployment/FR-526`: the restart does not wait on the share.** In each
  repository row, the detach (`deployment/FR-253`), the setup and the
  restart (`deployment/FR-284`) run before any sharing walk. The share runs
  after the account's rows, so a moved checkout's unit restarts as soon as
  its own setup is done.

Already covered, cited and not specified again:

| Concern | Covered by |
|---|---|
| What counts as unshared, and a repair is a change | `deployment/FR-414` |
| The shared end state for pool users | `deployment/FR-264` |
| A clean checkout is detached at the mirror's branch | `deployment/FR-253` |
| A converge that moves code restarts the unit | `deployment/FR-284` |
| The slot pool and its take | `coding-loop/FR-447` |

## Non-Goals

- Changing what the shared state is. Groups, modes, `core.sharedRepository`
  and the home's access entries stay as `deployment/FR-264` says.
- A change journal or inotify watcher. A cheaper walk of a smaller tree is
  enough to meet the target.
- Making the setup itself faster.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: FR-524, FR-525 and FR-526 are added.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml` and
  `account.yml`: the share moves out of the per-row file into one
  per-account step after the rows, with the prune of the loop trees.
- `packages/lagrange_loop/lib/lagrange/loop/slot.ex`: the share of a slot
  taken for a pool user.
- No resource or migration changes.

## Metric

- `loop_host` converge wall time on dev1: baseline about 30 minutes, target
  under 5 minutes, on a converge where nothing changed.
- Time from a pin raise's push to the watch unit's restart: baseline at
  least the share walk (about 25 minutes), target the detach, setup and
  restart alone.
