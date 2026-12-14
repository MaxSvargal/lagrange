## Why

Owner, 2026-12-09 (translated): "We need a test stand to test the behaviour of the whole system and judge its quality and efficiency ... automated tests that check the agents never get stuck waiting or broken anywhere, with edge cases handled, proven in a real test (off for the automatic tests, and possible to run spending real money to test the models' real behaviour)."

The loop already has the pieces of a stand, all in `packages/lagrange_loop/test/support`:
- `Lagrange.Loop.Test.World` runs whole-loop ticks with a mirror, clones, a systemd stub and the scripted coder (`testing/FR-1189`). Its simulation checks spend, parks, prompt size and duplicate live loops (`coding-loop/FR-307`).
- `World.faults/0` knows one fault, `:move_main` (`packages/lagrange_loop/lib/lagrange/loop/stand/world.ex:137`).
- `ScriptedAgent` and `ReplayCli` play scripts and recorded sessions.
- `Lagrange.Loop.Drill` injects faults on a copy of a host loop (`coding-loop/FR-1961`), and the hourly canary times one fixed change (`coding-loop/FR-1913`).

Nothing asserts liveness: that every run ends, or parks with a named reason and an owner of the next step, within a bound. The incidents of the last month were all of that kind: empty resumed turns judged as stalls (`call-an-empty-resumed-turn-a-harness-fault`), refused sessions waiting in place (`agent-sessions-never-stall-the-loops`), hung test lanes (`stop-a-quiet-test-lane-on-an-idle-seat-and-dump-its-stacks`). Each got a fix after it cost hours on a host. And the world lives in `test/support`, so neither a product nor the orchestrator can run it.

## What Changes

- **`coding-loop/FR-2188`: the stand is library code.** `World`, `WorldCoder`, `ScriptedAgent` and `ReplayCli` move from `test/support` to `Lagrange.Loop.Stand.*` in `packages/lagrange_loop/lib`. The package's tests use them from there. `mix lagrange.stand run [SCENARIO...]` runs scenarios in a scratch directory and prints one line per scenario.
- **`coding-loop/FR-2189`: no run stalls in any scenario.** After each tick the stand checks every run: it is terminal, or it is parked with a named reason and the next step's owner (watch, person or orchestrator), or its last event is younger than the scenario's bound. Otherwise the check fails, naming the run, its state, its last event and the tick.
- **A catalog of edge-case faults** for the world, each a scenario:
  - a limit refusal;
  - an empty resumed turn;
  - an agent CLI that exits mid-turn;
  - a session that prints nothing;
  - a malformed closing note;
  - a red gate that turns green;
  - main moving mid-run;
  - two `unknown` reviews;
  - a disk under its floor;
  - a database restart;
  - a refused mirror push;
  - an ask nobody answers.

  The scripted runs of the catalog are in the package suite and cost nothing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2188`, `coding-loop/FR-2189` (added).

## Non-Goals

- Real model runs, scoring and tuning: `score-and-tune-the-loop-on-live-runs`.
- A new package. The stand drives the loop's own store and watch; a package boundary would export most of `lagrange_loop` (design, Options).
- Replacing the drills or the canary. They prove a host; the stand proves the code.

## Metric

- `stand_scenarios_ending_in_a_stall`: catalog scenarios whose liveness check fails on main.
  - Baseline: measured by the first run after the catalog lands. Expected above 0: the catalog includes the open incidents.
  - Target: 0 on main, held by the suite.
  - Guard: the package suite's wall time rises by at most 90 seconds.

## Impact

- `packages/lagrange_loop/test/support/world.ex`, `world_coder.ex`, `scripted_agent.ex`, `replay_cli.ex` move to `packages/lagrange_loop/lib/lagrange/loop/stand/`.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.stand.ex` (new).
- `packages/lagrange_loop/test/lagrange/loop/stand_liveness_test.exs` (new); `simulation_test.exs` and `topology_test.exs` take the new module names.
- Products: none has to change.
