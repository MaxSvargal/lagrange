# SCR-004: no scenario holds a dependency only for development and tests out of the selection

Status: accepted

Recommended: accept; add `testing/FR-1296/S13`, a change to an app named only as a development and test dependency selects no test that reaches none of its functions.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: missing scenario
Criterion: `testing/FR-1296` and `testing/FR-1297`, against the cost the orchestrator measured on the dev1 prepush of `b0216ad8`
Iterations affected: 1 (lane `select-by-reach`, 2026-11-17)
Cost to date on this criterion: $0.00

## Current text

specs/testing/spec.md, `testing/FR-1296`: a test reaches what its code
calls, names or reads, and an app's `mix.exs` is a leaf in its key
(design.md Decision 5). No scenario names a dependency an app declares
in its `mix.exs`.

## Why the loop cannot satisfy it

It can; the gap is that nothing holds it. On the dev1 prepush of
`b0216ad8` (MEASURED 2026-11-16 by the orchestrator) the selection was
1643 of 1658 test items and ran 5237 s of a 111 min prepush. `gatehouse`
is a path dependency of 25 of 26 packages with `only: [:dev, :test],
runtime: false`. The lane measured where that selection came from, on
the same diff (`ef599b21` to `b0216ad8`, MEASURED 2026-11-16):

- module mode 1671 of 1671 and node mode 1671 of 1671, because the diff
  changes `config/config.exs` and adds a migration, and a changed global
  selects every test in both modes (`testing/FR-001/S3`; narrowing it is
  `testing/FR-1097`, a non-goal here);
- without the globals, module mode 1671 and node mode 513;
- with only the diff's `packages/gatehouse/lib` files, module mode 1671
  and node mode 378.

The module closure selects every test through `LagrangeTestKit`, which
names `Gatehouse.Tests.Recorder`, not through the `mix.exs` dependency.
The node reach already leaves a dependency out unless a test reaches its
functions. Without a scenario, a later rule that follows a `mix.exs`
dependency as code would pass every test of this change and put the
25 packages back in every selection.

## Fault layer

Spec

The requirement states the reach by code and leaves the declared
dependency implicit; the case that costs the most has no scenario.

## Proposed replacement

specs/testing/spec.md, `testing/FR-1296`, a new scenario after S12:

> #### Scenario: a dependency only for development and tests {#testing/FR-1296/S13}
> - **GIVEN** an app `P` whose `mix.exs` names an app `G` as a path dependency with `only: [:dev, :test], runtime: false`, and a test of `P` that calls `P.f`, which calls nothing in `G`
> - **WHEN** a function of `G` changes
> - **THEN** the change selects no test of `P`

contract.yaml: `testing/FR-1296/S13`, `test/gatehouse/tests/reach_test.exs`, app `gatehouse`.

## Behavior change?

**NO**

The node reach meets the scenario today. The scenario holds it.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] contract.yaml (one scenario line)
- [x] specs/testing/spec.md (the scenario above)
- [x] tasks.md (a task: write the scenario's test first in `reach_test.exs`; it passes on the current code, and a fault that follows `mix.exs` dependencies as code fails it)
- [x] tests for `testing/FR-1296/S13`

## Alternatives considered

- No scenario, rely on the replay of task 4.1: rejected, the replay
  mutates functions and checks for misses; it never sees a selection that
  is too wide.
- A scenario under `testing/FR-1297` (the key): rejected, the selection
  follows the reach, and the reach is where a dependency would enter.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: The scenario holds the node reach that already keeps a development and test dependency out of the selection, so a later rule cannot put 25 packages back into every selection unseen.
