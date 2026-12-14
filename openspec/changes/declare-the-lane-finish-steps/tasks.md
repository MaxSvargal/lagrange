## 1. The walker (`coding-loop/FR-2185`, `coding-loop/FR-2186`)

- [ ] 1.1 {tier: deep} {tokens: 40000} Write `coding-loop/FR-2185/S1`, `S3` and `S4` first in `packages/lagrange_loop/test/lagrange/loop/finish_steps_test.exs`. Then add `Lagrange.Loop.Finish.Steps` (`run/3`, the step behaviour, the string, gate and turn steps) in `packages/lagrange_loop/lib/lagrange/loop/finish/steps.ex`, and read `finish:` lists with defaults, the appended `:review` and the load refusals in `packages/lagrange_loop/lib/lagrange/loop/config.ex`, leaving `merged:` as it is.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/finish/steps.ex -- after a repair the walk restarts at the first step.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_steps_test.exs -- `coding-loop/FR-2185/S1` (`mix one` runs twice).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/config.ex -- a list without `:review` kept as given.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_steps_test.exs -- `coding-loop/FR-2185/S4` (no `:review` in the list).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/finish_steps_test.exs` green.
- [ ] 1.2 {tier: deep} {tokens: 40000} Record today's finish as `coding-loop/FR-2186/S2`'s fixture in `packages/lagrange_loop/test/lagrange/loop/finish_events_test.exs`, and write `coding-loop/FR-2186/S1` in `packages/lagrange_loop/test/lagrange/loop/runner_names_no_finish_step_test.exs`. Then move the review routing of `review/3` into the `:review` step module under `packages/lagrange_loop/lib/lagrange/loop/finish/`, and replace `settle/3` and `review/3` in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` with a call to `Finish.Steps.run/3`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/finish/review.ex -- `reviewed` recorded without `round`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_events_test.exs -- `coding-loop/FR-2186/S2` (fields differ).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `settle/3` kept and still calls `Finish.commands/3`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_names_no_finish_step_test.exs -- `coding-loop/FR-2186/S1` (call found).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/finish_events_test.exs test/lagrange/loop/runner_names_no_finish_step_test.exs test/lagrange/loop/reviewer_turn_test.exs` green.

## 2. The review report as a step (`coding-loop/FR-2185`)

- [ ] 2.1 {tier: standard} {tokens: 25000} Write `coding-loop/FR-2185/S2` first in `packages/lagrange_loop/test/lagrange/loop/finish_steps_test.exs`. Then move the review report of `coding-loop/FR-1632` into a `:review_report` step under `packages/lagrange_loop/lib/lagrange/loop/finish/` that answers a note, and have the `:review` step put the note into the prompt through `Finish.prompt/3` in `packages/lagrange_loop/lib/lagrange/loop/finish.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/finish/steps.ex -- notes dropped between steps.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_steps_test.exs -- `coding-loop/FR-2185/S2` (prompt lacks `REPORT`).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/finish_steps_test.exs` green.
- [ ] 2.2 {no-behavior: docs text} {tier: mechanical} {tokens: 6000} Document the `finish:` list form, the named steps and the defaults in `packages/lagrange_loop/lib/lagrange/loop/config.ex`'s moduledoc and `packages/lagrange_loop/usage-rules/`.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} {tier: gate} {tokens: 2000} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate declare-the-lane-finish-steps --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
