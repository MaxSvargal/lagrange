## Why

Each change's metadata already says what it depends on, how far it
reaches and where it stands. RESHER also keeps `docs/roadmap.md`, 435
hand-written lines with the same dependencies, radius, waves and the rules
for what may run side by side, plus a Python script that fills a coverage
table in it. On 2026-11-05 the two copies disagreed on the dependencies of
14 of 82 changes. A loop that starts changes by itself
(`start-a-loop-when-a-change-is-approved`) must read one of them, and the
other then drifts unseen.

## What Changes

- **`mix gatehouse.openspec.roadmap`** derives the roadmap from the
  metadata of every change on the tree: waves as layers of `depends_on`,
  each change's state (draft to plan, draft to approve, approved and
  waiting with the reason, archived), radius, `stream:` and `exclusive:`,
  and what may start now. `--json` serves tools, `--markdown` renders a
  page on demand. Nothing is committed.
- **Two metadata fields** carry the parallelism rules a roadmap writes in
  prose: `stream:` (work that must not run side by side) and
  `exclusive: true` (a change that runs alone), mapped by the dialect.
- **Milestones** replace a roadmap's milestone table: `.gatehouse.exs`
  names each milestone and what a person sees when it is reached, and a
  change carries `milestone:`. The roadmap prints what each milestone
  still waits on.
- **Findings the status check reports**: a cycle in `depends_on`, a
  dependency that names no change on the tree or in the archive, and an
  unknown `stream:` when the product lists its streams.

## Non-Goals

- A committed roadmap file, or checking a hand-written one against the
  metadata: the hand-written file goes.
- Milestones, coverage of a product's legacy system, or other product
  columns. A product renders those from the JSON with its own task.
- Priorities beyond waves and change ids.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1011` and `verification/FR-1012`.

## Impact

- `packages/gatehouse_openspec`: the roadmap task, the two fields in the
  metadata schema and the dialect, the status check's findings.

## Consumers

- RESHER: `docs/roadmap.md` becomes the derived view; its prose moves to
  where each part belongs (why a change exists to its proposal,
  cross-cutting requirements to specs or principles, the stream and
  register rules to `stream:` and `exclusive:`), and its coverage table
  to a RESHER mix task over the JSON, replacing `scripts/roadmap_coverage.py`.
  The 14 dependency differences are the owner's to settle first. Cost:
  one pass over 82 changes. Escape hatch: keep the file and ignore the
  task.
- axonn, Reelsberry. Cost: none; the task reads what their changes hold.
