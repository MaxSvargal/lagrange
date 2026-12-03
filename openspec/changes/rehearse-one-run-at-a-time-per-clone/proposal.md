## Why

On 2026-11-29 at 07:06Z trainq started two rehearsals one second apart, the bisect halves `train204` and `train205`. `lagrange-rehearse` (`coding-loop/FR-473`) runs every rehearsal of a repository in the one clone `$REHEARSE_CLONE`: its transient unit fetches the lane, runs `git checkout -f -B LANE SHA` and `git clean`, then `mix lagrange.loop rehearse CHANGE...` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse:100`). Nothing kept the two units apart, so the second checkout switched the tree under the first. Both failed `no change directory for CHANGE`, although `train/train204-1129` holds `openspec/changes/hand-each-coder-task-its-context-pack`. See design.md, Evidence.

## What Changes

- **One rehearsal at a time per clone (`coding-loop/FR-1912`).** The unit takes an exclusive `flock` on `.git/lagrange-rehearse.lock` in the clone before the fetch and holds it until the record is committed and pushed (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse:96`). A run that finds the lock held writes one line `waiting for rehearsal clone lock` to its log and waits.
- **A rehearsal ends when its caller ends or its time is up (`coding-loop/FR-1994`).** The waiting `lagrange-rehearse` traps `TERM`, `INT` and `HUP` and stops its unit; the unit bounds its work after the lock with `timeout $REHEARSE_MAX_SECS` (3600 by default), so a hung run cannot hold the lock for ever.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1912` and `coding-loop/FR-1994` (added). It refines `coding-loop/FR-473`.

## Non-Goals

- A timeout on the wait for the lock, or a second clone per run. The wait is bounded by the holder: `coding-loop/FR-1994` bounds every run that holds the lock.
- Locking the first `git clone` of a missing clone (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse:78`). The role creates the rehearsal directory and the clone exists on every loop host after the first run.

## Metric

- Rehearsals that fail `no change directory` for a change their lane holds: 2 on 2026-11-29. Target 0.
- Minutes a rehearsal waits on a lock held by a run nobody waits for: 146 on 2026-11-30 (train286). Target 0.

## Impact

- `lagrange_host`: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse`.
- Tests: `packages/lagrange_host/test/loop_host_rehearse_test.exs`.

## Evidence

- MEASURED 2026-11-30 on dev1: trainq voided `train285-1130` at 09:38Z (PIPE-VOID). Its `stop_job` killed the `sudo` waiter on dev2, but the rehearsal is the dev1 `systemd --user` unit `lagrange-rehearse-f6a863e9`, outside that process tree. The unit's log stopped at `coder session started` at 09:33Z and the unit held `.git/lagrange-rehearse.lock` until it was stopped by hand at 12:06Z; `train286-1130`'s run `lagrange-rehearse-90ec5655` logged `waiting for rehearsal clone lock` from 09:40Z, 146 minutes.
- MEASURED 2026-11-30 on dev1, the last 40 `rehearse-*.exit` files: run time p50 78 s, p90 186 s, max 17028 s. A 3600 s bound passes every healthy run.
