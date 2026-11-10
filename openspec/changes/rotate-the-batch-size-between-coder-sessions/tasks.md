## 1. Rotation in the runner

- [x] 1.1 Write `coding-loop/FR-254/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/batch_arms_test.exs`; S1 is red where every session takes the configured cap. Then add `batch_rotate: false` to `Lagrange.Loop.Config`, the arm to the session in `Runner.session_for/3` by D1 and D2, and `"arm"` to the `turn` and `closed` events. Verify S1 and S2 and `packages/lagrange_loop/test/lagrange/loop/batch_test.exs`. Oracle: the scripted agent's request sessions show 1.1 alone and 1.2 to 1.4 together. {tokens: 60000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the `arm == "one"` cap of 1 replaced by the configured cap in `session_cap/1`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/batch_arms_test.exs -- "the arms alternate"

## 2. Figures per arm

- [x] 2.1 Write `coding-loop/FR-254/S3` and `S4` first in the same file; both red where `status` shows no arm. Then add the arm figures to `Status.metrics/1` and `Status.format/3` by D3. Verify S3, S4 and `packages/lagrange_loop/test/lagrange/loop/status_metrics_test.exs`. Oracle: the tokens per closed task of each arm equal the mean of the fixture events' `tokens`. {tokens: 50000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/status.ex -- the `n < 10` test of the not-yet-meaningful line replaced by `n < 1` in `arm_lines/1`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/batch_arms_test.exs -- "a small arm is not yet meaningful"

## 3. Gates

- [x] 3.1 Run `mix gatehouse.openspec.id_next coding-loop --peek` and confirm `coding-loop/FR-254` is still this change's. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate rotate-the-batch-size-between-coder-sessions --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
