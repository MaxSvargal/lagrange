## 1. Admission (`testing/FR-1492`)

- [x] 1.1 Write `testing/FR-1492/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/idle_admission_test.exs`. Both are red on the base, which admits all seven lanes in S1. Then count a settling lane at the larger of its use and its granted cores, and size the settle window from the directory's recorded start overhead. Verify S1, S2 and `testing/FR-1305/S1` to `S4`. Oracle: counting the granted cases instead of their cores admits one lane in S1. {tokens: 40000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/idle_admission_test.exs test/gatehouse/tests/live_admission_test.exs test/gatehouse/tests/load_ceiling_admission_test.exs test/gatehouse/tests/lanes_test.exs test/gatehouse/tests/lane_cases_env_test.exs test/gatehouse/tests/lane_partition_env_test.exs test/gatehouse/budget_cgroup_test.exs test/gatehouse/tests/repeat_pool_test.exs` (61 tests, 0 failures). A sized lane's grant is the idle cores less the settling lanes' holds and the headroom; it is admitted while that grant is at least 2. The oracle does not hold under this arithmetic: S1 admits one lane holding 14 cores either way.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `settling/1` counted a lane at its use alone, not the larger of its use and its grant
  Caught-by: packages/gatehouse/test/gatehouse/tests/idle_admission_test.exs:254 -- "the first pass admits within the idle cores" (seven lanes admitted, 21 to 12 cases)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `admit/1` kept every lane for the configured window, not its take's
  Caught-by: packages/gatehouse/test/gatehouse/tests/idle_admission_test.exs:267 -- "a quiet start keeps its cores until its overhead passes" (the further lane started at 40 s)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `room/3` sized the grant without the headroom
  Caught-by: packages/gatehouse/test/gatehouse/tests/idle_admission_test.exs:254 -- the first lane took 24 cases, 16 cores

## 2. Gates

- [ ] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
