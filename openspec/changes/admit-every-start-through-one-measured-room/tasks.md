## 1. The decision (`testing/FR-9330`)

- [ ] 1.1 Write `testing/FR-9330/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_run/room_test.exs` and `S3` in `packages/gatehouse/test/mix/tasks/gatehouse_heavy_room_test.exs`; each is red on the base, which has no `Gatehouse.HeavyRun.Room` and no `--kind`. Then add the module, `GATEHOUSE_PROC` and `GATEHOUSE_ROOM`, `room --kind` and the queue's local admission (design D1, D2). Verify the two files.

## 2. The ranked room (`testing/FR-9331`, `testing/FR-9332`)

- [ ] 2.1 Write `testing/FR-9331/S1` and `S2` first in `room_test.exs` and `testing/FR-9332/S1` in `packages/gatehouse_openspec/test/mix/tasks/lane_new_room_test.exs`, red on the base. Then add `wait/3`, `check/3`, the roadmap row's `priority` and the lane's rank (design D3, D4). Verify both files.

## 3. The loop turn (`coding-loop/FR-9333`)

- [ ] 3.1 Write `coding-loop/FR-9333/S1` first in `packages/lagrange_loop/test/lagrange/loop/room_host_test.exs`, red on the base where only swap holds a turn. Then ask the room from `Lagrange.Loop.Room.check/1` (design D5). Verify the file.
- [ ] 3.2 Write `coding-loop/FR-9333/S2` in `room_host_test.exs` and `S3` and `S4` in `packages/lagrange_loop/test/lagrange/loop/load_wait_log_test.exs`; S3 is red on the base, which logs no load wait. Then log the wait's reason each 5 minutes from `Lagrange.Loop.Accounts`, the slot taken only after admission. Verify both files.

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs} Run `mix gatehouse.openspec.check`, `openspec validate admit-every-start-through-one-measured-room --strict` and the lane gate. Verify each exits 0.
- [ ] 4.2 {later: docs/agents/measurements.md a day of 178 under the new rule} Record MEASURED in design.md: load5 per core, CPU and IO pressure and DBConnection errors per hour a day after the landing, against 2026-12-19.
