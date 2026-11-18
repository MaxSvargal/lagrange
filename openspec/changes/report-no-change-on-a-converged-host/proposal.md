## Why

On 2026-11-16 a second `mix host.converge` of the dev1 loop host, run right
after a first one, reported `changed=3` instead of `changed=0`. The three
tasks of the `loop_host` role that reported a change on every run:

- the retire task (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/retire.yml:19`) named a retired account's unit as
  "retired" when `systemctl --user is-enabled` exited 0, which it also does
  for a `static` unit such as `lagrange-green.service`, a unit that cannot
  be disabled;
- the marketplace and plugin task (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:108`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/loop_plugins.py:68`) reported the `update` it
  ran on a plugin recorded at another commit, even when the update left the
  recorded commit where it was;
- the sharing task (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:136`) called an entry unshared when its group
  lacked write, so each of the read-only (mode 0444) objects git writes
  counted as unshared and was repaired and reported on every run (on dev1,
  220 git objects, plus 15 files of a loop worktree).

A drift signal that is never zero tells the owner nothing. Several earlier
changes already require "the second run reports no change" for their own
scenarios (`deployment/FR-247/S1`, `deployment/FR-264/S3`,
`deployment/FR-265`); this change makes it hold for the host as it runs.

## Evidence

- A second `mix host.converge` of dev1 right after a first reported
  `changed=3` (2026-11-16): `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/retire.yml:19`
  (item dev2, already retired), `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:108`
  (item None) and `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:136`.
  The plugin script is `packages/lagrange_host/priv/ansible/roles/loop_host/files/loop_plugins.py:68`.
- A read of dev1 for the sharing task (group `resher`, `/home/dev1/loops`):
  235 entries matched the unshared predicate, 155 in `lagrange/.git/objects`
  and 65 in `resher/.git/objects`, all `-r--r--r--`, and 15 in
  `_loop/worktrees/lagrange` at `-rwxr-xr-x`.
- The writer of those 15 files is `ops/test/gates/group_kill_test.exs:440`,
  which sets mode 0755 on a file in a test tmp directory under `ops/tmp`
  that stays in the loop worktrees.

## What Changes

- **A task reports `changed` only for a state it moved.** The retire task
  counts a unit only when it is enabled by a link or active, not when it is
  static. The plugin task reports an `update` only when the recorded plugin
  entry differs after it. The sharing task calls an entry unshared only when its group lacks a
  bit its owner has (read, write or execute), when its group is wrong, or
  when a directory is not set-group-ID; a 0444 object is shared. Every
  repair still reports `changed` (`deployment/FR-414`).

## Non-Goals

- Changing what any of the three tasks sets on the host.
- A Molecule run on a live host: the orchestrator converges dev1 and reads
  `changed=0`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-414` (added).

## Metric

- A second converge of a converged host reports `changed=0`: 3 changed on
  2026-11-16 on dev1, target 0, falsified by one `changed=` above 0 on a
  converge right after a converge with no declaration edit
  (`deployment/FR-414/S1`).

## Impact

- lagrange_host: `priv/ansible/roles/loop_host/tasks/retire.yml`,
  `tasks/repo.yml` and `files/loop_plugins.py`.
- ops: `ops/test/gates/group_kill_test.exs` makes its fixture mode 0775.
