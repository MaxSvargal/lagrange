## Why

A coder session spends its first rounds finding what the runner already
knows: the task's text, the files and tests its change's `contract.yaml`
names, the scenarios it cites. MEASURED by the earlier run of this lane
(brief of 2026-11-28) over the 40 newest coder transcripts under the
dev1 loop slots: 190 `sed -n` calls, 150 `grep -n`, 58 `git grep` and
97k characters of `cat tasks.md` before the first edit, 20 to 60 rounds
per session. This run could not re-read those transcripts (see
design.md, Evidence), so the numbers are the brief's.

Owner 2026-11-28 (translated): "Can we help the platform's agents and
raise their efficiency? More meta-programming? Make an optimistic
12-hour plan and stick to it."

`Lagrange.Loop.Runner.context/5` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2216`)
already holds the task (`Lagrange.Loop.Tasks.enrich/3`,
`packages/lagrange_loop/lib/lagrange/loop/tasks.ex:117`, its `paths` and
`apps`), the scenario brief
(`Lagrange.Loop.Handoff.brief/3`, `packages/lagrange_loop/lib/lagrange/loop/handoff.ex:66`)
and the earlier stall. With a skill configured the brief is empty and the
coder reads `tasks.md` itself.

## What Changes

- **A context pack per task** (`coding-loop/FR-1872`): the runner composes
  `Lagrange.Loop.Pack.build/3`: the task's text and the scenario lines it
  names (when a skill carries the task, so the prompt does not hold them
  twice), the task's last red, and each file and test the task or its
  contract names as a path with its line count, the line spans of the
  modules the task names, the lines of the functions it names, and the
  line of each scenario id in a test. A path that is not in the tree is
  listed as a new file.
- **Bounded by a setting** (`coding-loop/FR-1873`): `loop: [pack_bytes:]`
  (default 6000, `0` turns the pack off) cuts the pack at a line
  boundary and says how many lines it left out. The pack is in the first
  prompt and in each later task's prompt of a batch.

## Overlap with other changes

- `brief-a-lane-from-one-task` (draft) prints a task's slice through
  `mix gatehouse.brief --task`; this change composes inside the runner
  from files the runner already reads and does not call it.
- `lgagenttools-1128` (quiet tools, round cap, price-weighted spend) and
  `lgautonomy-1128` (steward rules) run in parallel; this change builds
  none of that and touches `prompt.ex` and `runner.ex` at one join and
  one field.

## Non-Goals

- Rewording or summarising an artifact. The pack prints the task's lines
  and spec sections as written.
- Changing what the skill tells a coder to read.

## Metric

- Rounds before the first edit, per coder session, over the first wave
  after the change lands: today 20 to 60 by the brief; expected to lose
  the orientation rounds of the named files (design.md, Evidence).
- Pack bytes over `tasks.md` plus spec bytes, per task, on the fixture.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1872` (a coder task gets its
  context pack) and `coding-loop/FR-1873` (the pack is bounded by
  `pack_bytes`).

## Impact

- New `packages/lagrange_loop/lib/lagrange/loop/pack.ex`.
- `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`: `first/1` and
  `next/1` join `ctx.pack`.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: `context/5`
  builds the pack.
- `packages/lagrange_loop/lib/lagrange/loop/config.ex`: `pack_bytes`.

## Consumers

- Lagrange: every coder session of the loop (`Lagrange.Loop.Runner`).
- RESHER: its loop runs the same runner; its tasks name paths and
  scenarios the same way.

Cost: one module of about 150 lines, one setting, one prompt join; up to `pack_bytes` (6000) bytes more in each coder prompt.
Escape hatch: `loop: [pack_bytes: 0]` gives the prompt of today.
