## 1. Plan

- [x] 1.1 Switch this change to the `lagrange` schema and write one `deployment` requirement per bullet of What Changes, with ids from `mix gatehouse.openspec.id_next deployment`. Verify `openspec validate retry-a-converge-on-a-transient-host-fault --strict` passes. {tokens: 30000} {tier: mechanical} {no-behavior: planning only}
  {no-behavior: planning only}

## 2. Build

- [x] 2.1 The pin preflight in `mix host.converge`. Verify with a fake runner: a source without the sha gives one `fail` row and runs no play; a source with it runs the play. {tokens: 60000} {tier: deep}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/source.ex -- report `ok pin-source` when the source answers and lacks the pin.
  Caught-by: packages/lagrange_host/test/host_converge_pin_preflight_test.exs -- `deployment/FR-9342/S1` (2 of 5 tests fail: the play runs, no `fail` row).
- [x] 2.2 The retry of a transient fault. Verify with a fake runner: exit 4 twice then 0 converges with two `retry` rows; exit 2 with no fault text fails at once; three exits 4 fail with the fault named. {tokens: 60000} {tier: deep}
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.converge.ex -- treat a non-zero exit with no transient fault text as a fault and rerun it.
  Caught-by: packages/lagrange_host/test/host_converge_retry_test.exs -- `deployment/FR-9343/S2` (the task failure runs twice and prints a `retry` row).
