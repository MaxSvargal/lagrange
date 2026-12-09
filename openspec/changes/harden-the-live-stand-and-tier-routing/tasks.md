## 1. Live stand spend (`coding-loop/FR-2246`)

- [ ] 1.1 {tier: standard} {tokens: 25000} Write `coding-loop/FR-2246/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/stand_live_test.exs`; then in `packages/lagrange_loop/lib/lagrange/loop/stand/live.ex` set `max_budget_usd` to the remaining budget before each turn and price each call by its own model.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/live.ex -- the cap left at the whole budget.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stand_live_test.exs -- `coding-loop/FR-2246/S1` (cap too high).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stand_live_test.exs` green.

## 2. Tunings (`coding-loop/FR-2247`, `coding-loop/FR-2248`)

- [ ] 2.1 {tier: standard} {tokens: 30000} Write `coding-loop/FR-2247/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/stand_tuning_test.exs`; then make `Score.settings/1` keep every value a role read and `Tuning.settle/1` match on any, and end a tuning open past its window with no matching run.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/tuning.ex -- matching on the last value only.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stand_tuning_test.exs -- `coding-loop/FR-2247/S1` (run not matched).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stand_tuning_test.exs` green.
- [ ] 2.2 {tier: standard} {tokens: 30000} Write `coding-loop/FR-2248/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/stand_tuning_test.exs`; then make `Tuning.apply/2` take the tuned model's figures from `Lagrange.Models` and the runner read the settings once per turn.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/tuning.ex -- the old `window` kept.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stand_tuning_test.exs -- `coding-loop/FR-2248/S1` (old figures).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stand_tuning_test.exs` green.

## 3. Runner gate tasks and holds (`coding-loop/FR-2249`, `coding-loop/FR-2250`, `coding-loop/FR-2251`)

- [ ] 3.1 {tier: deep} {tokens: 45000} Write `coding-loop/FR-2249/S1` and `coding-loop/FR-2250/S1` first in `packages/lagrange_loop/test/lagrange/loop/runner_gate_task_test.exs`; then in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` make `gate_run?/2` false when `given` or a running run exists, and make `family_held/2` skip a task for which `gate_run?/2` is true.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `gate_run?/2` ignoring `given`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_gate_task_test.exs -- `coding-loop/FR-2249/S1` (parked run left open).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/runner_gate_task_test.exs` green.
- [ ] 3.2 {tier: standard} {tokens: 20000} Write `coding-loop/FR-2251/S1` first in `packages/lagrange_loop/test/lagrange/loop/agent/stream_test.exs`; then read the family from the text in `limit/1` of `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex -- `family: nil` kept for text.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/agent/stream_test.exs -- `coding-loop/FR-2251/S1` (whole account held).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/agent/stream_test.exs` green.

## 4. Stand paths (`coding-loop/FR-2252`)

- [ ] 4.1 {tier: mechanical} {tokens: 15000} Write `coding-loop/FR-2252/S1` first in `packages/lagrange_loop/test/lagrange/loop/stand_liveness_test.exs`; then single-quote every path in the stub scripts of `fakes/1` in `packages/lagrange_loop/lib/lagrange/loop/stand/world.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/world.ex -- one path left unquoted.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stand_liveness_test.exs -- `coding-loop/FR-2252/S1` (preflight fails).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stand_liveness_test.exs` green.

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} {tier: gate} {tokens: 2000} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate harden-the-live-stand-and-tier-routing --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
