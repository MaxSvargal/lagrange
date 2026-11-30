## Why

A train computes its rehearsal set (`coding-loop/FR-870` of
`keep-one-train-in-flight`) by compiling the merged tree and asking the
`loop.rehearsal` step which changes it rejects. In train38 and train39
(2026-11-26) that took 13.1 and 12.1 minutes and both times computed an
empty set: the merged diff touched no loop accounting file. The answer
"none" depends only on the changed paths: `Ops.LoopRehearsal.judge/2`
returns it before it looks at any change when no changed path is an
accounting file (`ops/lib/loop_rehearsal.ex:78`, the list at
`ops/lib/loop_rehearsal.ex:23`). The compile in front of it is pure cost.

Lane trainspeed-1126 (2026-11-26, report `~/orch/trainspeed-1126.md`)
already does this in the bridge: its `rehset_shortcut` reads the
`@lib`, `@loop` and `@accounting` lines out of the train's
`ops/lib/loop_rehearsal.ex` as text and writes the empty set in 0 s
(sandbox test t1), and its unfiled draft
`check-the-next-train-on-the-gate-host-while-one-flies` (FR-a, design
D1) carries it to the lander through a function `judges?/2` exported by
`Ops.LoopRehearsal`. This change does not restate that draft; it is the
one part the draft leaves open. A function the lander calls runs the
rule compiled into the lander's own build (main's), not the rule of the
train's tree, and calling it on the train's tree needs that tree
compiled, the 13 minutes this saves. So the rule moves to a data file
both sides read from the tree under judgment. When the trainspeed draft
is filed, its FR-a takes `coding-loop/FR-952` as the way its shortcut
reads the rule, or this change folds into it.

## What Changes

- **An empty set is answered from the diff (`coding-loop/FR-952`).**
  Before it compiles anything, the train lists the paths of its merged
  diff against the base and matches them against the accounting paths of
  the `loop.rehearsal` step. No match: the set is empty, recorded with
  the reason `the diff touches no loop accounting file`, in seconds and
  with no build. A match: the set is computed as today.
- **One list of accounting paths.** The paths come from the step's own
  declaration, readable without compiling the project (a data file that
  `Ops.LoopRehearsal` also reads), so the shortcut and the step cannot
  disagree.

## Non-Goals

- Running the set beside the cheap checks, on the gate host, or with a
  shortcut in the bridge script: lane trainspeed-1126 (FR-a, FR-b of its
  draft). The cheap checks first on the merged tree:
  `check-a-trains-merged-tree-before-its-slow-steps` (`coding-loop/FR-896`).
- Which changes a non-empty set names (`coding-loop/FR-656`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `coding-loop/FR-952` (added); it refines how
  `coding-loop/FR-870` reaches an empty set.

## Impact

- ops: `Ops.LoopRehearsal` reads its accounting paths from a data file.
- gatehouse_openspec: `Gatehouse.OpenSpec.Land.Train` runs the path match
  before the `rehearsal_set` command.

## Metric

MEASURED baseline: 787 s (train38) and 726 s (train39) to compute an
empty set. Target: at most 10 s for an empty set, measured from the
train's `REHSET` to `REHSET-OK` event lines; saves about 13 min per
train whose lanes touch no loop accounting file (both measured trains),
on the bridge as it runs today. Once the set runs beside the cheap check
(trainspeed-1126 FR-a) the wall time is hidden, and this keeps the
saving of the set's compile (787 s under `+S 2` beside the check) and a
correct empty answer on a train that edits the rule itself.
Proven by task 3.1 on three trains; falsified if an empty set takes
more than 30 s or compiles any file.
