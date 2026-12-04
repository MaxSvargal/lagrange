## 1. Admission (`testing/FR-1492`)

- [x] 1.1 Write `testing/FR-1492/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/idle_admission_test.exs`. Both are red on the base, which admits all seven lanes in S1. Then count a settling lane at the larger of its use and its granted cores, and size the settle window from the directory's recorded start overhead. Verify S1, S2 and `testing/FR-1305/S1` to `S4`. Oracle: counting the granted cases instead of their cores admits one lane in S1. {tokens: 40000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/idle_admission_test.exs test/gatehouse/tests/live_admission_test.exs test/gatehouse/tests/load_ceiling_admission_test.exs test/gatehouse/tests/lanes_test.exs test/gatehouse/tests/lane_cases_env_test.exs test/gatehouse/tests/lane_partition_env_test.exs test/gatehouse/budget_cgroup_test.exs test/gatehouse/tests/repeat_pool_test.exs` (62 tests, 0 failures). Orchestrator decision: a sized lane's grant is a fair share of the room, `room = idle - settling - headroom`, `grant = min(max(div(room, queued), 2), room)` over the takes queued with it, admitted while the grant and its cases are at least 2; the takes already sent queue before any is admitted. S1: room 14 over seven takes, a grant of 2 each, all seven start on `lane_cases(2)` cases and hold 14. A finished lane leaves the settle window. Unsized on purpose: `testing/FR-1305/S2` (a sized lane holds at least its grant of 2, so its 0.4-core use never shows, and three need 6 of the 4 free), `testing/FR-1242/S1` and `testing/FR-1294/S3` (8 idle less 2 leave room for three grants of 2, the scenario starts five). `testing/FR-1242/S4` and the database case run at headroom 0, their numbers' base.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `room/3` granted the whole room, not a share
  Caught-by: packages/gatehouse/test/gatehouse/tests/idle_admission_test.exs:262 -- "the first pass admits within the idle cores" (one lane started on 14 cores)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- a take was admitted before the takes sent with it queued
  Caught-by: packages/gatehouse/test/gatehouse/tests/idle_admission_test.exs:262 -- the first lane took the whole room
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `settling/1` counted a lane at its use alone, not the larger of its use and its grant
  Caught-by: packages/gatehouse/test/gatehouse/tests/idle_admission_test.exs:291 -- "a quiet start keeps its cores until its overhead passes" (the further lane started at 40 s)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `admit/1` kept every lane for the configured window, not its take's
  Caught-by: packages/gatehouse/test/gatehouse/tests/idle_admission_test.exs:291 -- the further lane started at 40 s
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `release/2` kept a finished lane in the settle window
  Caught-by: packages/gatehouse/test/gatehouse/tests/idle_admission_test.exs:276 -- "a finished lane gives back the cores it was granted" (the next lane waited)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `room/3` sized the grant without the headroom
  Caught-by: packages/gatehouse/test/gatehouse/tests/idle_admission_test.exs:262 -- the last lane took 4 cores, 16 held

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
  Verify: `mix precommit` green on tree fe9eb2d72bd0; `mix openspec.check` exit 0.
