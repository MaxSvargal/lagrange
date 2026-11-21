## Why

Lanes write new requirement ids by counting on from the highest id they
can see, and two lanes cut from the same base count to the same number.
`mix gatehouse.openspec.id_next` reserves ids per branch and on the shared
remote (`verification/FR-1105`, `verification/FR-1158`), but the text an
author drafts from never sends them there:

- The `specs` instruction of the `lagrange` schema and the
  `openspec-propose` skill say nothing about where an id comes from. Only
  `lagrange-lane-protocol` names `id_next`, and a session drafting outside
  a lane never loads it.
- On 2026-11-20 the orchestrator moved `coding-loop/FR-611` to `FR-616`
  of a lane's change to `FR-640` to `FR-645` with a hand-written `perl`
  substitution over the files it listed, because the base had taken them.
  `Gatehouse.OpenSpec.Renumber` does exactly this, but only inside
  `mix gatehouse.handback`'s trial merge, not on demand, and it takes ids
  with `IdNext.next/4`, which reserves nothing
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/renumber.ex:39`), so a second lane can take
  the same replacement.

## What Changes

- **Drafting takes ids from `id_next`** (`verification/FR-1381`). The
  `specs` instruction of the `lagrange` schema and the `openspec-propose`
  skill tell the author to run `mix gatehouse.openspec.id_next CAPABILITY
  [--count N]` before writing a requirement heading, and `--claim ID` for an
  id already written by hand.
- **`mix gatehouse.openspec.renumber CHANGE`** (`verification/FR-1382`).
  It moves every id CHANGE adds that another change or a spec also holds
  to ids it reserves through `IdNext.reserve/4`, in every file of the
  change and every file the branch added or changed since its merge base
  with the base branch, tests included. All ids are reserved before any
  file is written. A change past `draft` is refused, nothing written.

## Non-Goals

- Renumbering an approved or in-progress change:
  `renumber-approved-ids-through-a-proposed-contract` owns that path, and
  this task refuses such a change naming it.
- Changing who renumbers in a collision (`Ids.collisions/1`) or the
  hand-back's own renumbering (`verification/FR-1031`), beyond sharing its
  code.
- A commit. The task writes files; the author commits them with the task.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1381` and `verification/FR-1382`.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.Renumber` gains `change/3`; a
  new `mix gatehouse.openspec.renumber`; the `lagrange` schema's `specs`
  instruction; `usage-rules/skills/openspec-propose/SKILL.md`; the
  orchestrator's `references/tools.md` row.
- Products using the `lagrange` schema (Axonn, Reelsberry, RESHER) get the
  instruction text and the task.

## Metric

Hand renumberings in lanes: one on 2026-11-20 (the `perl` substitution
above); 0 after task 2.1, falsified by a lane commit that renumbers ids
without the task's "is now" lines.
