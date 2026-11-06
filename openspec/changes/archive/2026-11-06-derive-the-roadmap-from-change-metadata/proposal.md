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
  each change's state (draft to plan, planned draft to approve, approved
  and waiting with the reason, archived), radius, `stream:` and
  `exclusive:`, and what may start now. "Planned draft" and "maintenance
  draft" are defined here, once, for every command that needs them. `--json` serves tools, `--markdown` renders a
  page on demand. Nothing is committed.
- **Metadata fields** a roadmap writes in prose today, mapped by the
  dialect: `stream:` (a group of related work), `exclusive: true` (a
  person's override: this change runs alone), `milestone:`, and the
  loop's `plan: ready` and `origin: agent`.
- **Milestones** replace a roadmap's milestone table: `openspec:
  [milestones:]` names each milestone and what a person sees when it is reached, and a
  change carries `milestone:`. The roadmap prints what each milestone
  still waits on.
- **Findings the status check reports**: a cycle in `depends_on`, a
  dependency that names no change on the tree or in the archive, and an
  unknown `stream:` when the product lists its streams in
  `openspec: [streams:]`.

## Non-Goals

- A committed roadmap file, or checking a hand-written one against the
  metadata: the hand-written file goes.
- Coverage of a product's legacy system, or other product columns. A
  product renders those from the JSON with its own task.
- Priorities beyond waves and change ids.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1011` and `verification/FR-1012`.

## Impact

- `packages/gatehouse_openspec`: the roadmap task, the `streams:` and
  `milestones:` keys in `Gatehouse.OpenSpec`'s `@defaults`, the status
  check's findings; `docs/agents/conventions.md`'s metadata block gains
  the five fields.

## Consumers

- RESHER: `docs/roadmap.md` becomes the derived view; its prose moves to
  where each part belongs (why a change exists to its proposal,
  cross-cutting requirements to specs or principles, the stream names to
  `stream:`, and the register rules to the contracts' shape locks of
  `infer-dependencies-from-contracts` or to `exclusive:`), and its coverage table
  to a RESHER mix task over the JSON, replacing `scripts/roadmap_coverage.py`.
  The 14 dependency differences are the owner's to settle first. Cost:
  one pass over 82 changes. Escape hatch: keep the file and ignore the
  task.
- axonn, Reelsberry. Cost: none; the task reads what their changes hold.
