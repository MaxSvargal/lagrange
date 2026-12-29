## Context

`test/lagrange/loop/topology_test.exs` (`testing/FR-1189`, from
`stabilize-the-loop-and-main-gate`) builds a world: a bare mirror, a
loop clone, a person's clone, a `systemd-run` and `systemctl` stub
(`Lagrange.Loop.Test.ServiceManagerStub`), and a scripted coder
(`Lagrange.Loop.Test.ScriptedAgent`) whose steps report per-call usage.
It ticks the watch and checks branch invariants after each tick. Its
`world/3` helper is private to that file.

`bound-every-loop-spend` (`coding-loop/FR-281`..`FR-290`) fixed the
storm's causes: the fork point instead of the base name, one plan run
per change text, the change spend breaker, the same-ask alert.

## Goals / Non-Goals

**Goals:** one place where an incident is replayed end to end, with four
invariants checked after every tick (live loops per change, tokens
spent, parks per change, prompt size), faults placed by a seed, and one
scenario driven by a recorded incident.

**Non-Goals:** replacing the per-module tests; a container variant (the
nightly proof of `testing/FR-1189` already runs the suite in one).

## Decisions

### D1. Extend the topology suite, do not start a second one

`world/3` and the tick loop move from `topology_test.exs` to
`test/support/world.ex` (`Lagrange.Loop.Test.World`), unchanged. The
topology tests call it as before. `simulation_test.exs` uses the same
world. Alternative: a new harness around `Runner` alone. Rejected: the
storm and the duplicates came from the watch starting loops, which a
runner-only harness never runs.

### D2. Four invariants, checked by one function

`World.check!/2` runs after each tick and fails, naming the change and
the figure, when:
1. two or more `Loop` rows with no end share a change;
2. the `input`, `cache_creation` and `output` the world's coder log
   holds since the scenario began sum over the scenario's `bound:`;
3. a change's parks since the scenario began, its `verdict` and
   `harness_fault` events counted once per task run, outnumber its
   `parks:` (default 1);
4. a prompt the world's coder received is larger than `input_cap:`
   tokens, counted as its bytes divided by 4. The world's coder is
   `Lagrange.Loop.Test.WorldCoder`
   (`packages/lagrange_loop/test/support/world_coder.ex`): it plays
   `ScriptedAgent` and logs each prompt's byte size beside the tokens the
   turn's calls reported, each call counted once.

The topology tests get all four, with `:infinity` bounds until a
scenario states one. The token and prompt figures are the coder's own
log, not the loop's `turn` events, so a loop that forgets to record a
turn cannot hide its spend.

### D3. A scenario names its incident

Each scenario is a `test` whose name starts with the incident's date and
short name, and whose body is the world's options, the script and the
bounds. A later change's first task adds its scenario there, red.

### D4. The stale base

The world's loop clone gets a local `main` held one commit behind the
mirror's `green`, with that commit adding generated files, and the
world runs without `push: true`, as the host did on the day of the storm.
In a world that does not push, the topology check "no clone holds a
local commit on main" skips the loop clone's own `main`, where its
landings go.

### D5. A seeded fault schedule

`World` takes `seed:` and `faults: [kind]`. `World.schedule/2` seeds
`:rand` with `{:exsss, seed}` and draws, for each kind, one tick in the
scenario's range; the tick loop applies the faults of a tick before the
watch runs. On a failed `check!/2` the message starts with `seed=N`.
This change registers `move_main` (push a commit to the mirror's
`green`). Each later change of the sequence registers the fault kind its
fix survives, in its first task:
- `duplicate_tick` (`keep-one-live-loop-per-change`);
- `kill_unit` (`queue-answers-for-the-supervised-loop`);
- `truncate_build` (`pin-each-loops-inputs-at-its-start`).

The suite runs seeds 1 to 5 in the package's tests. FoundationDB's
simulation is the pattern: a deterministic world, faults from a seed,
invariants after each step.

### D6. One incident replayed from its events

`test/fixtures/simulation/plan_storm.events.json` holds the storm's
event sequence, taken from the loop store's `events` on the host with
`mix lagrange.loop log` and reduced to kind, order, change, task, token
figures and finding counts; texts and paths are replaced. `World` turns
it into a script: each `turn` event becomes a scripted step with its
token figures, and each base move a commit on the mirror. The scenario
holds the invariants against a recording that spent more than forty
sessions. Alternative: hand-model the storm only (S1). Kept as well,
since S1 is readable; the replay checks the shape the hand model may
miss.

## Reuse record

- `Lagrange.Loop.Test.ScriptedAgent`: adopted as the fake agent; it
  already logs each turn's calls and usage, and gains the prompt size.
- `Lagrange.Loop.Test.ServiceManagerStub`: adopted for units.
- `Lagrange.Loop.Test.ReplayCli` (`coding-loop/FR-142`): not adopted;
  it replays model streams through the CLI adapter, while D6 replays
  loop events, which drive the scripted coder.
- `topology_test.exs` `world/3`: adopted, moved to `test/support`.
- `Lagrange.Loop.Case` (`test/support/loop_case.ex`): adopted for the
  repository fixtures and the sandboxed store.
- `mix lagrange.loop log`: adopted to export the storm's events.

## Risks / Trade-offs

- [The suite gets slower] → each scenario ticks at most twenty times
  with scripted turns, and five seeds; the topology tests already run in
  seconds each.
- [A bound set too loose hides a regression] → each bound is stated in
  the scenario as a multiple of `session_tokens` from the spec, not
  measured from a passing run.
- [The storm's export is not reachable from a lane] → the fixture may be
  written from the incident's numbers in this change's proposal; its
  shape, not its byte history, is what the scenario checks.

## Migration Plan

Tests only. Nothing to migrate.
