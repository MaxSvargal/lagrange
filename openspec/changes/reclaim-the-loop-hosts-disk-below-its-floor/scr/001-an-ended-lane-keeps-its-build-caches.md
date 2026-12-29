# SCR-001: an ended lane keeps its build caches for two days

Status: accepted

Recommended: accept the addition: every keeper pass removes the build caches of a lane that handed back and no longer runs.

## Trigger

Signature: omission
Criterion: `deployment/FR-9183/S2`
Iterations affected: 0 (found on the loop host, 2026-12-28)
Cost to date on this criterion: $0.00

## Current text

> At or over the floor it SHALL reclaim nothing.

## Why the loop cannot satisfy it

A lane that handed back needs its `_build` and `deps` no more, about 2 GB each.
The keeper takes them only under the floor and only after two quiet days. On
the loop host 88 ended lanes held about 170 GB (2026-12-28).

## Fault layer

Spec

Quiet for two days stands in for ended. The lane's report says it outright.

## Proposed replacement

In `deployment/FR-9183`, replace the sentence above by:

> At or over the floor it SHALL reclaim nothing but the caches of ended lanes.
> With `--lanes DIR` and `--lane-reports REPORTS` every pass SHALL, whatever is
> free, remove each `_build` and `deps` beside a `mix.exs` at the top and two
> levels below of a checkout `DIR/REPO/lanes/NAME` whose `REPORTS/NAME.report`
> has `NAME-DONE` or `NAME-LANDED` as its last marker, whatever their age. It
> SHALL keep them while the unit `lane-NAME.service` runs or a live process has
> a path of the checkout as its cwd, root or an open file, and SHALL keep the
> checkout, its commits, a linked `deps` and a `_build` that holds a `*.bundle`.
> The loop_host role SHALL pass both from the `lane_reports` of the owner's row
> and neither when the row has none.

Add the scenario:

> #### Scenario: an ended lane's caches go at the next pass {#deployment/FR-9183/S4}
> - **GIVEN** lanes with fresh caches whose reports end in the hand-back or the landing, and others that wait at `READY`, were relaunched or refused, run a unit, are held by a live process, hold a bundle or have no report of their name, on a disk over the floor
> - **WHEN** the keeper runs
> - **THEN** the caches of the first are gone and their checkouts remain, and nothing of the others is removed

## Behavior change?

**YES**

The caches of an ended lane go within the hour. A lane started again builds
once more.

## Blast radius

isolated
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/deployment/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)

## Alternatives considered

- The lane removes its caches as its last act. Rejected: its report stands
  before its end, and a lane that is killed would remove nothing.
- A shorter quiet time. Rejected: a lane can wait for hours between two builds.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: The caches of an ended lane serve nobody; 88 lanes held about 170 GB.
