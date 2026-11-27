## 1. Nightly start (`deployment/FR-1495`)

- [x] 1.1 Write `deployment/FR-1495/S1` and `S2` first in `packages/lagrange_host/test`, red on the base (silent `exit 1`, no restart). Then route every early exit of `lagrange-green` through `fail`, fall back to the state directory, and add the manager restart and its check to the role. Oracle: restoring `mkdir "$lock" || exit 1` keeps S1 red. {tokens: 40000}
  Verify: `mix test --include local_play packages/lagrange_host/test/loop_host_green_start_test.exs` passes, red on the base.
  Fault-injection: `mkdir "$lock" || exit 1` restored
  Caught-by: deployment/FR-1495/S1

## 2. Base findings (`testing/FR-1496`)

- [x] 2.1 Write `testing/FR-1496/S1` and `S2` first in `packages/gatehouse/test`, red on the base. Then read the newest `green-full` record in the suite steps and pass a shared red whose closure the diff leaves alone. Oracle: ignoring the record keeps S1 red. {tokens: 50000}
  Verify: `mix test packages/gatehouse/test/gatehouse/tests/nightly_base_findings_test.exs` passes, red on the base.
  Fault-injection: the record ignored
  Caught-by: testing/FR-1496/S1

## 3. Gates

- [x] 3.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
