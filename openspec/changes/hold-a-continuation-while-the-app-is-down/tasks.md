## 1. Code

- [x] 1.1 Write `agents/FR-1950/S1` to `S3` first in `packages/lagrange_engine/test/lagrange/engine/stage_continuation_count_test.exs` with a stub probe and a recorded sleep; then add `continuation_probe`, `continuation_delay_ms` and `continuation_delay_cap_ms` to `Lagrange.Engine.Pipeline` and read them in `StageExecution.continuation_verdict/3` and `continue_live/1`. {tokens: 60000}
  Fault-injection: `packages/lagrange_engine/lib/lagrange/engine/stage_execution.ex` -- `held_while_down/2` returns the verdict unchanged; S1 continues a stage whose app is down.
  Caught-by: `packages/lagrange_engine/test/lagrange/engine/stage_continuation_count_test.exs` (`agents/FR-1950/S1`).
  Verify: not run in the lane (operator no-check mode, and the engine's dev deps are not fetched in this worktree). The probe is the behaviour `Lagrange.Engine.ContinuationProbe`; `Pipeline.app_down?/1` and `Pipeline.continuation_delay_ms/1` read the settings; the delay is a plain `Process.sleep/1` before `continue_live/1` counts the continuation, and the tests assert the computed delays rather than a recorded sleep.

## 2. Gates

- [ ] 2.1 Run the gates for `lagrange_engine`. {no-behavior: gate runs; no logic}
