## 1. The shared reading

- [ ] 1.1 Write `testing/FR-1538/S1` first in `packages/gatehouse/test/gatehouse/proc_table_test.exs`, with a reader option that counts calls and a `ps` wrapper on `PATH` that logs each start. It is red on the base, where each lane and the sweeper start `ps`. Then add `Gatehouse.ProcTable` by design D1 (reading at most once a second, started by the first subscriber, stopped by the last, the `ps` fallback off Linux), and move `Watch.usage/1` and `Yield.tree/1` onto it. {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/proc_table_test.exs test/gatehouse/gates_yield_test.exs test/gatehouse/tests/lanes_test.exs` green.
  Fault-injection plan: (a) a reading per subscriber request with no age check: S1's call count is over 7; (b) RSS read from field 23 (`vsize`) instead of 24: the RSS-cap test of `testing/FR-904` and S2 fail. Caught-by: `testing/FR-1538/S1`, `testing/FR-1538/S2`.
- [ ] 1.2 After 1.1, write `testing/FR-1538/S2` and `S3` first in the same file. Then take `StepCpu`'s OS part from the shared reading, keeping its 500 ms BEAM tick. {after: 1.1} {tokens: 25000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/proc_table_test.exs test/gatehouse/step_cpu_test.exs` green.
  Fault-injection plan: (a) `StepCpu` keeps its own `/proc` scan: S3 fails on the call count; (b) `Watch` reads the kept reading without asking for one under 1 s old: S2 fails on the 3 s bound. Caught-by: `testing/FR-1538/S2`, `testing/FR-1538/S3`.

## 2. Gates and the real host

- [ ] 2.1 Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate read-the-process-table-once-a-second-per-gate --strict`. Verify each exits 0. {after: 1.2} {tokens: 8000} {no-behavior: gate runs; no logic} {tier: standard}
- [ ] 2.2 After it lands on dev1, record in `docs/agents/measurements.md` as MEASURED: the read syscalls a second of one live precommit VM during its suites (from `/proc/<pid>/io` `syscr` over 30 s), against the 1,841 to 3,177 of design.md, Evidence. Verify the row names the host, the date and both figures. {after: 2.1} {tokens: 5000} {no-behavior: a measurement; the logic is graded by 1.1 and 1.2} {tier: standard}
