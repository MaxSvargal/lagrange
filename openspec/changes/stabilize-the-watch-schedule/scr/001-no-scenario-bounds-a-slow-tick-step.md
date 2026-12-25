# SCR-001: no scenario says that a slow tick step holds no start

Status: proposed

Recommended: accept; add the requirement text and the five scenarios below next to `coding-loop/FR-10324` and to `contract.yaml`. The tests are written.

## Trigger

Signature: missing coverage
Criterion: `coding-loop/FR-10324`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

`coding-loop/FR-10324` isolates a tick step that raises. It says nothing of a step that is slow: ticks of 230 to 3 630 s were measured on two loops, and 17 of 21 of them started nothing while 19 to 25 changes could start.

## Why the loop cannot satisfy it

A test needs a scenario id to protect, and the approved contract has none for a slow step. Contract files are read-only for the lane.

## Fault layer

Spec

## Proposed replacement

While the host has free turns and a change can start, the watch SHALL start it within two minutes. No single pass of the tick (hand-backs, claims, roadmap, warm, landings) SHALL delay the start step. The claims, holds, locks and the limit of turns SHALL be read at the moment of a start.

#### Scenario: a pass takes ten minutes
- **GIVEN** a startable change and a tick whose hand-backs, claims, warm and landing passes each take ten minutes
- **WHEN** the watch ticks
- **THEN** the change starts within two minutes, and the passes run on

#### Scenario: the read of the base hangs
- **GIVEN** a view read before, and a change that moved on the base since
- **WHEN** the next read of the base hangs
- **THEN** the other changes start from the last view, and the moved change waits with its reason

#### Scenario: a pass goes past its deadline or raises
- **GIVEN** a pass that hangs past its deadline, or raises
- **WHEN** the watch ticks again
- **THEN** the pass has one open critical item, the starts go on, and the item closes once the pass ends well

#### Scenario: a branch has no known answer yet
- **GIVEN** a pushed branch whose landing nothing has asked about
- **WHEN** the start step reads the claims
- **THEN** the branch holds its change until the claims pass has the answer

#### Scenario: an idle tick on many branches
- **GIVEN** two repositories that differ only in the number of unmerged branches
- **WHEN** the watch ticks with nothing new
- **THEN** both ticks start the same number of git processes

## Behavior change?

**YES**

The passes run beside the tick, each in its own lane, at most once at a time. A start may use a view one reading old, checked against the base for the changes it starts.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] scenario ids in `packages/lagrange_loop/test/lagrange/loop/watch_beside_test.exs`

## Alternatives considered

- Fewer git calls alone: rejected, one cold pass over 266 branches costs about 13 minutes at the measured 2.9 s a branch.
- A deadline on every step: rejected, a pass that never fits its deadline would never finish.

## Decision

Open.
