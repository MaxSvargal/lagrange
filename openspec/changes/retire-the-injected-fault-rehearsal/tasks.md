## 1. Remove the rehearsal

- [ ] 1.1 Write first a test in `packages/lagrange_loop/test/lagrange/loop/rehearsal_test.exs` that `mix lagrange.loop rehearse --faults` is refused as an unknown switch and that the nightly unit's steps hold no fault step; red on the base. Then delete `packages/lagrange_loop/lib/lagrange/loop/rehearsal/faults.ex`, `packages/lagrange_loop/lib/lagrange/loop/rehearsal/exit.ex`, the scratch-host fixtures and `packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_test.exs` and `fault_rehearsal_exit_test.exs`; remove `--faults` from `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` and the fault step from the nightly unit in `packages/lagrange_host`. Verify the new test passes and the plain rehearsal test still passes. Oracle: removing only the switch and leaving the nightly step fails the second assertion. {tokens: 30000}
  Fault-injection: packages/lagrange_host -- the nightly unit still runs the fault step
  Caught-by: packages/lagrange_loop/test/lagrange/loop/rehearsal_test.exs -- "the nightly unit holds no fault step"

## 2. Gates

- [ ] 2.1 Run the lane gate on the check host, `mix gatehouse.openspec.check` and `openspec validate retire-the-injected-fault-rehearsal --strict`. Verify each exits 0. {after: 1.1} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
