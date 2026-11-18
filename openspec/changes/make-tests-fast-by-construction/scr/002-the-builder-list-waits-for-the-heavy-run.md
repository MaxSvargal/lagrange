# SCR-002: task 3.3 seeds `fixture_builders:` with task 1.1's list, which waits for a heavy run the lane may not start

Status: accepted

Recommended: split 3.3 into the rule with an empty list (3.3) and the list's seed after task 1.1 (3.3.1); behaviour NO.

Covers: openspec/changes/make-tests-fast-by-construction/tasks.md#3.3

## Trigger

Signature: contradiction
Criterion: tasks.md 3.3 against tasks.md 1.1
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> 3.3 Write `testing/FR-1100/S4` and `S5` first, then add the `setup_rebuilds` rule and the `tests: [fixture_builders:]` key with the list of task 1.1. Done when `test_hygiene_setup_test.exs` grades S4 and S5 green, the rule's own test finds every listed builder as a real function, and the rule's count in each package's `test.ceiling` is written at today's value.

## Why the loop cannot satisfy it

The list comes from task 1.1, which reads the durations store of a full
`mix prepush`. The orchestrator runs that on the loop host after the
current landing goes green, not from the lane. The rule, the key and the
scenarios do not depend on the list: S4 and S5 grade against a list the
test gives. Only the seed and the `test.ceiling` rows it moves wait for
1.1.

## Fault layer

Task

The task joins work that is ready with work that waits for a heavy run.
Splitting it lets the rule land now and keeps the seed tied to 1.1.

## Proposed replacement

> 3.3 Write `testing/FR-1100/S4` and `S5` first, then add the `setup_rebuilds` rule and the `tests: [fixture_builders:]` key, a known key of `Gatehouse.Tests.Settings` that keys no test, with an empty list. Done when `test_hygiene_setup_test.exs` grades S4 and S5 green, the rule's own test finds every listed builder as a real function, and the rule's count in each package's `test.ceiling` is written at today's value.

> 3.3.1 After task 1.1, seed `tests: [fixture_builders:]` with the builders design.md lists. Done when the rule's own test finds each of them as a real function and each package's `hygiene_setup_rebuilds` row in `test.ceiling` is written at the count the seeded list gives.

## Behavior change?

**NO**

The rule, the key and S4 and S5 are the same under both wordings. With an
empty list the rule flags nothing, so today's value of every
`hygiene_setup_rebuilds` row is 0, which is what a missing row means; the
rows that the seed moves are written by 3.3.1.

## Blast radius

contained
Capabilities affected: none (task text only)

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/<capability>/spec.md
- [x] tasks.md (3.3's wording and the new 3.3.1)
- [ ] tests for <criterion ids>

## Alternatives considered

Leave 3.3 open until 1.1: rejected, because 3.4 and the rule's own hint
would wait on a heavy run for code that is ready now.

## Decision

By: orchestrator, under the owner's standing permission 13
Date: 2026-11-19
Rationale: the rule and key are ready and graded by their own scenarios; only the list waits for 1.1's measurement.
