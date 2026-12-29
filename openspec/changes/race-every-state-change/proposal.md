## Why

A caller that loaded a row before it moved can still write its own state
over the new one. An operator closes a store; another operator's page,
opened a moment earlier, suspends it; the store ends suspended and its
closing is undone. `Lagrange.Resource.Changes.RequireState` prevents this
where an action uses it, and half of the platform's state changes do not
(`packages/lagrange_kernel/lib/lagrange/tenancy/tenant.ex`; design,
`## Evidence`).

The tests do not say so. The race kit derives a race only from a guard that
is already there (`testing/FR-038`), so an action that never had a guard, or
lost it, has no test to fail.

## What Changes

- The race kit takes an application and derives a race for each state change
  of every state machine in it, guarded or not (`testing/FR-12200`). A new
  action is raced with no edit of the test, and a dropped guard fails.
- A state change the kit cannot race is left out by name with a reason; one
  that is neither raced nor left out fails the suite (`testing/FR-12201`).
- Each platform state change is decided by the row's state when it is
  written (`platform/FR-378`). The 19 actions that check only the loaded copy
  get the guard, `Tenant` first. Three that choose their target from the
  loaded copy read the row under a lock.
- Each of the five packages with a state machine runs the kit in one test
  file.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-isolation`: adds `testing/FR-12200` and `testing/FR-12201`.
- `platform`: adds `platform/FR-378`.

## Non-Goals

- A guard the compiler demands. `Lagrange.Resource.Verifiers.StateGuard`
  (`agents/FR-262`) keeps accepting a transition with no guard, so no
  product stops building on an upgrade.
- The `resource:` form of the kit. It keeps deriving from guards only.
- Returning the dropped domains to the kit laws. That is
  `make-the-derived-suites-pass-the-domains-the-platform-drops`.
- A new gate step. The races are ordinary tests.
- Races between two different actions, and every ordering of them. One
  case covers the store; a guard refuses the rest the same way.

## Metric

`state_changes_without_a_race_test`: state-writing update actions of the
platform packages with no race derived by the kit. It is 44 of 48 before the
change (design, Evidence) and 0 after it, less the actions left out with a
reason. The suite's own test names give the count.

## Consumers

- `packages/lagrange_kernel/lib/lagrange/tenancy/tenancy.ex`, whose
  actions operators call on a store, and through it and its like every person who acts on a store, a connection, a conversation or a
  hosting gateway: a late action is refused instead of undoing an earlier
  one.
- A product opts in with one test file.

Cost: one test file and a seed for each resource, and one more condition in
the `UPDATE` of 19 actions; three actions read their row once more, under a
lock.

Escape hatch: a product that does not add the file sees no new test; an
action it cannot race is left out with a reason.

## Impact

- `packages/lagrange_resource`: `Lagrange.Resource.Test.Transitions` and
  `usage-rules/verification.md`.
- `packages/lagrange_kernel`: `Tenant`, `Integrations.Connection`.
- `packages/lagrange_engine`: `Thread`, `Message`.
- `packages/lagrange_hosting`: `Beam.Gateway`, `Routing.DomainRegistration`.
- `packages/lagrange_loop`: `Loop.Store.TaskRun`.
- `packages/lagrange_model_access`: a test file only.
- `docs/agents/testing-fixtures.md`. No migration.
