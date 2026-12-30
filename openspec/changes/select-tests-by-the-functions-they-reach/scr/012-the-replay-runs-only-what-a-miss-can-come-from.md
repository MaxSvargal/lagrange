# SCR-012: the replay runs only what a miss can come from

Status: accepted

Recommended: accept; under a fault the replay runs only the test files the node selection skips, and checks a repeating failure alone without the fault.

## Trigger

Signature: target unreachable as written
Criterion: `testing/FR-1298` (the replay), against task 4.1, which must report no miss before task 5.2
Iterations affected: 1 (2026-12-29 and 2026-12-30)
Cost to date on this criterion: not measured

## Current text

specs/testing/spec.md, `testing/FR-1298`:

> ... inject a fault that raises at the start of every clause, run the test
> files the module-level closure selects for that file, run again alone, under
> the same fault, each test file that failed and that the node selection did
> not select, and report every one that fails again, naming the function and
> the test file.

## Why the loop cannot satisfy it

The replay first runs every test file of every fault once without a fault, to
leave out those that fail anyway. MEASURED 2026-12-30: for 24 faults that is
3,263 test files, nearly the whole repository, and the run passed its limit of
90 minutes at load 30 to 50, before the first fault. Each fault then runs the
selected test files too, whose failures say nothing about a miss.

## Fault layer

Spec

## Proposed replacement

> ... inject a fault that raises at the start of every clause and run the test
> files that the module-level closure selects for that file and the node
> selection does not. Each one that fails SHALL run again alone under the same
> fault, and one that fails again SHALL run alone without it. The replay SHALL
> report every one that failed twice under the fault and passed without it,
> naming the function and the test file.

The sentences on a failure that does not repeat, on the exit status and on the
restored files stay. No scenario changes.

## Behavior change?

**YES**

The replay no longer runs a selected test file and no longer has a run without
a fault over all test files. `--baseline-timeout` goes. It reports the same
misses.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] specs/testing/spec.md (the sentence above)
- [x] tasks.md (task 3.4)

## Alternatives considered

- Raise the limit of the run without a fault: rejected, it buys no evidence.
- Draw fewer faults: rejected, the run without a fault stays as long.

## Decision

By: orchestrator (standing permission 12)
Date: 2026-12-30
Rationale: accepted as recommended; a test file that the node selection selects cannot be a miss.
