## Why

A standing rule may approve maintenance no person reads
(`approve-small-work-by-a-standing-rule`). For tests, dependency
patches and dead code the gates' numbers are enough: a mutation score
that did not fall, a test count that did not fall. A refactor of
production code is different: it is meant to change no behaviour, and
the tests only cover the behaviour someone thought to assert. RESHER's
owner asked on 2026-11-05 what would let such work be approved by rule;
the answer is evidence that the code behaves as before on the inputs
the product actually exercises.

## What Changes

- **Recorded calls, replayed.** `mix gatehouse.behaviour record` runs
  the test suite on the base with the touched modules' public functions
  traced, and keeps each call's arguments and result. `compare` replays
  the calls on the working tree's build and names each function whose
  result changed, with its arguments and both results.
- **Only what replays honestly is kept.** A call is dropped when its
  arguments or result hold a pid, reference, function or port, when a
  database query ran inside it, or when two recordings on the base
  disagree (time, randomness, generated ids).
- **A rule over production code needs it.** A standing rule whose paths
  cover the product's source directories must require `behaviour:
  unchanged`, or the status check reports the rule; `--check-rule` then
  records on the base and compares on the diff.

## Non-Goals

- Proving equivalence. The record is the product's own test traffic,
  so a path no test reaches is still unproven; the mutation score and
  the reviewer cover the rest.
- Replaying database work: data-dependent calls are dropped, not mocked.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1004`.
- `verification`: adds `verification/FR-1016`.

## Impact

- `packages/gatehouse`: `mix gatehouse.behaviour record` and `compare`.
- `packages/lagrange_test_kit`: the ExUnit hook that traces during a
  recording run.
- `packages/gatehouse_openspec`: the rule finding and the check in
  `--check-rule`.

## Consumers

- RESHER: a rule for refactors becomes possible; until one exists,
  nothing runs. Cost: two test runs on the base per checked refactor.
- axonn, Reelsberry. Cost: none until a rule asks for it.
