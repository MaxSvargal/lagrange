## 1. Code

- [x] 1.1 Write `coding-loop/FR-1948/S1` first in `packages/lagrange_loop/test/lagrange/loop/live_code_test.exs`, red on the base; then keep a run on its start code by design D1. {tokens: 40000}
  Verify: not run (operator mode, the machine is overloaded); the orchestrator runs `packages/lagrange_loop/test/lagrange/loop/live_code_test.exs`. Design D1 took its first option: `Lagrange.Loop.LiveCode.preload/1` loads every module of the build when `mix lagrange.loop run` starts. A run is not stopped with the restart exit when its checkout moves; the scenario's first branch holds without it.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/live_code.ex -- preload/1 loads none of the build's modules at start
  Caught-by: packages/lagrange_loop/test/lagrange/loop/live_code_test.exs -- "the checkout is rebuilt under a live run"

## 2. Gates

- [x] 2.1 Run the gates the loop runs for `lagrange_loop`. {no-behavior: gate runs; no logic}
