## 1. Stand in the library (`coding-loop/FR-2188`)

- [x] 1.1 {tier: mechanical} {tokens: 30000} Move `packages/lagrange_loop/test/support/world.ex`, `world_coder.ex`, `scripted_agent.ex` and `replay_cli.ex` to `packages/lagrange_loop/lib/lagrange/loop/stand/` as `Lagrange.Loop.Stand.World`, `WorldCoder`, `ScriptedAgent` and `ReplayCli` (`@moduledoc tier: :internal`); update every `Lagrange.Loop.Test.World`, `WorldCoder`, `ScriptedAgent` and `ReplayCli` reference in `packages/lagrange_loop/test`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/world.ex -- `check!/2` passing two live loops of one change.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/simulation_test.exs -- `coding-loop/FR-307/S3` (two live loops fail).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/simulation_test.exs test/lagrange/loop/topology_test.exs` green; `git grep -n 'Loop.Test.World\|Loop.Test.ScriptedAgent' -- packages` empty.
- [x] 1.2 {tier: standard} {tokens: 25000} Write `coding-loop/FR-2188/S1` first in `packages/lagrange_loop/test/lagrange/loop/stand_command_test.exs`; then add `packages/lagrange_loop/lib/mix/tasks/lagrange.stand.ex` with `run [SCENARIO...]`, a scratch directory per scenario removed at its end, one line per scenario and a non-zero exit on a failure.
  Fault-injection: packages/lagrange_loop/lib/mix/tasks/lagrange.stand.ex -- the scratch directory kept.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stand_command_test.exs -- `coding-loop/FR-2188/S1` (directory removed).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stand_command_test.exs` green.

## 2. Liveness and the catalog (`coding-loop/FR-2189`)

- [x] 2.1 {tier: deep} {tokens: 60000} Write `coding-loop/FR-2189/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/stand_liveness_test.exs`; then add the liveness check to `step/1` in `packages/lagrange_loop/lib/lagrange/loop/stand/world.ex` (terminal, parked with reason and owner, or last event within `stall_ticks`), and the `silent:`, `exit:`, `refused:` and `note: :malformed` steps to `packages/lagrange_loop/lib/lagrange/loop/stand/scripted_agent.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/world.ex -- a parked run counted as live without its reason event.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stand_liveness_test.exs -- `coding-loop/FR-2189/S1` (scenario fails).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stand_liveness_test.exs` green.
- [x] 2.2 {tier: deep} {tokens: 70000} Write `coding-loop/FR-2189/S3` first in `packages/lagrange_loop/test/lagrange/loop/stand_liveness_test.exs`; then add the catalog in `packages/lagrange_loop/lib/lagrange/loop/stand/catalog.ex` with the twelve faults of the requirement, each with its expected end state and reason, and their stubs in `world.ex` (mirror `pre-receive` refusal, disk-free stub, repo restart). A scenario whose fix is an open change is tagged with that change and runs red until it lands; record the first run's red count as the metric baseline in this change's design.md.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/catalog.ex -- the expected reason of `limit_refused` ignored.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stand_liveness_test.exs -- `coding-loop/FR-2189/S3` (wrong end reported).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stand_liveness_test.exs` green except scenarios tagged with an open change.

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} {tier: gate} {tokens: 2000} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate prove-no-run-stalls-on-the-simulation-stand --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
