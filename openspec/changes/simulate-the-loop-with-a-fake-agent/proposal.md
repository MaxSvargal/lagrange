## Why

This week a plan storm spent about 10M tokens before a person noticed:
the plan check diffed against a stale local `main`, every plan
overflowed, each overflow parked, and the watch started another loop of
the same change. Today `mix lagrange.loop status` shows two or three
live loops for one change. Each incident was fixed by a guard in
`lagrange_loop`, and each guard was proven by a unit test of its own
module. No test drives the whole loop (watch ticks, loops, runs, parks,
answers) through an incident and checks the two numbers a person pays
for: how many tokens the incident spent and how many loops ran the same
change. The topology suite of `testing/FR-1189` already drives the watch
and its loops against a mirror with a scripted coder and stub units; it
checks where branches point, not spend or duplication.

This change is first in a sequence that makes the loop predictable.
Each change lands alone; `depends_on` names only code it builds on:

1. `simulate-the-loop-with-a-fake-agent` (this change)
2. `split-an-overflow-once-without-estimates`
3. `split-the-runner-by-responsibility`, after 2
4. `keep-one-live-loop-per-change`, after 1
5. `queue-answers-for-the-supervised-loop`, after 3 and 4
6. `pin-each-loops-inputs-at-its-start`, after 1 and 3
7. `cap-every-loop-turn-in-time-and-size`, after 2 and 4

Changes 4 to 7 add their incident to the suite as their first, red
test, and 4 to 6 add their fault kind to the seeded schedule. Its
scenarios S1, S2 and S6 hold the guards of `bound-every-loop-spend`, so
this change lands after that one.

## What Changes

- **The topology suite becomes the loop's simulation suite**
  (`coding-loop/FR-307`). After every tick it checks four invariants:
  - no change has more than one live loop;
  - the tokens the scripted coder reported since the scenario began
    stay under the scenario's bound;
  - a change parks at most the scenario's park bound (one by default);
  - no prompt the scripted coder receives exceeds the scenario's input
    cap.
- **Two scenarios for incidents already fixed** by
  `bound-every-loop-spend`: a plan storm over a local base that lags the
  start point, and the same failure repeated across runs. Both pass on
  landing; they hold the bound from then on.
- **A seeded fault schedule**: a seed places faults at ticks, the same
  seed places them the same way, and a failure prints its seed. This
  change brings the `move_main` fault.
- **The storm replayed**: one scenario's turns and base moves come from
  a fixture of the real storm's events.
- **A scenario per later incident** is the rule: a change that fixes a
  loop incident adds its scenario to the suite, named after the incident.

## Non-Goals

- New guards. This change adds no runtime behaviour.
- A model in the suite. The coder stays `Lagrange.Loop.Test.ScriptedAgent`.
- A new gate step. The suite runs in the package's tests, as today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-307`.

## Impact

- `lagrange_loop` tests only: `test/support/world.ex` (the world and its
  tick, moved from `test/lagrange/loop/topology_test.exs`), the new
  `test/lagrange/loop/simulation_test.exs`, and `topology_test.exs`, which
  calls the moved world.
- `test/support/scripted_agent.ex` logs each prompt's size; the fixture
  `test/fixtures/simulation/plan_storm.events.json` is new.
