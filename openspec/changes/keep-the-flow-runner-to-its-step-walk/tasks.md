## 1. Pin the behaviour first

- [x] 1.1 Write `packages/lagrange_engine/test/lagrange/engine/flow/runner_blocks_test.exs`, characterization tests on `main` before any move: a `map` step over three items joins once with three results in item order (fixture `map :each`, `test/support/fixtures/flows.ex:190`); a step answering `{:submitted, ref}` parks, and a poll answering done finishes the step with the polled output (fixture in `test/support/fixtures/ask_flows.ex`); a `wait on: {:signal, name}` past its deadline takes its `on_deadline` step (`test/support/fixtures/deadline_flows.ex`). Verify: `cd packages/lagrange_engine && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/engine/flow` is green, and record its test count in the commit message. {tokens: 40000}
  Fault-injection plan: change `join/4`'s count comparison to `count - 1`; the `map` test fails. Return `:ok` from `polled` without settling; the provider job test fails.
  Not run in this lane (operator mode): the orchestrator runs the suite and records the count.

## 2. Move without changing

- [x] 2.1 Move the row and transaction helpers into `Lagrange.Engine.Flow.Runner.Record` by D2, the runner calling them by remote call. Verify: the same command as 1.1, same count, and the engine suite (`mix test` in `packages/lagrange_engine`) green. {tokens: 30000}
  Fault-injection plan: drop the `item` key from `Record.row/3`; `runner_blocks_test.exs` fails on the `map` join.
  Not run in this lane (operator mode); each file parses and every local call resolves.
- [x] 2.2 Move the provider-job block into `Flow.Runner.Jobs` and the compensation block into `Flow.Runner.Compensation`, with `compensable/1` and `compensate_as/4` as `defdelegate`s on `Flow.Runner` (D2, D3). Verify as in 2.1. {tokens: 35000}
  Fault-injection plan: reverse the newest-first order in `Compensation.compensable/1`; `runner_test.exs` fails.
  Not run in this lane (operator mode); each file parses and every local call resolves.
- [x] 2.3 Move the `map` block into `Flow.Runner.Map` and the detached-child block into `Flow.Runner.Detached`, with `start_detached/4` and `join/2` as `defdelegate`s. Verify as in 2.1, and `detached_child_test.exs` green. {tokens: 35000}
  Fault-injection plan: skip `cancel_child` in `Detached.join_detached/2`; `detached_child_test.exs` fails.
  Not run in this lane (operator mode); each file parses and every local call resolves.
- [x] 2.4 Move the wait block into `Flow.Runner.Waits` (D2). Verify as in 2.1, and `deadline_moment_test.exs` green. {tokens: 30000}
  Fault-injection plan: make `Waits` ignore the stored deadline and recompute it; `deadline_moment_test.exs` fails.
  Oracle: `git diff --stat origin/main -- packages/lagrange_engine/test` lists only `runner_blocks_test.exs`.
  Not run in this lane (operator mode); each file parses, every local call resolves, and the oracle lists only `runner_blocks_test.exs`.

## 3. Measure and gate

- [x] 3.1 Record `wc -l` of `runner.ex` and of each new module as `MEASURED` rows in this change's design.md. Verify: `runner.ex` is 750 lines or fewer, `mix xref graph --label compile-connected --source lib/lagrange/engine/flow/runner/waits.ex` (and each new file) prints no edge to `runner.ex`, and `mix gatehouse.api` reports no change to `packages/lagrange_engine/api.snapshot`. {tokens: 10000}
  Measured: `runner.ex` 737 lines. The xref and `mix gatehouse.api` checks did not run in this lane (operator mode).
- [ ] 3.2 Run `mix gatehouse.openspec.task_commit keep-the-flow-runner-to-its-step-walk --ticked` and `openspec validate keep-the-flow-runner-to-its-step-walk --strict`. Verify both exit 0. {no-behavior: gate runs} {tier: standard}
