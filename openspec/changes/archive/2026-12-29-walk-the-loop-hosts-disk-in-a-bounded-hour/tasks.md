## 1. The disk pass (`deployment/FR-9393`)

- [x] 1.1 Write `deployment/FR-9393/S1` to `S3` in `packages/lagrange_host/test/loop_host_health_seat_disk_incremental_test.exs`. Then give `--disk` of `lagrange-health-units` the walk lock, the oldest-first order, the pass deadline and the hour's budget. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_health_seat_disk_incremental_test.exs test/loop_host_health_seat_disk_test.exs` green (Linux: GNU stat and flock; run on the check host).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units -- the lock is never taken, and the deadline is never read
  Caught-by: packages/lagrange_host/test/loop_host_health_seat_disk_incremental_test.exs -- `deployment/FR-9393/S1` (`du` ran), `deployment/FR-9393/S2` (both seats measured at once)
- [x] 1.2 Write "a seat whose walk the budget cuts keeps its last line, and with none shows what was read" and "a seat of which nothing was read is unread" (`deployment/FR-9393`) in `packages/lagrange_host/test/loop_host_health_seat_disk_incremental_test.exs`. Then let `lagrange-health-units` end only `du` at the deadline and keep the seat's last line, else the sum `du` reached (`scr/001-a-walk-the-budget-cuts-reads-as-a-seat-nobody-can-read.md`). {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_health_seat_disk_incremental_test.exs test/loop_host_health_seat_disk_test.exs` green (Linux; run on the check host).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units -- the script as it was before this task: the timeout ends `du` and its reader together
  Caught-by: packages/lagrange_host/test/loop_host_health_seat_disk_incremental_test.exs -- "a seat whose walk the budget cuts keeps its last line, and with none shows what was read" (`unread`)

## 2. The keeper (`deployment/FR-9393`)

- [x] 2.1 Write `deployment/FR-9393/S4` and `S5` in `packages/lagrange_host/test/loop_host_disk_keeper_test.exs`. Then give `lagrange-disk-keeper` the walk lock, the wall and the per-entry reclaim with its cursor and round records. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_disk_keeper_test.exs` green (Linux; run on the check host).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-disk-keeper -- the cursor is never written, so every pass redoes the first entry
  Caught-by: packages/lagrange_host/test/loop_host_disk_keeper_test.exs -- `deployment/FR-9393/S5` (`proj/_build` remains)
- [x] 2.2 Write "a run marks the deps cache it takes as used now" (`deployment/FR-9393`) in `packages/lagrange_host/test/loop_host_mix_test.exs`. Then let `lagrange-mix` touch the deps cache a run takes, so a round of several keeper passes never drops one taken up meanwhile. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_mix_test.exs` green (Linux; run on the check host).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:337 -- `touch "$d"` in `run_here` replaced by `true`
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs:553 -- "a run marks the deps cache it takes as used now"
- [x] 2.3 Write "an entry larger than the wall ends each pass in time and is done after several" and "a pass killed inside an entry goes on from its place" (`deployment/FR-9393`) in `packages/lagrange_host/test/loop_host_disk_keeper_test.exs`. Then let `lagrange-disk-keeper` carry the walk inside an entry over passes, and let the disk pass count only measuring seconds (`scr/001-an-entry-larger-than-the-wall-never-ends.md`). {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_disk_keeper_test.exs test/loop_host_health_seat_disk_incremental_test.exs` green (Linux; run on the check host).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-disk-keeper -- the script as it was before this task: an entry is searched whole and the wall is read between records
  Caught-by: packages/lagrange_host/test/loop_host_disk_keeper_test.exs -- "an entry larger than the wall ends each pass in time and is done after several", "a pass killed inside an entry goes on from its place"
