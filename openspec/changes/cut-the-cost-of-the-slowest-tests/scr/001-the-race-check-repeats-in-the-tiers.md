# SCR-001: the race check repeats 5 times in the push gate and 20 times in the tiers

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: accept; keep runs 1 to 5 in every gate that selects the check and move runs 6 to 20 to a `:repeat` tier that `mix test.tiers` and the loop host's nightly proof run.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: cost
Criterion: `testing/FR-1229/S3` ("runs the 8 shards side by side, 20 times") and `testing/FR-1338` ("at least 20 stale-protocol runs", in the approved change `run-the-sync-test-modules-async-and-split-the-long-poles`)
Iterations affected: every gate that selects the gatehouse lane runner's tests
Cost to date on this criterion: 276 s of Mac CPU per selecting suite (82, 67, 75 and 52 s for the four modules), MEASURED 2026-11-20 from `lagrange/.git/lagrange-test-durations`

## Current text

> `testing/FR-1229/S3`, WHEN: the lane runner runs the 8 shards side by
> side, 20 times

> `testing/FR-1338`: The check of `testing/FR-1229/S3` SHALL keep at least
> 20 stale-protocol runs of eight shards each, split over `async: true`
> test modules of at most five runs each, each on the fixture project in
> its own temporary directory.

> `testing/FR-1338/S1`, THEN: they sum to at least 20, no module holds
> more than five, and each module is `async: true`

## Why the loop cannot satisfy it

The text can be met; it is met today. The cost is the finding: a gate
that selects the lane runner pays 20 runs of a race check whose race was
fixed and has not recurred, on hosts at load 24 to 138 against 16 cores,
where this CPU is wall for every other lane. No task of this change can
cut it without changing the count the requirement fixes.

## Fault layer

Spec

The count of 20 is right for proving the race gone and too high for
every gate. The requirement does not say where the runs happen.

## Proposed replacement

> `testing/FR-1229/S3`, WHEN: the lane runner runs the 8 shards side by
> side, 5 times in every gate that selects the check and 20 times in
> `mix test.tiers`

> `testing/FR-1338`: The check of `testing/FR-1229/S3` SHALL keep at least
> 20 stale-protocol runs of eight shards each, split over `async: true`
> test modules of at most five runs each, each on the fixture project in
> its own temporary directory. One module of five runs SHALL run in every
> gate that selects it; the other modules SHALL carry the `:repeat` tier
> tag, which `mix test.affected` and `prepush` hold back and `mix
> test.tiers` runs.

> `testing/FR-1338/S1`, THEN: they sum to at least 20, no module holds
> more than five, each module is `async: true`, and exactly one module has
> no `:repeat` tag

## Behavior change?

**YES**

A race regression that 5 runs miss and 20 would catch reaches `main` and
is caught by the next `mix test.tiers` or nightly proof instead of the
push gate.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml (none; `testing/FR-1229/S3` stays on `lanes_one_compile_runs_1_test.exs`)
- [ ] specs/testing/spec.md (this change's MODIFIED `testing/FR-1229`; the `testing/FR-1338` text and S1 in `run-the-sync-test-modules-async-and-split-the-long-poles`)
- [ ] tasks.md (this change's 3.1)
- [ ] tests (`ops/test/long_pole_split_test.exs` for `testing/FR-1338/S1`; the tags of `lanes_one_compile_runs_2_test.exs` to `_4_test.exs`)

## Alternatives considered

- 2 runs in the gate, as the research proposed. Rejected: it means
  rewriting a module the split just made; 5 runs keep module 1 as it is
  and still drop 194 s.
- Keep 20 everywhere and lower the cost per run. Rejected: each run is a
  real compile and 8 `mix test` processes; the fixture is already
  minimal.
- Move all 20 to the tiers. Rejected: a push that breaks the one-compile
  path would then pass the gate every time.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; this change already carries its half (the MODIFIED testing/FR-1229/S3 text and task 3.1), and the rest edits testing/FR-1338 in run-the-sync-test-modules-async-and-split-the-long-poles, still open, so it moves there as that change's SCR-001.
Superseded-by: run-the-sync-test-modules-async-and-split-the-long-poles/scr/001-the-race-check-repeats-in-the-tiers.md
