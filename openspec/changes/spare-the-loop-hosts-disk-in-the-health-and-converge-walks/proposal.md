## Why

The seat walk is `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units:183`. On 2026-12-11 the loop host 178 was I/O bound, not CPU bound: load 134 with 17% of the CPU used, iowait 47 to 50%, `/proc/pressure/io` full avg10 61%, and about 3400 metadata reads a second. Three of the platform's own walks feed that load (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units:170`, `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:196`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1268`):

- The units collector `lagrange-health-units` runs every 2 minutes. For each loop account its `seatdisk()` (`coding-loop/FR-2242`) runs `du -sxb` over every lane-gate seat clone. On 178 that is tens of clones over 4 accounts, hundreds of GB of small files, walked 30 times an hour.
- Each converge of the `loop_host` role runs the sharing task of `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:196`, the group modes `deployment/FR-414` asks for. It runs `find "$shared" -user ...` over the whole tree that holds the checkouts (`/home/gate/loops`, hundreds of GB), once as a guard and up to five more times to repair. On 178 one walk ran for hours and was killed.
- 16 to 20 `lagrange-lane-gate` entries sat in `mkdir` of `/home/gate/loops/logs/lane-gate-resher-claim.lock`. Each waiter of the claim lock (`deployment/FR-1939`) tries `mkdir`, reads the pid file and sleeps 0.1 s, so 20 waiters make about 600 metadata operations a second on a disk that is already saturated.

What the specs hold today:

- `coding-loop/FR-2242` (open change `keep-lanes-from-filling-the-disk`) says what the seat lines hold. It says nothing of how often a seat is measured.
- `deployment/FR-414` says which entry is unshared and that a converged host reports no change. It says nothing of how deep the walk reads. The open drafts `deployment/FR-524` (`share-only-what-drifted-in-a-loop-host-converge`), `deployment/FR-564` and `deployment/FR-577` would bound the walk, but none is approved or built.
- `deployment/FR-1939` (open change `make-the-lane-gate-claim-lock-race-free`) says how a stale lock is removed and that the claim is bounded. It says nothing of the pace of a waiter.

The gap: none of the three walks is bounded by what changed since the last one (`seatdisk`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units:170`; `take_claim`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1306`). The code of each walk is cited in design.md, `## Evidence`.

## What Changes

- **A seat is measured at most once an hour (`coding-loop/FR-2633`).** The collector keeps each seat line it measured, with its time, in `DIR/.seatdisk-ACCOUNT.cache` under the health run directory, and reprints it until it is `LAGRANGE_SEATDISK_SECONDS` (3600) old. The `seatdisk-ACCOUNT.txt` lines keep their format. An `unread` line is not kept, so the next pass tries again.
- **The share walk does not enter a directory that is already shared, three or more levels down (`deployment/FR-2635`).** Every entry up to three levels below the shared directory is still tested as `deployment/FR-414` says. A directory deeper than two levels that is in the loop group, set-group-ID and has every group bit its owner has is not entered: what is created below it inherits the group. A converge on a settled host reads the top three levels and little else.
- **A claim-lock waiter backs off (`deployment/FR-2636`).** The nap between tries doubles from 0.1 s to 2 s, each with up to half again of random jitter, and the bound is 360 s of wall time, as the 3600 naps of 0.1 s were.

- **The health jobs read only what changed (`deployment/FR-9365`).** On 2026-12-24 the jobs made 3644 of the 6735 reads a second of 178. `lagrange-agent-share-access` ran `setfacl` on every session directory each minute; the `mix` shim ran `git add -A` over the steward checkout before each pass (176 s of one pass); the pass's timer counted from its start, so it never rested. Each is now bounded by a stamp, by `HEAD` and the mirror's refs, or by the end of the last run, and `--tags health` converges these jobs alone.

## Non-Goals

- `deployment/FR-524`, `FR-564` and `FR-577` (cache prune, one walk, time bound) stay their own drafts.
- Moving the seat measurement into the hourly disk keeper: the collector keeps it, so the health pass reads one place.
- `flock` for the claim lock: the lock is a directory other code reads (`claim_pid`, the stale test), and `deployment/FR-1939` is written over it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2633` (added), beside `coding-loop/FR-2242`.
- `deployment`: `deployment/FR-2635`, `deployment/FR-2636` and `deployment/FR-9365` (added), beside `deployment/FR-414` and `deployment/FR-1939`.

## Metric

- `/proc/pressure/io` full avg10 on 178: 61% on 2026-12-11. Target: under 20% at the same lane count.
- `du` runs of the collector per seat and hour: 30 on 2026-12-11. Target: 1.
- Wall time of the sharing task on a settled 178: hours, killed. Target: under a minute.

## Impact

- `lagrange_host`: `priv/ansible/roles/loop_host/files/lagrange-health-units`, `priv/ansible/roles/loop_host/tasks/repo.yml`, `priv/ansible/roles/loop_host/files/lagrange-lane-gate`.
- Tests: `packages/lagrange_host/test/loop_host_health_seat_disk_test.exs`, `packages/lagrange_host/test/loop_host_pool_test.exs`, `packages/lagrange_host/test/loop_host_lane_gate_claim_lock_test.exs`.
