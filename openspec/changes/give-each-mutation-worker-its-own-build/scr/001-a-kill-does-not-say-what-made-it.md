# SCR-001: a kill does not say if an assertion, a crash or a failed setup made it

Status: accepted

Recommended: accept; each kill names what made it and the report counts the three apart. The outcome and the score do not move.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: requirement too coarse to serve its purpose
Criterion: `verification/FR-9119`
Iterations affected: 0
Cost to date on this criterion: not measured

## Current text

specs/verification/spec.md, `verification/FR-9119`:

> A mutant killed while more than one job ran SHALL be confirmed by
> re-running its catching test file alone; a kill that does not repeat
> SHALL end `flaky`. The report SHALL count `infra` and `flaky` apart from
> `killed` and `survived`, and neither SHALL count as killed.

## Why the loop cannot satisfy it

The change makes the kill count honest about the host. It stays silent
about the test. `Gatehouse.Mutation.Catch` writes the same record for a
test in state `:failed` and for one in state `:invalid`, which is a test
that never ran because its module's `setup_all` failed
(`packages/gatehouse/lib/gatehouse/mutation/catch.ex:16`, read on
2026-12-29, not run). It keeps no trace of the reason either. Three
different facts reach the reader as one kill that names one test:

- an assertion of the test saw the wrong value;
- the mutated code raised, and any test that calls it would have failed;
- `setup_all` failed, and the test named never ran.

Only the first says that a test checks the behaviour. A suite whose kills
are all of the second and third kind has the same score as one that
asserts.

## Fault layer

Spec

## Proposed replacement

The two sentences stay. One is added after them:

> Each kill SHALL name what made it: an `assertion` of the catching test,
> a `raise` (any other failure of that test) or `setup` (its module's
> `setup_all` failed, so the test never ran), and the summary and the
> report SHALL count the three apart.

No new scenario: tests that name no scenario grade the clause, so the
scenario list is unchanged.

## Behavior change?

**YES**

`mix gatehouse.mutate` prints and reports three more counts, and a kill's
line names its kind. Every outcome and the score of `verification/FR-027`
stay as they are.

## Blast radius

contained
Capabilities affected: verification

## Downstream regeneration required

- [x] specs/verification/spec.md (`verification/FR-9119`)
- [x] proposal.md (What Changes, Non-Goals, Impact)
- [x] tasks.md (task 2.1)

## Alternatives considered

- Score a raise or a failed setup as not killed: rejected. The suite did go
  red on the mutant, and a crash is how many faults show. It would also
  break every comparison with older scores.
- End a failed `setup_all` as `infra`: rejected. A mutant that breaks the
  setup on every run is a fault the suite saw, not the host's.
- Two scores: rejected, the counts are enough to compute any of them, and
  no gate reads the report.

## Risk

A helper that wraps an assertion and raises its own error reads as a
`raise`. The count then understates assertions; it never overstates them.

## Decision

By: orchestrator, under the owner's standing permissions 12 and 13
Date: 2026-12-29
Rationale: tooling only, contained, and it adds a reading without moving a score.
