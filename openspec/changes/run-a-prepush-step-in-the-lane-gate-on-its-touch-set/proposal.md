## Why

A product can keep a step in `prepush` only, for a good reason, and still
lose an hour of train time to it. RESHER keeps `resher.ui.reachability`
out of its `precommit` alias on purpose: between two tasks of one change
an action exists before its screen, so the step is normally red at a task
commit (RESHER change 149, task 5.3, and its alias test). The lane gate on
the check host runs the product's `mix precommit` and nothing else
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1076`),
so no lane ever runs that step before it is queued. Two RESHER branches
went red in the train on that step alone (design, Evidence): `lane/08b-1125`
with 36 violations and `land/rswave2-1126` with 139.

The gatehouse has no way to say "this prepush step also runs when a whole
lane is judged". A keyword `gates:` lists built-in steps per gate
(`packages/gatehouse/lib/gatehouse/gates.ex:749`), but a product with a
gate module, as RESHER has, gets exactly what the module returns
(`packages/gatehouse/lib/gatehouse/gates.ex:758`), and listing a step under
`precommit` puts it in every task commit too, which is what the product
ruled out. The known settings keys (`packages/gatehouse/lib/gatehouse/config.ex:13`)
hold nothing for it. The lane gate's `step:NAME` form
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:117`)
runs a gatehouse step by hand, as a heavy run, and only when an agent
remembers to ask for it.

## What Changes

- **A product setting `lane_steps:`** in `.gatehouse.exs` names prepush
  steps that also run when a lane is judged as a whole (`gates/FR-089`).
  Each entry names the step exactly as the product's prepush runs it and
  the paths it reads (`touch:`). A new task `mix gatehouse.lane.steps`
  runs each entry whose `touch:` globs match a path the lane changed since
  its merge base with the base, and reports the others `unaffected`. It
  refuses an entry that is not, verbatim, a step of the product's
  prepush, so the lane runs the same check the train runs, never a looser
  one.
- **The lane gate runs it**: `lagrange-lane-gate REPO precommit` runs
  `mix gatehouse.lane.steps` after a green `mix precommit`, under the
  same wall time and seat. The per-commit hook and `mix gatehouse.run
  precommit` do not run it, so a task commit between an action and its
  screen stays green as the product wants.
- **The cost of prepush-only reds is measured** (`gates/FR-090`): each red
  prepush whose red steps are all outside `precommit` records an event
  with the step names and the minutes since the branch was queued, and
  `mix gatehouse.lane.steps --report` prints their count and minutes per
  week.
- **The lane gate also runs the train's cheap stage, from the one list**
  (`gates/FR-094`, extended 2026-11-26 after the owner approved the
  proposal "the lane gate runs the train's cheap stage"; translated: "Yes,
  apply them all"). `mix gatehouse.lane.steps` first runs every entry of
  the product's `cheap:` list in `.gatehouse.exs`, the list the train
  reads on its merged tree (`coding-loop/FR-896`) and `mix
  gatehouse.handback --cheap` reads (`gates/FR-082`), on the merge of the
  lane with the base, then the `lane_steps:` entries. No second list is
  kept: the lane gate and the train read the same key, and an entry is
  refused when it is not a step of the product's prepush (as for
  `lane_steps:`). Train reds of the last two days on steps outside the
  lane precommit (sobelow `Misc.BinToTerm` in train57, the archived
  change 173 staging contract and the 192 gate test inventory in
  rstrain21, 139 reachability rows in rstrain18) become lane gate reds
  when the product lists those steps.

## Non-Goals

- Moving any step out of `prepush`, skipping it, or narrowing its
  arguments: the train still runs every prepush step.
- Changing a ceiling, a step's findings or a product's rows.
- Filtering a whole-program step's findings down to the lane's files: a
  step whose inputs are touched runs whole, and its red is the lane's red
  because main passed the same step in its last train.
- Editing a product's `.gatehouse.exs`: RESHER lists that file as read
  only, so its adoption is a person's edit (Consumers).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: ADDED `gates/FR-089` (a prepush step also runs in the lane
  gate on its touch set) and `gates/FR-090` (prepush-only reds are
  counted with their queue minutes) and `gates/FR-094` (the lane gate
  runs the product's `cheap:` list, the list the train reads).

## Impact

- `gatehouse`: `Gatehouse.Config` (the `lane_steps` key, and the
  `cheap:` key of `coding-loop/FR-455` read from the same place),
  a new `Gatehouse.LaneSteps` module and the task
  `mix gatehouse.lane.steps`, the event `prepush_only_red` in
  `Gatehouse.Events`, `usage-rules.md`.
- `lagrange_host`: the `precommit` branch of `lagrange-lane-gate` and its
  test.
- Tests: `packages/gatehouse/test/gatehouse/lane_steps_test.exs`,
  `packages/gatehouse/test/gatehouse/lane_steps_cheap_test.exs` and
  `packages/gatehouse/test/gatehouse/lane_steps_report_test.exs` (new),
  the lane gate script test of `lagrange_host`.

The apps touched are `gatehouse` and `lagrange_host`; the module is
`LaneSteps`.

## Consumers

- RESHER: its prepush alias in `mix.exs` lists `resher.ui.reachability`
  right after `resher.ceilings`, and `resher.coverage --check` near its
  end; a person adds `lane_steps: [{"resher.ui.reachability", touch:
  [...]}]` to RESHER's `.gatehouse.exs` (a read-only path there), and the
  two train reds of the Evidence would have been lane gate reds.
- Lagrange itself: `ops/lib/gates.ex` keeps its own lists; it can name
  a prepush step such as `sobelow` on the packages it scans, with no
  change to its precommit list.
- A product generated after this change: gets an empty `lane_steps: []`
  in its template, so the key is visible.

Cost: one settings key, one module, one mix task, one line in the lane
gate script, one event kind.
Escape hatch: an empty or absent `lane_steps:` changes nothing; the lane
gate then runs `mix precommit` alone, as today.

## Metric

- `prepush_only_red` events per week (`gates/FR-090`). Baseline: 2 RESHER
  reds and 58 queue minutes in about 10 hours (design.md, Evidence), and
  55 `RED`, `BISECT` and `HELD-RED` events in the train bridge's log from
  2026-11-24T15:33Z to 2026-11-26T14:20Z. Target: no `prepush_only_red` on
  a step listed in `cheap:` or `lane_steps:` over two weeks, falsified by
  one such event.

## Open Questions

- Should the lane gate run the `cheap:` list on the lane's merge with the
  base, or on the lane's head? Options: (a) the merge, as the train and
  `gates/FR-082` do; (b) the head. Recommendation: (a), a red that only
  the merge shows (an id or citation collision) is the common train red.
- Should Lagrange's `cheap:` list name `sobelow`? Options: (a) yes, scanning
  the packages the lane changed (its time is not measured yet, task 3.2); (b) leave it to the
  prepush. Recommendation: (a), train57 went red on it alone after the
  lanes were green.
