# SCR-001: deployment/FR-457 and FR-458 collide with run-loop-checks-on-a-check-host on main

Status: accepted

Recommended: accept; renumber deployment/FR-457 to deployment/FR-491 and deployment/FR-458 to deployment/FR-492 in this change and in the changes that cite them, wording unchanged.

## Trigger

Signature: contradiction
Criterion: deployment/FR-457, deployment/FR-458
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

> ### Requirement: `deployment/FR-457` - one estate file declares every host and repository
>
> ### Requirement: `deployment/FR-458` - every command finds the same estate and its own repository

## Why the loop cannot satisfy it

Main's approved change `run-loop-checks-on-a-check-host` (8deb97e41)
declares `deployment/FR-454` to `deployment/FR-458` for other
requirements, and its tests and the `lagrange-lane-gate` script already
cite some of them. After main merged into train 1120c,
`openspec.ids.check` in `mix openspec.check` fails: each id is claimed by
two open changes. No implementation can fix a duplicate id; only the
declaring text can, and that text is read-only to the lane.

## Fault layer

Spec

Both changes drew the next free id on separate branches. Main's change
keeps its ids, since it landed first and its tests use them; this change
has no test that cites its ids yet.

## Proposed replacement

> ### Requirement: `deployment/FR-491` - one estate file declares every host and repository
>
> ### Requirement: `deployment/FR-492` - every command finds the same estate and its own repository

Every `deployment/FR-457` in this change's contract.yaml, specs, proposal,
design and tasks becomes `deployment/FR-491`, and every
`deployment/FR-458` becomes `deployment/FR-492`, scenario anchors
included. The proposal's range "adds `deployment/FR-457` to
`deployment/FR-465`" becomes "adds `deployment/FR-459` to
`deployment/FR-465`, `deployment/FR-491` and `deployment/FR-492`".
The changes that cite these ids are renumbered the same way:
`forward-each-mirror-as-declared`,
`raise-a-consumers-pin-after-a-green-platform-main` and
`take-the-mirror-and-seat-from-the-estate`. The ids come from
`mix openspec.id.next deployment`, which reserved them for this branch
(FR-474 to FR-487 are reserved by other branches).

## Behavior change?

**NO**

Only the ids change. Every requirement and scenario keeps its words, and
no test or code in the train cites these ids for this change's
requirements, so what the system does and what grades it are the same.

## Blast radius

contained
Capabilities affected: deployment (loop-host), coding-loop, gates, spec-process, testing (citations only)

## Downstream regeneration required

- [x] contract.yaml
- [x] specs/ (the requirement headers, scenario anchors and the coding-loop citation)
- [x] proposal.md, design.md, tasks.md (id mentions only)
- [x] the citing changes named above

## Alternatives considered

- Renumber main's `run-loop-checks-on-a-check-host` instead: rejected;
  it is on main already, and its tests and the `lagrange-lane-gate`
  script cite its ids, so the edit would reach code and a landed branch.
- Use FR-474 onward, the free ids `openspec.ids.check` printed: rejected;
  `mix openspec.id.next` reports them reserved by other branches.

## Decision

By: person (orchestrator, standing permission item 1)
Date: 2026-11-21
Rationale: Behaviour change NO, blast radius contained. The train side ids collided with main's run-loop-checks-on-a-check-host, which is landed and cited by tests and the lane gate script, so the train side moves to FR-488..492 reserved by openspec.id.next. Downstream edits applied: contract.yaml, specs, proposal, design, tasks and the citing changes.
