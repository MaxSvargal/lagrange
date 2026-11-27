## Why

Packages call Ash with `authorize?: false` 858 times by AST, and nothing
counts them (`docs/agents/measurements.md`, `audit-the-architecture` D2).
One is at `packages/lagrange_admin_kit/lib/lagrange_admin_web/screen_guard.ex:73`.
The number can grow a call at a time, and each new one is a place where one
tenant's data may be read for another.

## What Changes

- `ops/baselines/unauthorized_calls.ceiling` holds one row per package: its
  count, which only falls.
- A source rule fails a package over its row and prints the lines that are
  new, so the fix is a policy or an actor.

## Decisions

- 2026-11-24, operator's brief: "draft, then implement" (Phase 1, item 3).
  The orchestrator applies that approval; it is not its own.
- 2026-11-24, orchestrator: the count is by AST, so a doc or a comment that
  says the words does not count, and `Keyword.put(_, :authorize?, false)`
  and `authorize?(false)` do. A package may lower its row in the same diff;
  nothing raises one without a person (`verification/FR-1277`).

## Impact

- The gate tooling app `lagrange_ops`: `ops/lib/gates/source_rules/`, the
  rule's test and the ceiling. No package's code changes.

## Non-Goals

- Removing any call, and judging whether one is right.
- A ceiling on `actor: nil` or on raw `Repo` calls.

## Assumptions

- The counts are those of 5c71a6149.
