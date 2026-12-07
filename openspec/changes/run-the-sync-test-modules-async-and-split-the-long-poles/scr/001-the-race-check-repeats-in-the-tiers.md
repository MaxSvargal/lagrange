# SCR-001: `testing/FR-1338` runs all 20 race-check runs in every gate that selects them

Status: accepted

Recommended: accept; one split module of five runs stays in every gate that selects it, and the other modules carry the `:repeat` tier tag that `mix test.affected` and `prepush` hold back and `mix test.tiers` runs.

<!-- Written by the person deciding SCR-001 of cut-the-cost-of-the-slowest-tests, which asks for this edit in this change's files. -->

## Trigger

Signature: cost
Criterion: `testing/FR-1338`, `testing/FR-1338/S1`
Iterations affected: every gate that selects the gatehouse lane runner's tests
Cost to date on this criterion: 276 s of Mac CPU per selecting suite (82, 67, 75 and 52 s for the four modules), MEASURED 2026-11-20 from `lagrange/.git/lagrange-test-durations` (SCR-001 of cut-the-cost-of-the-slowest-tests)

## Current text

> The check of `testing/FR-1229/S3` SHALL keep at least 20 stale-protocol
> runs of eight shards each, split over `async: true` test modules of at
> most five runs each, each on the fixture project in its own temporary
> directory.

> `testing/FR-1338/S1`, THEN: they sum to at least 20, no module holds
> more than five, and each module is `async: true`

## Why the loop cannot satisfy it

`cut-the-cost-of-the-slowest-tests` already says, in its MODIFIED
`testing/FR-1229/S3`, that the shards run 5 times in every gate that
selects the check and 20 times in `mix test.tiers`, and its task 3.1
waits for this edit. This change owns `testing/FR-1338`, so the other
change cannot edit it; its four modules `lanes_one_compile_runs_1_test.exs`
to `_4_test.exs` all run in every selecting gate today.

## Fault layer

Spec

## Proposed replacement

`specs/testing/spec.md`, `testing/FR-1338`, the first sentence gains:

> One module of five runs SHALL run in every gate that selects it; the
> other modules SHALL carry the `:repeat` tier tag, which `mix
> test.affected` and `prepush` hold back and `mix test.tiers` runs.

`testing/FR-1338/S1`, THEN:

> they sum to at least 20, no module holds more than five, each module is
> `async: true`, and exactly one module has no `:repeat` tag

## Behavior change?

**YES**

A race regression that 5 runs miss and 20 would catch reaches `main` and
is caught by the next `mix test.tiers` or nightly proof instead of the
push gate.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] specs/testing/spec.md (`testing/FR-1338` and its S1, the text above)
- [ ] contract.yaml: none, `testing/FR-1338/S1` stays on `ops/test/long_pole_split_test.exs`
- [ ] tasks.md: none here; task 3.1 of cut-the-cost-of-the-slowest-tests writes the check and the tags

## Alternatives considered

- Keep 20 runs in every gate. Rejected in SCR-001 of
  cut-the-cost-of-the-slowest-tests: 194 s of CPU per selecting gate for a
  race that has not recurred.

## Decision

By: orchestrator (on the owner's behalf, standing grant 13)
Date: 2026-12-03
Rationale: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: accepted as recommended; one module of five runs stays in every selecting gate and the others carry the `:repeat` tier tag, by the patch `lgasks-1203-run-the-sync-test-modules-async-and-split-the-long-poles.patch`. Reason: it saves about 200 s of CPU per selecting gate for a race that has not recurred, and `mix test.tiers` and the nightly proof still run all 20.
