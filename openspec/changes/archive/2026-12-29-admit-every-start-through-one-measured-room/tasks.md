## 1. The decision (`testing/FR-9330`)

- [x] 1.1 Write `testing/FR-9330/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_run/room_test.exs` and `S3` in `packages/gatehouse/test/mix/tasks/gatehouse_heavy_room_test.exs`; each is red on the base, which has no `Gatehouse.HeavyRun.Room` and no `--kind`. Then add the module, `GATEHOUSE_PROC` and `GATEHOUSE_ROOM`, `room --kind` and the queue's local admission (design D1, D2). Verify the two files. {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/room.ex:66 -- the IO clause made `false and ...`, so IO pressure held no start
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run/room_test.exs:25 -- S1, FR-9362/S3 and packages/gatehouse/test/mix/tasks/gatehouse_heavy_room_test.exs:107 S3 red, 12/15 passed (2026-12-20)

## 2. The ranked room (`testing/FR-9331`, `testing/FR-9332`)

- [x] 2.1 Write `testing/FR-9331/S1` and `S2` first in `room_test.exs` and `testing/FR-9332/S1` in `packages/gatehouse_openspec/test/mix/tasks/lane_new_room_test.exs`, red on the base. Then add `wait/3`, `check/3`, the roadmap row's `priority` and the lane's rank (design D3, D4). Verify both files. {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/room.ex:212 -- a better-ranked waiter no longer answers `behind`, in `look/4` and `check/3`
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run/room_test.exs:86 -- FR-9331/S1 and S2 red, 6/8 passed (2026-12-20)

## 3. The loop turn (`coding-loop/FR-9333`)

- [x] 3.1 Write `coding-loop/FR-9333/S1` first in `packages/lagrange_loop/test/lagrange/loop/room_host_test.exs`, red on the base where only swap holds a turn. Then ask the room from `Lagrange.Loop.Room.check/1` (design D5). Verify the file. {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/room_host_test.exs` (3 tests green).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/room.ex:36 -- the host reading never asked, every answer `:ok`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/room_host_test.exs:29 -- "a host without an idle core holds a turn the swap lets in, CPU pressure alone does not"

## 4. Gates

- [x] 4.1 {no-behavior: gate runs} Run `mix gatehouse.openspec.check`, `openspec validate admit-every-start-through-one-measured-room --strict` and the lane gate. Verify each exits 0. {tier: gate}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
- [x] 4.2 Record MEASURED in design.md: load5 per core, CPU and IO pressure and DBConnection errors per hour a day after the landing, against 2026-12-19. {tier: deep} {no-behavior: moved to docs/agents/measurements.md}
