## 1. The pass bound (`deployment/FR-2637`)

- [x] 1.1 Split `lagrange-health-units` into the pass, `--probe` and `--disk` modes, with the per-step wall, the stamps and `slow-host.txt`; install `lagrange-health-{probe,disk}.{service,timer}`, move the share grant and the green fetch to the probe service, and wall the pass with `TimeoutStartSec` and `ExecStopPost` in the `loop_host` role. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_health_test.exs test/loop_host_health_seat_disk_test.exs test/loop_host_health_system_restarts_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units -- the pass writes seatdisk for each account again, and `slow()` never prints a stamp past its bound
  Caught-by: packages/lagrange_host/test/loop_host_health_seat_disk_test.exs -- `deployment/FR-2637/S1` (`du` called twice); packages/lagrange_host/test/loop_host_health_test.exs -- `deployment/FR-2637/S2` (no probe line)
- [x] 1.2 Raise each `slow-host.txt` line as `health:slow:KIND` in `Lagrange.Loop.HealthPass.Units`, and drop the fetch from `Lagrange.Loop.HealthPass.Delivery`. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/health_pass_test.exs test/lagrange/loop/health_pass_delivery_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex -- `slow/1` is left out of `findings/3`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs -- `deployment/FR-2637/S5` (no `health:slow:` key)
