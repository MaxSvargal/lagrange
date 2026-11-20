# SCR-003: a red cheap step still lets a prepush run its unit lanes

Status: accepted

Recommended: accept; keep `testing/FR-1123` as it is for the heavy tier, add that its keep-going sentence does not apply after a red of the prepush cheap stage, and let the draft `stop-a-prepush-at-its-first-cheap-red` own the stop of unit lanes and running steps.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `testing/FR-1123` (task 10.1; the speed-chain amendment moves it to `bound-the-prepush-plan-and-stop-it-at-the-first-red` 2.3)
Iterations affected: 0 (found reading prepush b0216ad8 and 255 dev1 prepush logs, 2026-11-16)
Cost to date on this criterion: $0.00

## Current text

> When a blocking lane or step of a push gate fails, the gate SHALL print
> its step, lane, file and first failing test, and SHALL write that
> failure to the run's record within 5 seconds of the lane or step
> ending, before the gate ends. From then on the gate SHALL start no
> heavy-tier lane in any step and SHALL take no further heavy-run turn
> (`testing/FR-935`, `testing/FR-1094`): a container scenario waiting for
> its turn SHALL leave the queue and SHALL be named as not run. Lanes and
> turns already running SHALL finish and record.
> `GATEHOUSE_KEEP_GOING=1` SHALL keep every lane and turn as
> `testing/FR-1073` does.

## Why the loop cannot satisfy it

The rule stops heavy-tier work only. In b0216ad8 `loop.rehearsal` failed
after 12 s and `affected` then ran 5,237 s of unit lanes; over 255 dev1
prepush logs about 22 runs failed a step under 60 s and still ran about
38,000 s of `affected` (the draft's design, Evidence). FR-1123 as written
would not have started fewer of those lanes. The draft
`stop-a-prepush-at-its-first-cheap-red` adds `testing/FR-1308`: after a
red of a step measured under 60 s, no further step or lane starts and
running expensive steps stop, whatever `GATEHOUSE_KEEP_GOING` says. Its
scenario `testing/FR-1308/S3` contradicts FR-1123's last sentence for that
one case: with `GATEHOUSE_KEEP_GOING=1`, FR-1123 keeps every lane and
FR-1308 starts none.

## Fault layer

Spec

Two requirements disagree on one input; the fix is a sentence in the
approved one, not code.

## Proposed replacement

> `GATEHOUSE_KEEP_GOING=1` SHALL keep every lane and turn as
> `testing/FR-1073` does, except after a red of the prepush cheap stage,
> where `testing/FR-1308` applies.

New scenario: **keep going after a cheap red**: GIVEN the state of S1
where the failing step is a cheap prepush step and
`GATEHOUSE_KEEP_GOING=1`; WHEN it ends; THEN the failure prints at once
and neither scenario starts.

## Behavior change?

**YES**

With `GATEHOUSE_KEEP_GOING=1` a prepush whose cheap step fails no longer
runs its heavy-tier lanes and turns. Nothing changes for a red of an
expensive step, for precommit, or with keep-going off.

## Blast radius

coupled
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml (`proposed/contract.yaml`, one scenario added under `testing/FR-1123`, in whichever change holds it when accepted)
- [x] specs/testing/spec.md (`testing/FR-1123` last sentence and S4)
- [x] tasks.md (task 10.1, or `bound-the-prepush-plan-and-stop-it-at-the-first-red` 2.3)
- [ ] tests for `testing/FR-1123/S3` and `S4`

## Alternatives considered

- Widen FR-1123 itself to stop unit lanes after any red. Rejected: it
  would end every run at its first unit failure, and a red unit lane
  under keep-going off already stops its step's lanes (`testing/FR-1073`);
  the waste the logs show is after a cheap static red only.
- Fold the whole cheap stage into FR-1123. Rejected: it adds a measured
  stage, a stop of running steps and a setting to a requirement about
  the heavy tier, in a change with 35 tasks; a separate draft can be
  approved and built on its own.
- Leave FR-1123 alone and let FR-1308 win. Rejected: two approved texts
  would disagree, and a grader of `testing/FR-1123/S3` would fail the
  built behaviour.

## Decision

By: person (owner)
Date: 2026-11-16
Rationale: accepted as recommended; testing/FR-1123 keeps its text for the heavy tier and its keep-going sentence yields to testing/FR-1308 after a red of the prepush cheap stage.
