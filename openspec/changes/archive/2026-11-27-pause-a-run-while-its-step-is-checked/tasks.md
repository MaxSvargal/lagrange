## 1. Pause during the checks (`engine/FR-623`)

- [x] 1.1 Park a running run with no open stage on its newest stage when it finished `:ok` and has not handed off; end the after-checks on the run's stop; hand off nothing while paused. Oracle: a pause during a blocking after-check opens a `:paused` gate on that stage and no hand-off follows; a resume re-runs the check and hands off. {tokens: 40000}
  Verify: `cd packages/lagrange_engine && mix test test/lagrange/engine/pause_while_checked_test.exs` passes.
  Fault-injection: `judged/1` awaits the checks without hearing the run's stop
  Caught-by: engine/FR-623/S1

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
