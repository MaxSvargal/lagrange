## 1. The queue

- [x] 1.1 Write `testing/FR-1239/S1` to `S3` first in `packages/gatehouse/test/gatehouse/heavy_queue_test.exs` with OS processes on a temp queue directory and one seat; S1 is red on the base, where waiters retry in no order. Then add tickets, the admitter under `flock` and `enqueue --after` of design D1 and D2. Verify S1 to S3 and `heavy_run_test.exs`. Oracle: admitting the first ticket found by directory listing instead of enqueue time breaks S1's order.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/queue.ex -- `tickets/1` sorted newest first, so the admitter took the last enqueued ticket (ids sort by enqueue time, so a bare directory listing is the right order and cannot be injected)
  Caught-by: packages/gatehouse/test/gatehouse/heavy_queue_test.exs:23 -- "runs queued behind a held seat start in the order they were enqueued"
- [x] 1.2 After 1.1, write `testing/FR-1240/S1` to `S3` first in `packages/gatehouse/test/gatehouse/heavy_wait_test.exs`; S1 is red on the base. Then add `wait`, `status` and the admission timeout of design D3 and D4, and make `mix gatehouse.heavy -- CMD` enqueue and wait (D6). Verify S1 to S3. Oracle: a timeout set at enqueue ends S2's run at minute 30 of its wait.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/queue.ex -- `execute/2` counted the run's deadline from enqueue (the time in the queue taken off the timeout), so a run that waited longer than its timeout was stopped at once
  Caught-by: packages/gatehouse/test/gatehouse/heavy_wait_test.exs:64 -- "the timeout counts from admission, not from enqueue"
- [x] 1.3 After 1.2, write `testing/FR-1241/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_reboot_test.exs`, a reboot simulated by killing every run and calling the boot entry; S1 is red on the base. Then add the boot pass of design D5. Verify S1 and S2. Oracle: a boot pass that requeues `running` tickets reruns A in S1.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/queue.ex -- `tend/2` on `boot?` put a `running` ticket whose runner is gone back to `queued` instead of `lost`, so the boot pass gave A a new runner
  Caught-by: packages/gatehouse/test/gatehouse/heavy_reboot_test.exs:29 -- "after a reboot the running run is lost and the queue runs in order"

## 2. The host

- [x] 2.1 {person: person/001-check-the-queue-wiring-on-the-loop-host.md} After 1.3, make `lagrange-prepush` enqueue when every seat is busy and make `--wait` call `wait`, and install the boot unit and `heavy.slice` in the `loop_host` role. Verify `loop_host_prepush_test.exs`, the role's Molecule scenario and `mix host.converge --check` on staging. {no-behavior: host wiring graded by its existing script tests and scenario} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate queue-heavy-runs-and-wait-on-them-by-id --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}

## 5. Amendment 2026-11-14: the prepush start queues

- [x] 5.1 After 2.1, write `deployment/FR-386/S1` to `S4` first in `packages/lagrange_host/test/loop_host_prepush_queue_test.exs` with the rendered script, a stubbed `systemd-run` and a stubbed `mix gatehouse.heavy`; S1 is red on the base, where the script refuses. Then add the enqueue path, `--wait ID` and the superseding of design D7, and the `branch` and `sha` fields of `Gatehouse.HeavyRun`'s ticket. Verify S1 to S4 and `loop_host_prepush_test.exs`. Oracle: superseding by branch name alone, without the ancestor test, ends the sibling run in S4.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/queue.ex -- `supersede/4` kept every queued ticket of the branch (the `ancestor?/3` filter forced true), so a start superseded by branch name alone
  Caught-by: packages/lagrange_host/test/loop_host_prepush_queue_test.exs:563 -- "a descendant of main and a sibling sha of lane leave the queued runs alone"
