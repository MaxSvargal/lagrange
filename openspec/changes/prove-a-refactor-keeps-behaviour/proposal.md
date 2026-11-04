Deferred: it builds on `approve-small-work-by-a-standing-rule`, which is deferred and unbuilt, so no rule would read the check. Build it when standing rules exist and a product writes one over production code.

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

- **The suite's calls, traced on both sides.** `mix gatehouse.behaviour
  --base REF` runs the tests that reach the touched functions twice on the
  base and once on the diff, with a fixed seed, traces those functions'
  calls inside each test, and names each function whose result or error
  changed, with its arguments and both outcomes.
- **Only what compares honestly is kept.** A call is dropped when its two
  base runs disagree (time, randomness, generated ids), or when it holds a
  pid, reference, function or port. Query counts are printed, not graded.
- **A rule over production code needs it.** A standing rule whose paths
  cover the mutation sources must name the `behaviour` check, or the
  status check reports the rule.

## Non-Goals

- Proving equivalence. The record is the product's own test traffic,
  so a path no test reaches is still unproven; the mutation score and
  the reviewer cover the rest.
- Replaying calls outside the tests: a call depends on its test's setup,
  so both sides rerun the tests instead.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1017`.
- `verification`: adds `verification/FR-1023`.

## Impact

- `packages/gatehouse`: `mix gatehouse.behaviour` and
  `Gatehouse.Tests.Tracer` beside `Gatehouse.Tests.Recorder`.
- `packages/lagrange_test_kit`: `start/1` attaches the tracer when
  `GATEHOUSE_TRACE` is set, as it loads a mutant on `GATEHOUSE_MUTANT`.
- `packages/gatehouse_openspec`: the rule finding and the `behaviour`
  check in `mix gatehouse.openspec.rule check`.

## Consumers

- RESHER: a rule for refactors becomes possible; until one exists,
  nothing runs. Cost: three runs of the reaching tests per checked
  refactor.
- axonn, Reelsberry. Cost: none until a rule asks for it.
