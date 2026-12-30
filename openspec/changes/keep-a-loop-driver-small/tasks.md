## 1. The code a driver holds

- [ ] 1.1 Load at start only the modules a run calls, in chunks {tier: deep}
  - Verify: coding-loop/FR-1948/S1 coding-loop/FR-1948/S2
  - Fault-injection: packages/lagrange_loop/lib/lagrange/loop/live_code.ex -- `preload/2` takes every application of the build for the loop's own
  - Caught-by: packages/lagrange_loop/test/lagrange/loop/live_code_test.exs -- a module of the build that no run calls stays on disk
  - Fault-injection: packages/lagrange_loop/lib/lagrange/loop/live_code.ex -- `called/3` does not follow the calls of a named module
  - Caught-by: packages/lagrange_loop/test/lagrange/loop/live_code_test.exs -- the MCP server loads what its configuration calls, before the beam goes
