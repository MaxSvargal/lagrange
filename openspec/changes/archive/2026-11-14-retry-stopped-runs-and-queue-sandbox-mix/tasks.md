## 1. The sandbox's mix commands take turns

- [x] 1.1 `Lagrange.Hosting.Script.in_turn/3` queues the mix commands of one sandbox record, and `Script.run/3` sends every command through it. Verify: `sandbox/FR-312/S1`–`S2` in `packages/lagrange_hosting/test/lagrange/hosting/script_queue_test.exs` pass.

## 2. A stopped run can be retried

- [x] 2.1 `Lagrange.Engine.retry_run/2` (`Lagrange.Engine.Retry`) starts a successor at the stopped stage with copies of the finished stages, their artifacts and the run's own, and links the product's rows through `on_fork/3`. Verify: `engine/FR-606/S1`–`S2` in `packages/lagrange_engine/test/lagrange/engine/retry_test.exs` pass, and Axonn's `apps/axonn/test/axonn/studio/retry_build_test.exs` passes against this tree.

## 3. The fork's fallback is held

- [x] 3.1 A test where the echo lifecycle's `on_fork/3` refuses. Verify: `agents/FR-547/S1` in `packages/lagrange_engine/test/lagrange/engine/fork_test.exs` passes.
