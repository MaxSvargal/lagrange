## 1. A step over the ceiling (`verification/FR-10635`)

- [x] 1.1 Write `verification/FR-10635/S1` first in `packages/gatehouse/test/gatehouse/ceiling_test.exs`, then kill the largest running step in `Gatehouse.Ceiling` in place of the halt. {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/ceiling_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/ceiling.ex -- the watchdog halts the VM whatever runs, as before this change.
  Caught-by: packages/gatehouse/test/gatehouse/ceiling_test.exs -- `verification/FR-10635/S1`, status 137 for 0, the second step never ran.

## 2. Whole-tree Credo (`verification/FR-10636`)

- [x] 2.1 Write `verification/FR-10636/S1` first in `packages/gatehouse/test/gatehouse/steps_test.exs`, then run Credo of a whole tree in a bounded child in `Gatehouse.Steps.task/2`. {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/steps_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/steps.ex -- whole-tree Credo reruns the Mix task in the gate's VM, as before this change.
  Caught-by: packages/gatehouse/test/gatehouse/steps_test.exs -- `verification/FR-10636/S1`, no child `mix` started.

## 3. Rollout

- [x] 3.1 {needs: orchestrator} Read `~/loops/logs/prepush-<sha>.verdict` of the next RESHER main after the landing; it is not `lost`. {after: 1.1, 2.1} {no-behavior: a live check} {tier: mechanical} {no-behavior: moved to verify-finished-changes-on-their-hosts}
- [x] 3.2 {needs: orchestrator} Measure the peak memory and seconds of Credo on the check host. {after: 2.1} {no-behavior: a measurement} {tier: mechanical} {no-behavior: moved to verify-finished-changes-on-their-hosts}
