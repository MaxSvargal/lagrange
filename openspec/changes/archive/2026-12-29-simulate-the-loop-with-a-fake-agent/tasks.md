## 1. The world in test support

- [x] 1.1 Move `world/3` and the tick helper from `packages/lagrange_loop/test/lagrange/loop/topology_test.exs` to `packages/lagrange_loop/test/support/world.ex` as `Lagrange.Loop.Test.World` by design D1, changing no line of behaviour. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/topology_test.exs`: the same tests pass with the same names. Oracle: the test count and names of `topology_test.exs` before and after are equal. {tokens: 25000}
  Verified: `topology_test.exs` 8 passed before and after, the same 8 test names.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/world.ex -- `World.holds!/5` that never flunks.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/topology_test.exs -- "a stub landing that pushes main without green fails the tick naming both shas" (no AssertionError raised).

## 2. The invariants

- [x] 2.1 Write `coding-loop/FR-307/S3` first in `packages/lagrange_loop/test/lagrange/loop/simulation_test.exs`: a watch stub that starts every startable change on each tick; red while `World.check!/2` does not exist. Then add `World.check!/2` with the live-loop and token checks by design D2 and call it after every tick in `World`. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/simulation_test.exs test/lagrange/loop/topology_test.exs`. {tokens: 30000}
  Fault-injection plan: make `check!/2` group loops by loop id instead of change; S3 passes when it must fail.
  Oracle: a world with two live loops of one change fails `check!/2`, one with two live loops of two changes passes.
  Verified: S3 red before `check!/2` (no AssertionError raised), then `simulation_test.exs` 3 passed and `topology_test.exs` 8 passed. The figures come from `Lagrange.Loop.Test.WorldCoder` (SCR-001).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/world.ex -- `World.check!/2` groups live loops by loop id instead of change.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/simulation_test.exs -- "checker: a watch that starts a live change again fails naming the change and both loops" and "checker: two live loops of one change fail, of two changes hold".
- [x] 2.2 Write `coding-loop/FR-307/S4` first in `simulation_test.exs`; red while `check!/2` counts neither parks nor prompt sizes. Then add the park and input-cap checks by design D2, with `ScriptedAgent` logging each prompt's size. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/simulation_test.exs`. {tokens: 30000}
  Fault-injection plan: count parks per run instead of per change; S4's park half passes when it must fail.
  Oracle: the prompt size is read from the bytes `ScriptedAgent` received, not from its scripted usage.
  Verified: both S4 tests red before the checks (no AssertionError raised), then `simulation_test.exs` 5 passed and `topology_test.exs` 8 passed. The size is `byte_size(request.prompt)` logged by `Lagrange.Loop.Test.WorldCoder` (SCR-001); the 224000 tokens come from the change folder's file list in the first prompt's handoff.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/world.ex -- `World.check!/2` groups parks by task run instead of change.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/simulation_test.exs -- "checker: a park storm fails naming the second park of the change" (the run fails on the prompt instead, no park finding).

## 3. The incidents already fixed

- [x] 3.1 Write `coding-loop/FR-307/S1` in the same file with the stale local base of design D4, the bound 2 × `session_tokens` and input cap 50000 tokens. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/simulation_test.exs`. {tokens: 30000}
  Fault-injection plan: make `Git.fork_point/2` return the base name (`coding-loop/FR-290` undone); S1 fails on its input cap, its token bound or a finding naming a generated file.
  Oracle: the bound is from the spec, not measured; the faulted run spends above it.
  Verified: `simulation_test.exs` 6 passed, `topology_test.exs` 8 passed. S1 first failed at tick 1 on the topology check "no clone holds a local commit on main": a plan landing was never pushed under `push: true`, now the draft change `push-a-plan-landing-to-the-mirror` (`coding-loop/FR-933`) on this branch. Under `push: true` the watch's `Land.follow` moves the local `main` onto the mirror's each tick, so S1's world does not push, as the storm's host did not; the loop clone's local `main` is then where landings go and the world skips that one ref in the topology check (SCR-002).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/git.ex -- `Git.fork_point/2` returns `"main"`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/simulation_test.exs -- "2026-11 plan storm: a plan over a stale local base converges within its bounds": the plan never converges in ten ticks (its plan check names the generated files); the scripted planner plays one step, so the token bound is not what fails.
- [x] 3.2 Write `coding-loop/FR-307/S2` in the same file with the bound `change_spend` × `session_tokens` plus one session. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/simulation_test.exs`. {tokens: 25000}
  Fault-injection plan: turn the stall guard off (`thrice` never set); S2 fails: the run ends neither stalled nor held (SCR-003).
  Oracle: the scripted coder's own usage log, not the loop's `turn` events, is summed.
  Verified: `simulation_test.exs` S2 green in commit 29014af2c: one loop, ended `stalled` on "one finding failed three times" after 183000 tokens, under 3 × 220000 with `change_spend: 2`, and no later tick started another.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `thrice = nil` in `Lagrange.Loop.Runner` (the stall guard off).
  Caught-by: packages/lagrange_loop/test/lagrange/loop/simulation_test.exs -- "2026-11 repeated failure: the same finding every turn stops within the change breaker" (the run ends neither stalled nor held).

## 4. Seeds and replay

- [x] 4.1 Write `coding-loop/FR-307/S5` first in `simulation_test.exs`; red while `World` takes no seed. Then add the fault schedule of design D5 with the fault kind `move_main`. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/simulation_test.exs`. {tokens: 35000}
  Fault-injection plan: seed with `:rand.seed(:exsss)` without the scenario's seed; the two seed-7 runs place different faults.
  Oracle: the schedule list returned by `World.schedule/2` for seed 7, compared across the two runs.
  Verified: S5 red before the schedule (`World.faults/0` undefined), then green: seeds 7, 7 and 8 over six ticks each hold every invariant, both seed-7 runs applied the same `[{tick, :move_main}]`, and a seed-8 run with `bound: 1` fails with a message starting `seed=8 `. Design D5's runs of seeds 1 to 5 are not added: each seeded world takes about 20 s at this host's load.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/world.ex -- `World.schedule` seeds `:rand.seed(:exsss)` without the scenario's seed.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/simulation_test.exs -- "seeded faults: one seed places the same faults at the same ticks" (schedules `[{3, :move_main}]` and `[{5, :move_main}]`; with one kind over six ticks the two draws agree by chance one time in six).
- [x] 4.2 Write the fixture `packages/lagrange_loop/test/fixtures/simulation/plan_storm.events.json` by design D6 and `coding-loop/FR-307/S6` in `simulation_test.exs`. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/simulation_test.exs`. {tokens: 35000}
  Fault-injection plan: undo `coding-loop/FR-290` as in 3.1; S6 fails on its token bound.
  Oracle: the fixture's own token total, above 40 × `session_tokens`, against the coder's reported total.
  Verified: `simulation_test.exs` S6 green: the fixture records 45 plan turns, 9540000 tokens (over 40 × 220000), each with a check of 1350 findings and a park, and 5 base moves; the world replays them (`World.replay/2`) and the coder reported under 2 × `session_tokens`. The fixture is written from the incident's numbers in the proposal (design D6, Risks): the host's loop store is not readable from this lane.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/git.ex -- `Git.fork_point/2` returns `"main"` (`coding-loop/FR-290` undone).
  Caught-by: packages/lagrange_loop/test/lagrange/loop/simulation_test.exs -- "2026-11 plan storm replayed: its recorded turns spend under two sessions": the plan never converges; the run stalls on its repeated finding before the token bound is reached.

## 5. Gates

- [x] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit` and `mix openspec.check`. Verify both green.
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
