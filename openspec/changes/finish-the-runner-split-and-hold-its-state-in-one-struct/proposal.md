## Why

The approved `split-the-runner-by-responsibility` was written when
`packages/lagrange_loop/lib/lagrange/loop/runner.ex` was about 2000
lines. On `main` at `526adf831` (2026-11-24) it is 3533, after 137
commits in the 30 days before. Its plan places the turn, the outcome,
the transition, the answer and the base, and leaves two grown sections
where they are, so `Runner` would still hold about 1370 lines:

- slot placement, twice: `place/6` and its waits
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:259` to `:343`)
  for a loop, and `take_slot/4` with `answer_slot_timeout/3`
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3302` to `:3354`)
  for an answer, about 140 lines;
- the check and its reuse: `red_unmoved?/2`, the person reds,
  `start_check/2`, `reused/3`, `recorded_red/1` and `run_check/2`
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1238` to `:1566`),
  about 330 lines.

The split also keeps the run's state as a bare map (its Non-Goals: "No
state struct"). That map is the runner's widest implicit interface and
the split spreads it over six modules:

- `go/5` builds it with 34 keys
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:378`), `answer/4`
  builds it with 21 (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3067`),
  14 of the first set missing from the second;
- 7 more keys are added on the way (`Map.put` or `Map.merge` at
  `packages/lagrange_loop/lib/lagrange/loop/runner.ex:553`, `:991`,
  `:1626`, `:2969`, `:3011`, `Map.update` at `:792`);
- 23 `Map.get(st, ...)` and 5 `st[:...]` reads paper over the keys one
  builder leaves out, and four calls pass a two-key map
  `%{loop: loop, root: root}` as the state
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:231`, `:309`,
  `:329`, `:3209`).

## What Changes

- `Lagrange.Loop.Runner.Slot` holds the slot a loop or an answer takes:
  placing, the waits, the timeout of each.
- `Lagrange.Loop.Runner.Check` holds the run's check: start, reuse of a
  recorded red, run, the unmoved red and the person reds.
- `Lagrange.Loop.Runner.State` is a struct with every key either builder
  or a later step sets, each with the default its `Map.get` reads today.
  `State.loop/...` builds it for a loop, `State.answer/...` for an answer,
  `State.event/2` for a record that has only the loop and the root.
- Every `Map.get(st, :key, default)` and `st[:key]` becomes `st.key`.

## Non-Goals

- No behaviour change, no renamed event, no new option. Not a line of a
  test changes.
- No change to what the split of `split-the-runner-by-responsibility`
  moves or to its call direction; this change runs after it.
- No behaviour or protocol over the state.

## Impact

- `lagrange_loop`: `runner.ex` and its split modules; new
  `lib/lagrange/loop/runner/slot.ex`, `check.ex` and `state.ex`. No test
  file changes.
