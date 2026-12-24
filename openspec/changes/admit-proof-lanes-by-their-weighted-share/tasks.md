## 1. The owed share (`testing/FR-1312`)

- [x] 1.1 Write `testing/FR-1312/S1` to `S3` first in `packages/gatehouse/test/gatehouse/budget_share_test.exs` over a fixture control group tree in a temporary directory, with `cpu.weight` and two `cpu.stat` readings per group; red with no share reader. Then add the share to the sampler of `Gatehouse.Budget.idle_reader/1`, reading the run's group from `/proc/self/cgroup` and a root the test can point at (design D1, D2, D4). Verify S1 to S3 and the existing budget tests. Oracle: counting idle siblings in the sum reads 13, the host figure, instead of 14 in S2's fixture with a second sibling of weight 1000 that used no CPU. {tokens: 45000}
  Verify: `mix test test/gatehouse/budget_share_test.exs test/gatehouse/budget_test.exs test/gatehouse/budget_cgroup_test.exs test/gatehouse/tests/live_admission_test.exs` in packages/gatehouse, 30 passed; red (5 of 5) before the reader. The split keeps a sibling below its weighted part at its use (scr/001).
  Fault-injection: packages/gatehouse/lib/gatehouse/budget.ex -- `busy/3` keeps siblings that used no CPU and `fill/4` never gives a light sibling's rest away, so every sibling counts by its weight
  Caught-by: packages/gatehouse/test/gatehouse/budget_share_test.exs:77 -- "an idle sibling does not shrink the share" reads {13, 5}, 13 cores (and :90, {0, 0})
- [x] 1.2 After 1.1, write `testing/FR-1312/S4` first in `packages/gatehouse/test/gatehouse/tests/live_admission_test.exs` beside the `testing/FR-1242/S1` and `S2` cases, with a scripted reader; then print `<n> idle cores (<m> owed)` in the progress line of `Gatehouse.Tests.Lanes`. Verify S4, S1's progress line and the existing lane admission tests. Oracle: a runner that ignores memory when the share is high admits 10 lanes in S4. {tokens: 30000}
  Verify: `mix test test/gatehouse/tests/live_admission_test.exs test/gatehouse/budget_share_test.exs test/gatehouse/budget_cgroup_test.exs` in packages/gatehouse, 22 passed; S4 red on its progress line before the change. S4 asserts S1's line, `0 idle cores (12 owed)`.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `room/3` waits on memory only while fewer than 10 cores read free
  Caught-by: packages/gatehouse/test/gatehouse/tests/live_admission_test.exs:142 -- "memory still binds a slice owed most of the host" admits lanes 5 to 9

## 2. Other steps yield (`testing/FR-1313`)

- [x] 2.1 Write `testing/FR-1313/S1` and `S2` first in `packages/gatehouse/test/gatehouse/gates_yield_test.exs` with a stub `affected` step that holds a lane and a stub step that records its own `ps -o ni=`; red on the base, where both read the gate's niceness. Then start other steps' commands under `nice -n 10` in `Gatehouse.Gates` while the lane runner reports a running or waiting lane (design D3). Verify S1, S2 and `gates_beside_test.exs`. Oracle: renicing the lanes instead of the step gives the lanes niceness 10 in S1. {tokens: 35000}
  Verify: `mix test test/gatehouse/gates_yield_test.exs test/gatehouse/gates_beside_test.exs test/gatehouse/gates_test.exs` in packages/gatehouse, 32 passed; S1 red on the base (the scan read 0). A step's commands are spawned by its own code, not by `Gatehouse.Gates`, so `Gatehouse.Gates.Yield` renices them once a second (`renice 10`) instead of prefixing `nice -n 10`: the processes the ports of a step's process tree opened, found by the step's group leader, and their descendants; children forked after the sweep inherit 10.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/yield.ex -- the sweep renices the suites step's processes instead of the other steps'
  Caught-by: packages/gatehouse/test/gatehouse/gates_yield_test.exs:80 -- "S1 a static step beside waiting lanes runs at niceness 10" reads 0 (and :106 catches a sweep that ignores whether the suites step runs, {10, 10})

## 3. Measure

- [ ] 3.1 {no-behavior: measurement} After 1.2 and 2.1 reach dev1, compare the `affected` CPU over wall and the most lanes at once of three prepush runs with `--all`-sized selections against b0216ad8; oracle: at least 8 cores while lanes wait with memory to spare, and `affected` under 2,000 s for a selection of over 1,600 items; `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 15000} {tier: standard}

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate admit-proof-lanes-by-their-weighted-share --strict`. Verify each exits 0. {tokens: 15000}
  Verify: each exited 0 on the tree of 2.1: precommit green on base main at 6f05c8593, 0 id collisions, `openspec: clean`, the change is valid.
