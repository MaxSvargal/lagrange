# SCR-002: coding-loop/FR-298 moves the pin at one merge; main brings a newer base in at four

Status: accepted
Covers: openspec/changes/pin-each-loops-inputs-at-its-start/tasks.md#1.1

Recommended: accept; the pin follows every way the runner brings a newer base into the branch, and no check reads a pin older than the base commit the branch holds.

<!-- Written by the agent that detected the problem (lane livefix-1125, tasks 1.1 and 2.1). -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-298`
Iterations affected: 1 (lane/livefix-1125, task 1.1)
Cost to date on this criterion: $0.00

## Current text

> The pin SHALL move only
> when the runner merges a newer base into the change's branch, recorded
> as a `base_merged` event with the old and the new commit.

## Why the loop cannot satisfy it

Design D3 names one merge, which records `base_merged`. Main has four ways
a newer base reaches the branch, and only the first records that event:

1. `bring_base/4` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex`);
2. the same merge with conflicts on an answer, left to the answer's turn
   (`in_turn/5`), which the coder finishes;
3. `Finish.conflict/2` (`packages/lagrange_loop/lib/lagrange/loop/finish.ex`),
   a merge left for a repair turn;
4. the landing's rebase onto the base head before its grade
   (`packages/lagrange_loop/lib/lagrange/loop/land.ex`, `attempt/7`).

After 2, 3 or 4 a check of the fork point of `HEAD` with the old pin returns
the old pin, so every file other changes landed since reads as this change's:
the 1350 file report the proposal starts from. `bring_base/4` may also merge
`origin/green`, which can be older than the pin; moving the pin to it would
move it backwards. Task 2.1's scenario needs the simulation world of
`coding-loop/FR-307`, and 1.1's S2 asks for a check that receives the pin.

## Fault layer

Spec

## Proposed replacement

> The pin SHALL move only forward, to the newest commit of the base the
> branch holds, whenever the runner's merge, a conflict merge a turn
> finished, or the landing's rebase brought one in, recorded as a
> `base_merged` event with the old and the new commit, before any check.

## Behavior change?

**YES**

The landing grade and the turns after a conflict pin the base they hold.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml (person): scenarios for the conflict merge and the landing rebase
- [ ] specs/coding-loop/spec.md (`coding-loop/FR-298`)
- [ ] design.md (D2, D3)
- [ ] tasks.md (1.1, 2.1)

## Alternatives considered

- Keep the base's name for the landing grade alone. Rejected: cases 2 and 3
  still check against a stale pin.

## Decision

By: person
Date: 2026-11-25
Rationale: as recommended. "The newest commit of the base the branch holds" is read as the merge base of the branch and the base (design D3).
