## 1. Ceiling

- [ ] 1.1 Write `verification/FR-1179/S1` to `S5` first in `packages/gatehouse/test/gatehouse/ceiling_test.exs`, each spawning a child VM with the test VM's code path; all five are red with no `Gatehouse.Ceiling`. Then add `Gatehouse.Ceiling` by design D1 to D3 and D6, make `Gatehouse.Budget.total/0` public, and start it in `Gatehouse.Tests.Recorder.attach/0` with the heap cap (D4) and in `Mix.Tasks.Gatehouse.Run.run/1` without it (D5). Verify S1 to S5. Fault-injection: drop the sampling loop so only the start checks; S1 fails, since the VM waits past the growth and prints `missed`. Caught-by: S1. Fault-injection: drop `heap: true` from `Recorder.attach/0`; S5 fails on the default `max_heap_size`. Caught-by: S5.
- [ ] 1.2 Run the heaviest suites with every VM's peak total and peak per-process heap sampled every 100 ms, and record them as `MEASURED` in the design. Verify every peak total is under the 8 GB default and every per-process peak under the 4 GB heap cap. {no-behavior: a recorded run; the logic is graded by 1.1}

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate stop-a-test-vm-at-a-memory-ceiling --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
