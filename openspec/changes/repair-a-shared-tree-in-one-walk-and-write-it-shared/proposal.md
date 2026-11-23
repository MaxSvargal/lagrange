## Why

On 2026-11-23 a `loop_host` converge of dev1 sat for about 45 minutes in
one task, "The checkout's directory is shared with the loop group and the
owner's home lets the group through, as the account"
(`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:136`).
The task first runs a guard `find` with the union of the
`deployment/FR-414` tests (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:150`).
When the guard finds one unshared entry, it runs five more `find` passes over
the same tree, one per repair: `chgrp`, `g+r`, `g+w`, `g+x` and `g+s`
(`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:151-155`).
So a tree with one drifted file is read six times. The figures are in
design.md, Evidence.

The guard almost always fires, because the loop host keeps writing
unshared files. `sudo` sets umask 0022 for every command the converge runs
as the account, and `lagrange-as` sets none
(`packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2:76-81`).
A `systemd-run --user` unit starts with the manager's umask, not the
caller's. So the gate run of `lagrange-lane-gate` does not get the
`umask 002` that its entry sets
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:714`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:746`).
The same applies to the rehearsal unit
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse:86`)
and the heavy-run unit of Gatehouse
(`packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex:47-57`).
Only the loop unit
(`packages/lagrange_loop/lib/lagrange/loop/service_unit.ex:90`) and a pool
user's turn (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:23`)
write with umask 0002. `deployment/FR-264`'s design D8 already expects
both uids to keep writing each other's files that way.

The approved change `share-only-what-drifted-in-a-loop-host-converge`
(`deployment/FR-524` to `FR-526`) shrinks the tree the share walks and
moves the walk after the restart. It keeps the guard and the five passes
as they are (its design D3 and Reuse record), and its design D4 notes that
`lagrange-as` sets no umask. This change does not edit that change. It
adds the two missing levers: a repair that reads the tree once, and
writers that create shared files to begin with.

## What Changes

- **`deployment/FR-564`: one walk finds and repairs.** The account's
  sharing task (`deployment/FR-524`) and the slot share
  (`deployment/FR-525`) run one `find` with the union test of
  `deployment/FR-414`. Only its matches get `chgrp` to the loop group and
  `chmod g+u`, plus `g+s` for a directory. A tree where nothing drifted
  is read once and nothing in it is written. A tree with drift is still
  read once, not six times. The task prints the number of repaired
  entries and at most 20 of their paths.
- **`deployment/FR-565`: the loop host writes shared files.** `lagrange-as`
  runs its command with umask 0002 when the target account's primary group
  is its own private group (the `USERGROUPS_ENAB` rule of `login.defs`),
  and keeps the umask it was given otherwise. Every user unit the
  `loop_host` role writes and every `systemd-run --user` unit that its
  scripts and the Gatehouse heavy runner start for the owner carries
  `UMask=0002`. So the setup a converge runs, a gate run and a heavy run
  create entries the share accepts, and the guard stops firing on the
  loop's own output.

Already covered, cited and not specified again:

| Concern | Covered by |
|---|---|
| What counts as unshared, and a repair is a change | `deployment/FR-414` |
| The shared end state for pool users | `deployment/FR-264` |
| Which trees the share walks, once per account | `deployment/FR-524` |
| A slot handed to a pool user is shared first | `deployment/FR-525` |
| The share runs after the restart; a failed repair is a warning | `deployment/FR-526` |
| The loop unit's `UMask=0002` | `coding-loop/FR-240/S11` |

## Non-Goals

- Changing the shared end state, the test of `deployment/FR-414` or the
  trees `deployment/FR-524` walks.
- A change journal, inotify watcher or stamp file in place of the walk.
- Changing the umask of a person's own shell. A hand command with a
  stricter umask can still drift; the walk repairs it at the next converge.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: FR-564 and FR-565 are added.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml`
  (or `account.yml` once `deployment/FR-524` moved it): the sharing script.
- `packages/lagrange_loop/lib/lagrange/loop/slot.ex` caller of
  `deployment/FR-525`: the same one-walk repair.
- `packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`,
  `lagrange-prepush`, `lagrange-rehearse`, the unit templates under
  `packages/lagrange_host/priv/ansible/roles/loop_host/templates/`, and
  `packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex`.
- No resource or migration changes.

## Metric

- The sharing task's wall time on dev1: baseline about 45 minutes
  (2026-11-23), target one walk of the tree `deployment/FR-524` leaves.
- Converges where the sharing task reports `changed` and the host was
  converged before: baseline nearly every one, target none unless a person
  wrote by hand.
