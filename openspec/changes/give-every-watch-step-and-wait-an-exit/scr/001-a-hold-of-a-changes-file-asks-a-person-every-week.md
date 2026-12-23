# SCR-001: A hold a person wrote in a change's file asks a person again after a week

Status: proposed

Recommended: accept; a hold written in a change's file ends with its file line or its lift condition, never with time, and raises no `hold-expired:` item.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-10327`, `coding-loop/FR-10327/S2`
Iterations affected: 0 (found while bounding the brief, 2026-12-24)
Cost to date on this criterion: not measured

## Current text

> Each tick SHALL lift every hold that lifts itself and is past its `until`,
> and SHALL keep open one critical `hold-expired:` item for a person for each
> other hold of the repository past its `until`, closed once the hold is
> lifted or placed again with a later `until`.

## Why the loop cannot satisfy it

The text and the use contradict each other. `Lagrange.Loop.FileHold` mirrors
the `hold:` line of a change's `.openspec.yaml` into a hold that only a
commit lifts; `coding-loop/FR-10326` gives it a week. A person who writes
"deferred to v3" has decided already, yet a week later the loop asks again.

Measured on the RESHER loop (host 178, platform 23c298a480) on 2026-12-24:
about 65 of about 68 critical rows of the brief are `hold-expired:` items of
such holds, the critical section is 26,034 bytes, and the three rows that
stop the flow stand among them.

`bound-what-the-loop-puts-into-a-context` only prints these items last, with
one row and a count. They stay open and critical, as the text says.

## Fault layer

Spec

## Proposed replacement

> Each tick SHALL lift every hold that lifts itself and is past its `until`,
> and SHALL keep open one critical `hold-expired:` item for a person for each
> other hold of the repository past its `until`, closed once the hold is
> lifted or placed again with a later `until`. A hold mirrored from the
> `hold:` line of a change's file SHALL raise no such item: it ends when the
> line is removed or its lift condition is met, and `status` lists it with
> its age. The items open for such holds SHALL close on the next tick.

`coding-loop/FR-10327/S2` then reads "every hold is lifted, waits on an open
critical person item or is written in a change's file".

## Behavior change?

**YES**

A deferred change no longer asks a person after a week.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `coding-loop/FR-10327/S1`, `coding-loop/FR-10327/S2`

## Alternatives considered

- Keep the items and lower their severity: 65 rows still wait on a person who has nothing to decide.
- Give a file hold a far `until`: it meets the letter of the text, hides the rule and still ends in an item.

## Decision

<!-- Left empty until the person decides. `mix gatehouse.needs_person
     --accept <this file>` sets `Status: accepted` and fills the lines;
     otherwise set `Status:` to accepted, rejected or superseded and fill
     them, with `Superseded-by: <SCR path or change>` for superseded. -->

By:
Date:
Rationale:
