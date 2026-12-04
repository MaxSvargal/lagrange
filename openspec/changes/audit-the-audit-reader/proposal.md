## Why

The audit log names everything an operator does, except reading it:
`packages/lagrange_admin_kit/lib/lagrange_admin_web/live/audit_live.ex:5`
says "reading it leaves no audit entry", and `ScreenGuard` skips its own
rows. An operator who reads the log across every tenant leaves no trace
(`audit-the-architecture` decision 1.7).

## What Changes

- Opening the audit log leaves one `read` entry, with no tenant, once per
  operator, page and hour, as `operators/FR-004` already records pages.
- Its page of one entry does the same.

## Decisions

- 2026-11-24, operator's brief: "draft, then implement" (Phase 1, item 5).
  The orchestrator applies that approval; it is not its own.

## Impact

- `packages/lagrange_admin_kit/lib/lagrange_admin_web/screen_guard.ex` and
  `audit_live.ex`; `operators/FR-020`, whose text exempted the log.

## Non-Goals

- Recording the list pages of other resources.
- Recording filters or which entries were shown.

## Assumptions

- The existing hourly rule is enough; a second read within the hour leaves
  one entry.

## Consumers

- `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/audit_live.ex`, the console's `/audit`.
  Cost: one row per operator and hour.
  Escape hatch: none; a product may not turn the trail off.
- Axonn and Reelsberry, whose operators read the same log.
  Cost: the same row.
  Escape hatch: as above.
