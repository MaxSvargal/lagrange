## 1. Stopped runs

- [x] 1.1 Halt the gate's BEAM with 143 on SIGTERM (`:os.set_signal/2` and a handler), and report a routed run green only with its step table and a recorded pass. Verify: `test/gatehouse/heavy_run/stopped_run_test.exs` passes.
