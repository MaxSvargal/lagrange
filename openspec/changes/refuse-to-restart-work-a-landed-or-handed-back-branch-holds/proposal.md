## Why

The owner, 2026-12-12 (translated): "How do we prevent re-fixing again and again what was already fixed, when the
orchestrator just forgot?"

`mix gatehouse.lane.new` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:59`) and the loop's preflight
(`packages/lagrange_loop/lib/lagrange/loop/preflight.ex:57`) read no branch but their own before they start work.

## Evidence

Incident 2026-12-12: 14 loop-fix lanes handed back on 2026-12-11 sat about 24 h unlanded in train `lgtrain5` and
landing train `lgland6`. The orchestrator's context was compacted meanwhile, and it briefed new lanes for problems
those unlanded branches had already fixed. Nothing in the platform said that a branch held the work:

- `mix gatehouse.lane.new NAME --change CHANGE` claims the change (`coding-loop/FR-241`) and reads no other branch.
- `mix lagrange.loop run CHANGE` starts a loop on the change's open tasks and reads no hand-back branch.
- `mix lagrange.loop status` and the inbox list no hand-back branch, so an unlanded one is invisible once the
  orchestrator forgets it.
- The code of `land-each-ready-branch-the-moment-it-merges` landed on `main` on 2026-12-11 (`aa10e757b7`) with every
  task of the change open, and a new lane was briefed on it on 2026-12-12.

## What Changes

- **Work a branch already holds is not started again (`coding-loop/FR-10011`).** `mix gatehouse.lane.new --change CHANGE`
  and `mix lagrange.loop run CHANGE` refuse, naming the branch or the commit and the command that lands it, when an
  unlanded hand-back branch carries the change, or a code commit on `main` carries a task of it that `main` leaves
  open. A hand-back is a `lane/*` branch of `origin` whose head `origin/main` does not hold; a commit carries the
  change by its `Change:` trailer (`Gatehouse.OpenSpec.TaskCommit`).
- **Every unlanded hand-back is listed and an old one alerts (`coding-loop/FR-10012`).** `mix lagrange.loop status`
  lists each hand-back not on `main` with its age and the changes it carries; at each tick the watch keeps one
  `handback:BRANCH` alert item for each one older than 30 min, and closes it once the branch is on `main` or gone.
- **The orchestrator lands before it re-briefs (`coding-loop/FR-10013`).** The `lagrange-orchestrator` skill says:
  before any new fix lane, list the unlanded hand-backs and the landed commits for the symptom (`git log --grep`,
  the change's task records) and land instead of re-briefing.

Not in this change: a person's own branch outside `lane/*`, and a hand-back on another remote than `origin`.

## Capabilities

- `coding-loop`: `coding-loop/FR-10011`, `coding-loop/FR-10012`, `coding-loop/FR-10013` (added).

## Impact

- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.Carried` (new), `Gatehouse.OpenSpec.LaneNew` (`mix gatehouse.lane.new`),
  the orchestrator skill.
- `packages/lagrange_loop`: `Lagrange.Loop.Handbacks` (new), `Lagrange.Loop.Preflight` (`mix lagrange.loop run` and the
  loops the watch starts), `Lagrange.Loop.Status`, `Lagrange.Loop.Watch`.
