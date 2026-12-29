# SCR-001: a finished branch is lost when its landing gate is red through the harness

Status: accepted

Recommended: accept; a red of the harness lands again, a repair that does not converge hands the branch back with the command that lands it, and a spec conflict archives again on the new base.

## Trigger

Signature: repeat-gap
Criterion: `coding-loop/FR-10240`, `coding-loop/FR-020`
Iterations affected: 1 (loop fbb38e00, change `clone-every-gate-tree-through-one-function`)
Cost to date on this criterion: unknown

## Current text

> The finding of a failed step SHALL be its `gatehouse: red` lines when it has
> any, else its last lines, and never a progress line (`Compiling ...`,
> `Generated ... app`, `==> app`).

> Past `finish_repairs` (default 1) the change SHALL park with an ask naming
> the files or findings

## Why the loop cannot satisfy it

A gate the harness fails prints no `gatehouse: red` line, so its last lines
become the finding: a seat's preamble or a full disk. The watch records
`land_returned` for it, a repair coder is given a finding no edit can answer,
the repair ends `failed`, and the text parks a change only past
`finish_repairs`, never on a repair that fails first. The run then ends
`failed` and its reviewed, archived branch goes to `refs/loop-attic/`. A
conflict in `openspec/specs` takes the same way, though it has a mechanical
answer: archiving again on the base that moved.

## Fault layer

Spec

## Proposed replacement

Add to `coding-loop/FR-10240`:

> A landing whose failed gate step gave a finding of preamble lines only, or
> one the verdict classes name a harness cause, SHALL be queued again at the
> same head, at most twice, with a `requeued` outcome line; an explicit
> enqueue of a head whose last landing failed SHALL write the same line, so
> the lander takes it again (`coding-loop/FR-10394`). After the third such red
> the entry and its lane SHALL stay, and one `train` item for the orchestrator
> SHALL name the branch and the command that lands it.

Add to `coding-loop/FR-020`:

> A repair of the finish or the landing, other than of a review finding, that
> ends `failed`, `stalled` or `refused` SHALL end the run `waiting` with one
> item for the orchestrator naming the branch and, once the change is
> archived, the commands that land it. When the base's merge conflicts in
> `openspec/specs`, the runner SHALL drop the archive commit, rebase the
> change's own commits on the base and archive again, recording
> `archive_redone`; when that fails, the conflict SHALL go to a repair as
> before.

New scenarios: a gate red with the preamble alone lands at the next try; three
such reds open one item and its command lands the branch; a returned landing
whose repair stalls ends `waiting` with the branch and its commands; two
archives that add to one spec land on one base with no repair turn.

## Behavior change?

**YES**

A run that ended `failed` past its review now ends `waiting`, and a harness
red costs up to two more gate runs before anyone is asked.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml (four scenario rows, `packages/lagrange_loop/test/lagrange/loop/land_handoff_test.exs`)
- [ ] specs/coding-loop/spec.md
- [ ] the scenario tags of the four tests, which stand there untagged

## Alternatives considered

- A new outcome `handed_back`. Rejected: the watch already reads an event of
  that name as a reason to start the loop again, and `waiting` already keeps
  the branch from the attic and holds the change on its open item.
- Judge the harness cause inside the lander. Rejected: the verdict classes
  live in `lagrange_loop`, which depends on `gatehouse_openspec`.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: finished and reviewed work was lost to a harness red; two more tries are bounded, a real red still goes to a repair, and the gate itself is not changed. Contained: the landing of coding-loop (standing grant 12).
