# SCR-001: the derive phase rehearses stale records only, the step also rejects missing ones

Status: accepted

Recommended: accept; widen `coding-loop/FR-389` and the `--stale` sentence of `coding-loop/FR-351` to the set `coding-loop/FR-266` already names, and add scenario S4 below.

## Trigger

Signature: spec gap
Criterion: `coding-loop/FR-389`, `coding-loop/FR-351`, design D1 step 1
Iterations affected: 1 (host prepush of land/train-1116 at 599b16b9)
Cost to date on this criterion: one red host prepush

## Current text

`coding-loop/FR-389`: "a host prepush SHALL rehearse in one turn every
open change whose rehearsal record names another tree of
`packages/lagrange_loop/lib` than its worktree". `coding-loop/FR-351`:
"`--stale` for every open change whose `rehearsal.txt` records another
`packages/lagrange_loop/lib` tree". Design D1 step 1 repeats it.

## Why the loop cannot satisfy it

The `loop.rehearsal` step at `--scope all` (`coding-loop/FR-246`,
`coding-loop/FR-390`) rejects every change the lane names whose record is
missing or stale, archived changes included. `coding-loop/FR-266` already
calls that "the set the `loop.rehearsal` step of `prepush` fails on" for
the landing. The derive phase, as written, rehearses only records that
exist, so a train whose lanes name 20 changes with no `rehearsal.txt`
printed "nothing to rehearse" and the step then failed on all 20. The
proved tree can never pass the step it was derived for.

## Fault layer

Spec

## Proposed replacement

`coding-loop/FR-389`, first sentence: "Before its first step, a host
prepush SHALL rehearse in one turn every change the `loop.rehearsal`
step would reject on its worktree, the set of `coding-loop/FR-266`: a
missing record as well as one that names another tree of
`packages/lagrange_loop/lib`, an archived change's record in its
archived directory."

`coding-loop/FR-351`, `--stale`: "and `--stale` for the set the product's
`loop.rehearsal` step would reject, configured as
`config :lagrange_loop, rehearsal_pending:`, else every open change whose
`rehearsal.txt` records another `packages/lagrange_loop/lib` tree".

#### Scenario: a missing record is derived too {#coding-loop/FR-389/S4}
- **GIVEN** a branch that changes `runner.ex` and names one change with no `rehearsal.txt`, one whose record names an older tree and one archived on the branch with no record
- **WHEN** the derive phase selects what to rehearse
- **THEN** it selects exactly those three, the set `loop.rehearsal` rejects, and the archived one's record is written in its archived directory

## Behavior change?

**YES**

`mix lagrange.loop rehearse --stale` in the Lagrange workspace also
rehearses missing records the step names. A product with no
`rehearsal_pending` keeps today's behaviour.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] contract.yaml (`coding-loop/FR-389/S4`)
- [x] specs/coding-loop/spec.md (FR-389, FR-351 text)
- [x] test: `ops/test/loop_rehearsal_pending_test.exs`, `packages/lagrange_loop/test/lagrange/loop/rehearsal_pending_test.exs` (tagged `coding-loop/FR-266/S1` and `FR-389/S1` until S4 exists)

## Alternatives considered

- A second implementation of the step's selection inside `lagrange_loop`:
  rejected, the two sets would drift; `ops` does not depend on
  `lagrange_loop`, so the workspace config names the step's own function.
- Change the derive script to call a new ops task: rejected, the derive
  stays one command for every product.

## Decision

By: orchestrator, under the owner's standing permission 13
Date: 2026-11-16
Rationale: the derive phase must select what the step rejects, or the proved tree can never pass it; one selection function keeps both sides equal.
