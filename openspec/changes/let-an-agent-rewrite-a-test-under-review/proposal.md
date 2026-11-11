## Why

The agent guards of `grade-what-an-agent-changed` work, and they block
work that is legitimate:

- With `GATEHOUSE_ACTOR=agent`, `Gatehouse.SourceRules.TestIntegrity`
  refuses every diff that changes an existing test file with no `lib/`
  change, or that loses assertions (`verification/FR-1002`). A test
  rewrite is sometimes the fix: a flaky test rewritten at its cause, or
  assertions replaced by a stronger one (a test moved unchanged to the
  scenario that now owns it is no finding, `verification/FR-1002/S9`). Today such a commit needs a person, which the owner's
  rule keeps people out of (they work on specs, not code), so lanes stop
  and wait (debt register 65).
- When the rule did let a rewrite through (an unset actor), nobody
  judged the replacement assertions: the lane that rewrote
  `packages/gatehouse/test/gatehouse/package_surface/classes_test.exs`
  in `b94feffe` reported that its replacement assertions still need a
  review (debt register 91).
- Lagrange's own `.gatehouse.exs` sets neither `readonly:` nor
  `tick_requires:`, so the `readonly` step and the tick evidence rule
  of `verification/FR-1003` and `FR-1004` guard nothing in this
  repository (debt register 65).

## What Changes

- **A declared test rewrite passes the commit and waits for a review**
  (`verification/FR-1044`). An agent names each rewritten test file in a
  `Test-Rewrite:` trailer with its reason. The test-integrity rule then
  reports instead of refusing, and records an open review item. A lane
  hands back, and a loop's change lands, only when each item has a
  verdict from someone other than the agent: the loop's reviewer through
  the runner, the orchestrator or a person, by `mix gatehouse.rewrite`.
- **Lagrange's gate config guards its own read-only paths and tick
  evidence** (`verification/FR-1045`): `readonly:` lists the paths every
  lane brief already calls read-only, and `tick_requires:` asks for
  `Fault-injection:` and `Caught-by:` on a task that names a scenario.
  A task that names none, such as a gate run, ticks without them.
- The `classes_test.exs` rewrite of `b94feffe` is judged under the new
  rule.

## Non-Goals

- Letting an agent weaken a test silently. An undeclared rewrite still
  blocks exactly as `verification/FR-1002/S1` and `S2` say.
- A person reviewing code. The verdict comes from an independent agent
  reviewer or the orchestrator; a person may give one, never must.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1044` and `verification/FR-1045`.

## Impact

- `gatehouse`: `Gatehouse.SourceRules.TestIntegrity` reads the
  `Test-Rewrite:` trailers of the commit message; the open items live in
  the verdict record of `testing/FR-1033`; `mix gatehouse.rewrite` lists
  and decides them; `mix gatehouse.handback` refuses while one is open.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.TaskLedger` applies
  `tick_requires:` only to a task that names a scenario id.
- `.gatehouse.exs`: `readonly:` and `tick_requires:`, applied by a
  person (the file is the person's).
- `lagrange_ops`: its `test/gates/lagrange_guards_test.exs` checks that
  Lagrange's own `.gatehouse.exs` holds those `readonly:` and
  `tick_requires:` entries (`verification/FR-1045`).

## Consumers

- Every lane and loop session in Lagrange and in a product that installs
  gatehouse: a legitimate test rewrite no longer stops the lane.
