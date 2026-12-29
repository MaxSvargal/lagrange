# SCR-001: the requirement does not say the environment reaches the node key

Status: accepted

Recommended: accept; the fingerprint is an entry of the key in every closure mode, and it names the ERTS version the design already holds.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: the text predates the code it governs
Criterion: `testing/FR-1179`
Iterations affected: 0
Cost to date on this criterion: not measured

## Current text

specs/testing/spec.md, `testing/FR-1179`:

> A test's key SHALL include an environment fingerprint over the OTP
> release, the Elixir version, the operating system and architecture,
> and the real path and content hash of the `sh` that the test's PATH
> resolves.

design.md, D1:

> Add `.environment` the same way, so every test's closure
> holds it and `digest/2` is unchanged.

## Why the loop cannot satisfy it

The change was approved on 2026-11-09, when a test had one key. Since
then `Gatehouse.Tests.Closure` has two closure modes
(`GATEHOUSE_CLOSURE=module|node`), and `digest/2` is `digest/3`. The
module mode and the tests that read the whole tree are keyed by
`file_keys/3`; the node mode is keyed by `node_keys/4`. An implementation
that adds the entry to one of them passes S1 to S3, which name no mode,
and leaves the other excusing a test across environments. The node mode is
the one `select-tests-by-the-functions-they-reach` means to make the
default.

Design D2 also holds the ERTS version, which the requirement does not
name, so a reader cannot tell if it is wanted.

## Fault layer

Spec

## Proposed replacement

> A test's key SHALL include, in every closure mode, an environment
> fingerprint over the OTP release, the ERTS version, the Elixir version,
> the operating system and architecture, and the real path and content
> hash of the `sh` that the test's PATH resolves.

No new scenario: S1 to S3 run once per closure mode, in tests that carry
the same ids, so the scenario list is unchanged.

## Behavior change?

**YES**

Under `GATEHOUSE_CLOSURE=node` a pass no longer excuses a test in another
environment. The module mode is as already approved.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] specs/testing/spec.md (`testing/FR-1179`)
- [x] proposal.md (Why, Non-Goals, Impact)
- [x] design.md (Context, D1, D2)
- [x] tasks.md (task 1.1)

## Alternatives considered

- Leave the text and trust the global entry to reach both modes: rejected,
  it does today, but nothing would fail if a later edit moved the entry
  into one key builder.
- Add a scenario per mode: rejected, the rule is one rule, and the same
  scenario run in both modes says so.
- Put `GATEHOUSE_` and `LAGRANGE_LOOP_` variables in the fingerprint:
  rejected. `testing/FR-1404` already clears them from a suite except a
  short list, and `gates/FR-040` owns which settings change a verdict.

## Risk

None beyond the full run per environment the owner has accepted.

## Decision

By: orchestrator, under the owner's standing permissions 12 and 13
Date: 2026-12-29
Rationale: tooling only, contained, and it closes the same gap the owner approved in the mode that came later.
