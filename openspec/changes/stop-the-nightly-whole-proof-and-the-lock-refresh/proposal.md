## Why

The owner, 2026-12-13, translated: "turn off the checks that never work properly".

Two timers of the gate account on the check host 178 ran every night and never finished. On the base the loop_host role wrote and enabled both on every converge; the lines below are where this change turns them off:

- `lagrange-green-full.timer` (03:00, `deployment/FR-295`), from `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/green_full.yml:27` on `lagrange_loop_green_full_schedule` (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:179`): "prove the main of lagrange, resher whole with every tier and move green".
- `lagrange-deps-refresh.timer` (Sundays 03:30, the draft `deployment/FR-1498` of `refresh-dependencies-weekly-on-the-loop-host`), from `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/deps_refresh.yml:1`, included at `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/account.yml:190`: "refresh the dependency locks and land them on green".

## Evidence

Measured on 178:

- `refs/heads/green` of resher last moved 2026-12-07 02:21, of lagrange 2026-12-04 03:11; the nightly proof moved neither since.
- On 2026-12-13 both units ran 03:00-07:13 on stale bases (`58022b86`, `1074165b`), each holding about 1 h CPU plus its test VMs while the loops starved at load 130 on 64 cores. The orchestrator stopped both and ran `systemctl --user disable --now` on both timers by hand; the next converge would have turned them back on.

Green already has a mover that works on what was proved: `move-green-to-the-tree-a-train-proved` (`deployment/FR-1950`) moves green to each commit a train's green prepush judged. A whole proof of main already runs when the host is idle: `fill-a-check-hosts-idle-capacity-at-low-weight` (`deployment/FR-1589`) has `lagrange-filler` run `lagrange-green` at `Nice=19` for a prepush row whose main has no whole verdict, and the lane gate stops it the moment a claim waits.

## What Changes

- **`deployment/FR-295` (modified):** the loop_host play writes `lagrange-green-full.service` for the prepush account as before, but installs and enables `lagrange-green-full.timer` only when `lagrange_loop_green_full_schedule` is set. The default is empty, and an empty schedule removes a timer and its link a converge wrote before and stops the timer. `lagrange-green` and its whole proof are unchanged, so the filler's idle proof and a hand start of the service still work. The host probe's `proof` row is ok without a timer.
- **Lock refresh no longer runs:** the role installs neither the `lagrange-deps-refresh` helper nor its weekly user service and timer, and `lagrange_loop_deps_refresh_schedule` goes. A converge removes the installed helper, stops the timer and removes its units. The script and its test (`deployment/FR-1498/S1` to `S3`) stay in the package, uninstalled, so the draft `refresh-dependencies-weekly-on-the-loop-host` keeps its scenarios; its role part (task 1.2) is withdrawn by this change. Deleting the script and its test needs a person's recorded word (`mix gatehouse.instruct`). The loop's own refresh (`coding-loop/FR-577`, `coding-loop/FR-604`) and the nightly drift check (`deployment/FR-431`) stay.

## Replacement proposed

1. Green moves on the landing train's own green prepush (`deployment/FR-1950`), not on a separate nightly proof of a base that is already stale when it ends.
2. The whole proof with every tier runs only when the host is idle, through the filler (`deployment/FR-1589`), which yields to every lane-gate claim.
3. A lock refresh, if wanted again, runs as a loop lane (`coding-loop/FR-604`) through the same gate as any other change.

## Non-Goals

- `lagrange-deps-drift`, `lagrange-seat-prune` and the worktree sweep are unchanged.
- The `green-full` verdict rows, `lagrange-green-full` records and their readers (`coding-loop/FR-1648`, `testing/FR-1496`, `deployment/FR-1495`) stay; the filler's proof still writes them.

## Capabilities

### Modified Capabilities

- `deployment`: `deployment/FR-295` (modified).
