## Context

`Lagrange.Engine.Cancellation` stops a run by attempting the `:cancel`
transition and classifying a refusal, so two cancellers race safely.
`Lagrange.Engine.Directives` takes a run's pending sentences with
`FOR UPDATE SKIP LOCKED` inside the dispatch's transaction. Both are
covered by tests in `packages/lagrange_engine/test/lagrange/engine/`
(`cancellation_test.exs`, `directive_exactly_once_test.exs`,
`run_directive_row_test.exs`) whose `subject:` tags name no living id.

## Goals / Non-Goals

Goals: state the observable rules, and link each scenario to a test.
Non-goals: change behaviour; restate what the resource DSL declares
(states, causes, attributes).

## Decisions

### D1. Four requirements, split by who observes them

The person who pressed Stop (FR-564), a second caller (FR-565), the
platform acting for a tenant, thread or parent (FR-566), and the person
whose sentence is in flight (FR-567). Rejected: one requirement per
module, since a reader asks what happens, not where.

### D2. The lock is the rule, the property test its proof

FR-567 states exactly-once and the transaction it needs, not
`SKIP LOCKED`; the existing property test drives concurrent boundaries.

## Risks / Trade-offs

- A scenario with no test today (FR-566/S3, FR-567/S3) may expose a gap.
  Mitigation: the task writes the test first and an SCR follows if the
  code disagrees.

## Migration Plan

None.

## Open Questions

None.
