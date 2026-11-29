# SCR-001: coding-loop/FR-167 names a lane start command that will not exist

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: accept; run `mix gatehouse.openspec.approve pick-the-model-and-effort-by-task-class --reapprove --commit`, which moves `proposed/contract.yaml` over `contract.yaml`.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-167`
Iterations affected: 0 (found in the backlog review of 2026-11-10)
Cost to date on this criterion: $0.00

## Current text

> `mix gatehouse.lane.start` (`coding-loop/FR-151`) SHALL print, for the
> lane's tasks, the model and effort `coding-loop/FR-165` picks for each
> class among them, in one line per class. [...] read from
> `.gatehouse/lane.json` in the lane's git directory, which `lane.start`
> writes.

## Why the loop cannot satisfy it

`mix gatehouse.lane.new NAME [--change CHANGE]` (`testing/FR-1109`)
landed and starts every lane today. The draft
`start-and-hand-back-a-lane-by-command` no longer adds `lane.start` or
`coding-loop/FR-151`, so FR-167 would have to build a second start
command only to print a line.

## Fault layer

Spec

The requirement names the command a lane starts with; the command that
does that is `lane.new`.

## Proposed replacement

> `mix gatehouse.lane.new NAME --change CHANGE` (`testing/FR-1109`) SHALL
> print, for the tasks of CHANGE, the model and effort `coding-loop/FR-165`
> picks for each class among them, in one line per class. [...] which
> `lane.new` writes.

S1 runs `mix gatehouse.lane.new L --change CHANGE`, and S3 names
`mix gatehouse.lane.new`'s model line. Tasks 4.1 and 4.2, the proposal and
the design name `lane.new`. `depends_on` gains
`start-and-hand-back-a-lane-by-command`, which owns the lane report of
`coding-loop/FR-153` that S2 reads.

## Behavior change?

**NO**

The person sees the same thing at the same moment: the command that
starts a lane prints the model line and writes `lane.json`, and the
report records it. Only the command's name changes, to the one in use.
No scenario id changes, so the proposed contract equals the approved one.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] contract.yaml (`proposed/contract.yaml`, ids unchanged)
- [x] specs/coding-loop/spec.md
- [x] tasks.md
- [ ] tests for `coding-loop/FR-167/S1` to `S3` (not written yet)

## Alternatives considered

- Keep `coding-loop/FR-151` in the draft so FR-167 has its command:
  rejected, two commands would start a lane.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; commit e450562d5e (2026-11-10) already names mix gatehouse.lane.new in FR-167, its S1 and S3, tasks 4.1 and 4.2, the proposal and the design, and depends_on holds start-and-hand-back-a-lane-by-command; the scenario ids did not change and no proposed/contract.yaml is left, so no reapproval is due.
Superseded-by: commit e450562d5e (Propose SCR-001: coding-loop/FR-167 prints the model at lane.new)
