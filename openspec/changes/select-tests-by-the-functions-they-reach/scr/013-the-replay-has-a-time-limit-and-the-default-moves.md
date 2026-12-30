# SCR-013: the replay has a time limit, and the function-level reach is the default

Status: accepted

Recommended: accept; one replay takes at most 25 minutes, and the function-level reach becomes the default on its result.

## Trigger

Signature: target unreachable as written
Criterion: `testing/FR-1298` (the replay), against task 4.1, which must report no miss before task 5.2
Iterations affected: 3 (2026-11-17, 2026-12-29 and 2026-12-30)
Cost to date on this criterion: 6 h 46 min for 18 faults on 2026-11-17; over 2 h for 8 faults on 2026-12-30

## Current text

specs/testing/spec.md, `testing/FR-1298`:

> ... run the test files that the module-level closure selects for that file
> and the node selection does not. Each one that fails SHALL run again alone
> under the same fault, and one that fails again SHALL run alone without it.

## Why the loop cannot satisfy it

A fault in a function that many test files reach leaves hundreds of test files
to run, and each failing one runs alone twice more. A test file that fails on
this host with no fault does so under every fault. The owner set the limit on
2026-12-30: a check takes 20 to 30 minutes at most, and the new method becomes
the default.

## Fault layer

Spec

## Proposed replacement

> ... run the test files that the module-level closure selects for that file
> and the node selection does not, at most `--tests K` of them (40), drawn with
> the seed. Those that fail SHALL run again without the fault: one that fails
> there too SHALL be named as broken and SHALL run under no later fault. The
> others SHALL run again under the same fault. [...] No fault SHALL start once
> `--minutes M` (25) have passed, and the report SHALL say how many functions
> it tried.

The first sentence of the requirement names the function-level reach as the
default. `GATEHOUSE_CLOSURE=module` stays the way back, and a project keeps the
module-level reach with `tests: [closure: :module]` in `.gatehouse.exs`: RESHER
needs it until its domains no longer reach each other (design.md, Decision 9).

## Behavior change?

**YES**

A replay is a sample with a time limit and no longer runs every test file of a
fault. A gate, `mix gatehouse.affected` and a pass key use the function-level
reach when `GATEHOUSE_CLOSURE` is not set, so every test runs once after the
switch.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] specs/testing/spec.md (the sentences above)
- [x] tasks.md (tasks 4.1 and 5.2)
- [x] design.md (Decisions 8 and 9, Migration)

## Alternatives considered

- Keep the module mode until a replay of 20 whole faults has no miss: rejected,
  it does not fit the limit the owner set.
- Run every test file of fewer faults: rejected, one wide function then takes
  the whole time.

## Decision

By: owner, in chat, 2026-12-30: "Switch your tests to fast way. Maximum 20-30 mins. So approve and tune to enable new method by default."
Date: 2026-12-30
Rationale: the full run on main, which selects nothing, names each closure miss and its mode (task 6.2).
