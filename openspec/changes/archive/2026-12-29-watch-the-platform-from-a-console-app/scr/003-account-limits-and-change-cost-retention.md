# SCR-003: no source reports account limits, and raw turn events expire before a change's cost is read

Status: accepted

Recommended: accept option (a); report each account's limit use as
state, and report each change's spent tokens with its state.

## Trigger

Signature: spec gap
Criterion: `monitoring-console/FR-003`, `FR-005/S1`, `FR-010/S2`; `observability/FR-022`
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

`monitoring-console/FR-005`: "each account's use against its limit when
the account reports one".

`monitoring-console/FR-003`: "its actual tokens (the sum of the turn
events that name it)", and the repository ratio "over its finished
changes".

## Why the loop cannot satisfy it

No source reports an account's limit use. The console reads it from the
subject `account.limit/<account>` (`{"used": share, "window": name}`)
and shows `not collected` until one arrives; nothing sends it.

Turn events live in raw batches, kept 7 days (`observability/FR-017`).
A change that ran longer ago reads 0 tokens spent, so the ratio of a
repository uses only its changes finished within the week, and the
Spend page's dollars per archived change miss older changes.

## Fault layer

Spec

## Proposed replacement

(a) `observability/FR-022` adds: "per account a loop host uses, one
state record `account.limit/<account>` with its used share of the
current limit window and the window's name", and "the
`openspec.change` value carries its estimate and its tokens and dollars
spent, summed from the loop's turn records". The console then reads a
change's actual cost from its state and falls back to turn events.

(b) Keep the turn events as the only source and extend raw retention of
event records to 90 days.

## Behavior change?

**YES**

The loop host reports one more subject kind and two more change fields.

## Blast radius

contained
Capabilities affected: observability, monitoring-console

## Downstream regeneration required

- [ ] specs/observability/spec.md, `FR-022`
- [ ] the loop's state reporter sends `account.limit` and the change's spent figures
- [x] the change's `estimate` (sum of its tasks' `{tokens: N}`) is reported (`packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex`)
- [x] console reads `account.limit` (`apps/lagrange_console/lib/lagrange_console/spend.ex`), tested with reported fixtures

## Alternatives considered

- Read the loop's own event store from the console: rejected, the
  console reads the platform only through the observability domain.

## Decision

Accepted, option (a).

By: person (orchestrator, standing permissions 12 and 13)
Date: 2026-11-19
Rationale: account limit use and each change's spend are reported as state (observability/FR-022 S5); task 3.4 implements them.
