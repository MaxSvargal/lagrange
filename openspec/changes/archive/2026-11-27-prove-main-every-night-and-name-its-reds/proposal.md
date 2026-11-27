## Why

The nightly whole-main proof has not run on host 217 since the mirrors moved
under the `loopers` group. `lagrange-green` takes a lock directory inside the
mirror and exits 1 when `mkdir` fails, before it can write
`lagrange-green-failed` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:34`).
The unit ignores the exit with a `-` prefix
(`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-green-full.service.j2:8`),
so the journal says `Finished` and nothing else records the miss. The role
adds the account to the group (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/group.yml:11`),
but a running user manager keeps the groups it started with, and the units
it starts cannot write the mirror.

Without the nightly proof, rot on main is found first by the next hotfix's
gate, and the hotfix cannot tell its own reds from main's.

## Evidence

- Host 217, 2026-11-22 and 2026-11-23 at 03:00: `lagrange-green-full.service`
  started and finished in under a second; the journal of 11-23 holds
  `mkdir: cannot create directory /srv/git/{lagrange,axonn,reelsberry}.git/lagrange-green.lock.d: Permission denied`.
  No mirror holds `lagrange-green-full` or `lagrange-green-failed`.
- The user manager started 2026-11-19 11:36, an hour before the mirrors were
  created under `root:loopers` at 12:30. A login shell of the same account
  could take the lock; the manager restarted 2026-11-23 04:21 with the group.
- The Axonn hotfix prepush of 2026-11-23 met three reds that main already
  had: the web suite's missing object store, a slow gettext gate test, and a
  stale-asset check that failed on a partial build. Each cost a full proof.

## What Changes

- **A nightly that cannot start says so (`deployment/FR-1495`).** Every
  early exit of `lagrange-green` other than "this tip is already proved"
  writes `lagrange-green-failed` with its reason and a red `green-full` row;
  when the mirror is not writable it writes the reason under the account's
  state directory instead. The role restarts the account's user manager
  when it changes the account's groups, at a moment no heavy run is held,
  and the converge's check asserts that the manager's groups hold the loop
  group.
- **A red the base already has is named, not charged (`testing/FR-1496`).**
  When a suite step of a branch's prepush fails a test file that the
  newest nightly proof of main also failed, and the branch's diff touches no
  file of that test's closure, the step reports it under base findings and
  passes for that file. A file the diff touches always fails.

## Non-Goals

- The landing block on a red main (`gates/FR-011`) is unchanged.
- No rerun of a test at the base; `testing/FR-1250` keeps that for
  `package_repeat`.
- No new schedule: the nightly timer stays as it is.

## Capabilities

### New Capabilities

- `deployment/FR-1495`: a nightly proof that cannot start records why.
- `testing/FR-1496`: a red the newest nightly proof of main shares is a base finding.

### Modified Capabilities

None.

## Impact

`packages/lagrange_host/priv/ansible/roles/loop_host` (the green script, the
group task, the converge check) and `packages/gatehouse` (suite steps read
the nightly record). Depends on `block-the-next-landing-on-a-red-full-run`
for the record of main's full run and on `attribute-repeat-failures-to-the-base`
for base findings.

## Metric

Nights on host 217 with a `lagrange-green-full` record per marked mirror:
0 of 4 from 2026-11-20 to 2026-11-23; target every night. Hotfix prepush
reds that main's nightly already named: 3 on 2026-11-23; target 0 charged.
