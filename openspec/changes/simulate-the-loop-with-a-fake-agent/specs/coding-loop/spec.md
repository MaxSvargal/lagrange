## ADDED Requirements

### Requirement: `coding-loop/FR-307` - a simulation of the loop bounds each incident's spend, parks, prompts and live loops

The loop's tests SHALL drive the watch, its loops and their runs with a
scripted coder through one scenario per loop incident. After every
watch tick a scenario SHALL fail when:
- a change has more than one live loop;
- the tokens the scripted coder reported since the scenario began
  exceed the scenario's stated bound;
- a change's runs parked more often than the scenario's park bound
  (one, unless the scenario states another);
- a prompt the scripted coder received is larger than the scenario's
  input cap.

A scenario MAY take a seed that places faults from a list of kinds at
ticks drawn from the seed; a failing seeded scenario SHALL print its
seed, and the same seed SHALL place the same faults at the same ticks.
A scenario MAY take its turns and world moves from a fixture of a
recorded incident's events.

#### Scenario: a plan storm over a stale local base {#coding-loop/FR-307/S1}
- **GIVEN** an approved change C without a plan under `plan_approval: :auto`, a loop clone whose local `main` lags the mirror's `green` by a commit that adds 1350 files, and a scripted planner whose plan is valid
- **WHEN** the watch ticks ten times
- **THEN** C has at most one live loop after every tick, its plan converges, no plan finding names a file of that commit, no prompt exceeds the scenario's input cap, and the coder reported fewer than 2 × `session_tokens` tokens

#### Scenario: the same failure repeated {#coding-loop/FR-307/S2}
- **GIVEN** change C whose task 1.1 fails the same check finding in every turn
- **WHEN** the watch ticks twenty times
- **THEN** C has at most one live loop after every tick, C is stopped by its stall or held by its spend breaker and no later tick starts another loop of it, and the coder reported at most `change_spend` × `session_tokens` plus one session's tokens

#### Scenario: the checker catches a second live loop {#coding-loop/FR-307/S3}
- **GIVEN** a scenario whose watch is replaced by one that starts every startable change on each tick, whether or not it is live
- **WHEN** the watch ticks twice
- **THEN** the scenario fails naming C and both loops

#### Scenario: the checker catches a park storm and an oversized prompt {#coding-loop/FR-307/S4}
- **GIVEN** a scenario with park bound 1 and input cap 50000 tokens, whose scripted coder parks task 1.1 on every turn and receives one prompt of 224000 tokens
- **WHEN** the watch ticks three times
- **THEN** the scenario fails naming C's second park, and a second run of it with the parks removed fails naming the prompt's size

#### Scenario: a seeded fault schedule {#coding-loop/FR-307/S5}
- **GIVEN** the world of S1 with a converging plan, the fault kinds the world supports, and seed 7
- **WHEN** the scenario runs twice with seed 7 and once with seed 8
- **THEN** both runs with seed 7 place the same faults at the same ticks, each run holds every invariant after every tick, and a run made to fail prints its seed

#### Scenario: the storm replayed from its events {#coding-loop/FR-307/S6}
- **GIVEN** a fixture of the plan storm's events (kinds, order, changes, token figures and finding counts, texts and paths replaced) and a world whose scripted turns and base moves are generated from it
- **WHEN** the watch ticks until the fixture is spent or twenty ticks pass
- **THEN** every invariant holds after every tick, and the coder reported fewer than 2 × `session_tokens` tokens where the fixture records more than 40 × `session_tokens`
