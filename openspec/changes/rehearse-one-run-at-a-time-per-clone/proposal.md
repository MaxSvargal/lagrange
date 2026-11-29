## Why

On 2026-11-29 at 07:06Z trainq started two rehearsals one second apart, the bisect halves `train204` and `train205`. `lagrange-rehearse` (`coding-loop/FR-473`) runs every rehearsal of a repository in the one clone `$REHEARSE_CLONE`: its transient unit fetches the lane, runs `git checkout -f -B LANE SHA` and `git clean`, then `mix lagrange.loop rehearse CHANGE...` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse:100`). Nothing kept the two units apart, so the second checkout switched the tree under the first. Both failed `no change directory for CHANGE`, although `train/train204-1129` holds `openspec/changes/hand-each-coder-task-its-context-pack`. See design.md, Evidence.

## What Changes

- **One rehearsal at a time per clone (`coding-loop/FR-1912`).** The unit takes an exclusive `flock` on `.git/lagrange-rehearse.lock` in the clone before the fetch and holds it until the record is committed and pushed (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse:96`). A run that finds the lock held writes one line `waiting for rehearsal clone lock` to its log and waits.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1912` (added). It refines `coding-loop/FR-473`.

## Non-Goals

- A timeout on the wait, or a second clone per run. Rehearsals of one repository are rare and short beside a train, so waiting is the simplest correct rule.
- Locking the first `git clone` of a missing clone (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse:78`). The role creates the rehearsal directory and the clone exists on every loop host after the first run.

## Metric

- Rehearsals that fail `no change directory` for a change their lane holds: 2 on 2026-11-29. Target 0.

## Impact

- `lagrange_host`: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse`.
- Tests: `packages/lagrange_host/test/loop_host_rehearse_test.exs`.
