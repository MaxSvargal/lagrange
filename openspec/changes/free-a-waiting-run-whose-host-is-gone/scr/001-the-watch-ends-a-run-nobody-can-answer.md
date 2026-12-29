# SCR-001: a waiting run of a gone host stays until a person answers it

Status: accepted

Recommended: accept; the watch ends a week-old waiting run whose worktree's host and kept work are both gone, so no one is asked about it.

## Trigger

Signature: repeat-gap
Criterion: `coding-loop/FR-2237`
Iterations affected: about 185 waiting rows on 2026-12-29 (host 130 and `/home/dev1/loops/*`, all before 2026-12-10)
Cost to date on this criterion: unknown

## Current text

> When the kept work is not in this repository, the answer SHALL end the run
> `abandoned` with a reason naming the recorded path

## Why the loop cannot satisfy it

The text ends such a run only when a person answers it. The answer can do
nothing else than abandon the run, so the inbox asks for a decision that has
one outcome, and the rows stay until each gets it.

## Fault layer

Spec

## Proposed replacement

Add `coding-loop/FR-12424`:

> At each tick the watch SHALL end `abandoned` each run that has waited for
> more than 7 days, whose loop's worktree parent directory does not exist on
> this host and whose kept work is not in the repository, with the reason
> `its host is gone: PATH is not here and neither is its kept work`; it SHALL
> close the run's ask and settle its loop as `coding-loop/FR-2237` does. A run
> of another checkout SHALL end so when that checkout is not on this host and
> recorded no event for 7 days. A directory the watch may not read counts as
> present. A run whose kept work is here SHALL keep waiting for its answer.

New scenarios: a tick 8 days on ends the run and one 6 days on does not; a run
whose kept ref is here still waits; a run of an absent checkout ends once that
checkout is silent for a week.

## Behavior change?

**YES**

A waiting run can end with no answer. No work is lost: the condition is that
none is left.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml (three scenario rows, `packages/lagrange_loop/test/free_a_waiting_run_whose_host_is_gone_test.exs`)
- [ ] specs/coding-loop/spec.md
- [ ] the scenario tags of the three tests, which stand there untagged

## Alternatives considered

- End every run past an age. Rejected here: an answer still re-homes a run
  whose kept work is in the repository, and `end-and-repair-parked-runs`
  already covers the age of those.
- A hand sweep. Rejected: the next retired host makes the same rows.

## Decision

By: orchestrator (standing permissions item 12, contained)
Date: 2026-12-30
Rationale: the only answer such a run can get is its end; no work is lost, since the condition is that none is left. A directory the watch may not read counts as present, so a mounted disk that fails to answer ends nothing.
