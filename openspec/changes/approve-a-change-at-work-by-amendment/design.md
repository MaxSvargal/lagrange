## Context

A lane that ticks a task while its contract waits in `proposed/` leaves
a change that was done without an approved contract. The approval route
for a change at work is `--reapprove` (`remove-the-places-agents-get-
stuck`, `verification/FR-1103`); nothing makes a lane use it before it
ticks.

## Goals / Non-Goals

**Goals:** fail `mix openspec.check` for a ticked task over a missing
`contract.yaml`, and say how to clear it.

**Non-Goals:** a second approval route, or relaxing any approval rule.

## Decisions

### D1. The check reads the tree, not the diff

A ticked task over a missing `contract.yaml` is a fact of the tree, so
`Gatehouse.OpenSpec.TickedWithoutContract` reads the tree like its
neighbours, and a lane that ticks early fails `mix openspec.check`. Only
`skip_specs: true` changes are exempt, because they state no behavior and
carry no contract. There is no baseline: the changes the check names today
are cleared by approving them.

### D2. The remedy names the route

When a proposed contract waits, the finding names the approve task that
moves it, with `--reapprove` when the change's status is `in-progress`.
With none waiting it says to write one and have a person approve it.

## Risks / Trade-offs

- The check fails on every change in that state at once. That is the
  point; the fix is one approval per change.
- `verification/spec.md` is near its bytes row; the requirement adds
  about 1,500 bytes. The archive raises the row with a reason, or the
  `bring-the-other-specs-under-their-bytes-ceilings` draft moves
  requirements out first.
