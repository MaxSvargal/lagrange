## Why

Principle X leaves some decisions to the person: approving what the
orchestrator may not, answering an SCR, editing a protected path, acting
outside the repository, owning a cited capability, meeting a debt date.
Today these live in chat messages and hand lists. On 2026-11-05 the
orchestrator's list named two critical drafts already approved on `main`,
and missed a draft (`close-the-push-guard-and-worktree-gaps`) that the
approve escalation refuses. A list kept by hand drifts the day it is
written; the person then decides from a stale queue, or does not see an
item at all.

## What Changes

- `mix gatehouse.openspec.person [--json] [--within DAYS]` in
  `gatehouse_openspec` lists the open person items computed from the
  repository: drafts the orchestrator may not approve
  (`Gatehouse.OpenSpec.Escalation`), SCRs without a decision line,
  unticked attended tasks, patches waiting for a protected path,
  namespaces cited with no requirements (`Gatehouse.OpenSpec.CitedIds`),
  and debt rows ending within the window.
- Every item has one stable id (a hash of its type and anchor), a type
  (`approve`, `scr`, `protected-edit`, `external-action`, `ownership`,
  `deadline`), its anchor, the reason, the anchor's `Recommended:` line,
  one command, and a due date when the anchor has one.
- An SCR or patch with `Covers:` lines answers several items as one.
- The anchors missing on `main` are written: `Recommended:` lines in the
  open SCRs and patches, notes under the attended tasks, eight new SCRs,
  one combined settings patch, and the draft
  `split-the-gates-out-of-the-testing-capability`.

## Non-Goals

- Editing `Gatehouse.OpenSpec.Escalation` or the approve task: another
  change is reworking them; this one only calls `reasons/3`.
- Writing a decision for the person, or applying a patch to a protected
  path.
- The loop inbox reading the JSON: noted in design D6 for the inbox's own
  change.
- Paying down debt rows: another change drafts that.

## Capabilities

- `verification`: adds `verification/FR-1061` to `verification/FR-1064`.

## Impact

- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.PersonQueue` and
  the Mix task, with their tests.
- `openspec/changes/*/scr/`, `patches/` and `tasks.md` notes of open
  changes; no protected path is edited.

## Consumers

The orchestrator (presenting the queue), the person (deciding from it),
and later the loop inbox of `drive-a-loop-from-a-chat-within-limits`.
