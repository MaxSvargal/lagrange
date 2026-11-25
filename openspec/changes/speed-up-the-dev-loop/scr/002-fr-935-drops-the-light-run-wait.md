# SCR-002: this change's `testing/FR-935` block still makes a light run wait, which the living spec and the code no longer do

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

## Trigger

Signature: contradiction
Criterion: `testing/FR-935`
Iterations affected: 0 (found while drafting `cut-the-prepush-wall-time`)
Cost to date on this criterion: $0.00

## Current text

The living `openspec/specs/testing/spec.md` on `main`, since
`let-light-gate-runs-pass-a-heavy-run` archived (commit `372d78075`),
allows up to `GATEHOUSE_HEAVY_RUNS` heavy runs at a time and ends the
requirement's paragraph with:

```markdown
A light
run, `mix test`, `mix test.affected` without `--gate` and `mix precommit` among them, SHALL start
and finish while a heavy run holds the machine and SHALL NOT wait on one.
```

Its scenarios are S1 to S7, S19 and S20. S8 and S9 are gone.

This change (in-progress) MODIFIES `testing/FR-935` with a block that says
"one at a time", makes a light run wait before it starts and a
`mix precommit` wait before each step, names `GATEHOUSE_HEAVY_YIELD=0`,
and keeps S8 ("a light run waits for a heavy run") and S9 ("a precommit
stops between steps") beside S19 and S20, which contradict them.

## Why the loop cannot satisfy it

Archive replaces the whole requirement with the MODIFIED block, so
archiving this change would bring back the light-run wait and the
one-run limit the living spec dropped, and S8 and S9 would be graded
against code that no longer exists. No implementation can satisfy S8
and S19 together.

Ticked tasks 8.1 and 8.2 implemented the dropped text
(`Gatehouse.HeavyRun.yield/1` called from `Recorder.attach/0` and before
each precommit step, `GATEHOUSE_HEAVY_YIELD=0`). The archived
`let-light-gate-runs-pass-a-heavy-run` (its task 1.1) deleted that
code and its tests. The ticks stay as history; nothing in the tree
implements S8 or S9 now.

## Fault layer

Spec

## Proposed replacement

`specs/testing/spec.md`, the `testing/FR-935` block under `## MODIFIED
Requirements` becomes the living text with one addition this change
owns, the canary run in the heavy list:

```markdown
### Requirement: `testing/FR-935` — heavy runs on one machine take turns

A full run of the test lanes, a push gate, the canary run after a push, a Molecule scenario and a
test's image build SHALL run across every worktree on the machine no more than
`GATEHOUSE_HEAVY_RUNS` at a time (default 1; an unset value, a non-integer or a value below 1 is
1), the next waiting and printing who holds the lock. Inside a run, its container scenarios and
image builds SHALL take turns with each other, so the Docker VM's peak is the largest of them and
not their sum, while its lanes still run side by side. The lock SHALL be held only by the process
doing the work, and the kernel SHALL free it the moment that process dies, with nothing left for
anyone to kill or clean up. A light run, `mix test`, `mix test.affected` without `--gate` and
`mix precommit` among them, SHALL start and finish while a heavy run holds the machine and SHALL
NOT wait on one.
```

followed by the living scenarios S1 to S7, S19 and S20, unchanged.

Kept from this change's block: the canary run after a push in the heavy list.
Dropped: "one at a time" (now `GATEHOUSE_HEAVY_RUNS`), the light-run wait
paragraph, `GATEHOUSE_HEAVY_YIELD=0`, S8 and S9.

## Behavior change?

**NO**

The replacement narrows the block to what the code does on `main`: no
light-run wait, no `yield/1`, a configurable heavy-run count. The only
text beyond the living spec is the canary run, which this change
implemented (the background canary takes the heavy lock).

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] specs/testing/spec.md (the block above)
- [x] contract.yaml: rows `testing/FR-935/S8` and `S9` removed
- [x] proposal.md: the `GATEHOUSE_HEAVY_YIELD` escape hatch, the light-run hold in Impact and Cost, and the Non-Goal line
- [x] design.md: Decision 8 marked superseded; the starvation risk removed
- [ ] tasks.md: none; ticked 8.1 and 8.2 stay as history

## Alternatives considered

- Keep S8 and S9 and restore `yield/1`. Rejected: the owner's archived
  change removed it because light runs waiting behind heavy runs stalled
  agents, and the user rule puts the person's work first.
- Drop the whole block and let the living text stand. Rejected: the
  canary run after a push would then not be named as a heavy run.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; commit 4115b91759 (2026-11-09) already made the FR-935 block the living text plus the canary run, dropped S8 and S9 from contract.yaml, and marked design Decision 8 superseded; only the status was left.
Superseded-by: commit 4115b91759 (Propose cut-the-prepush-wall-time; drop the light-run wait text)
