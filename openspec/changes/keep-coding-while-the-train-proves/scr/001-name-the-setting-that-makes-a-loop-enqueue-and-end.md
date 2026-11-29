# SCR-001: `coding-loop/FR-556` switches on "a queue that has proof steps", which nothing in the code names

Status: accepted

Recommended: accept; a loop enqueues and ends when its repository sets `loop: [land: [enqueue: true]]` (default false) and the watch starts the lander (`land: [auto:]`, `coding-loop/FR-598`); S1 and S2 name that setting instead of proof steps.

## Trigger

Signature: spec-gap
Criterion: coding-loop/FR-556
Iterations affected: 0
Cost to date on this criterion: one lane read of the runner and the lander (lane landfix-1125, 2026-11-25)

## Current text

> When the repository's landing queue proves its entries (`coding-loop/FR-155`,
> `coding-loop/FR-454`), a loop whose change has every task done SHALL run no
> finish gate of its own. [...] A repository whose queue has no proof steps SHALL keep the finish gate
> and the waiting land of today.

Scenarios S1 ("a repository whose landing queue has proof steps") and S2 ("a repository whose landing queue has no proof steps").

## Why the loop cannot satisfy it

The lander's finish gate is fixed: `Gatehouse.OpenSpec.Land.Steps.gate_steps/0` returns `[:handback, :prepush]` for every repository (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:27`). No setting and no record says that a queue has proof steps or has none, so S2's repository cannot be built and S1's condition holds for every repository. Read that way, task 1.1 would stop the finish gate (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:579`, `finish_change/3`) of every loop on every host at once, including loops whose repository has no lander started by the watch (`land: [auto: false]`), whose entries would then wait for a person.

The requirement cites `coding-loop/FR-454` for the proof. That requirement belongs to `prove-landings-in-measured-batches`, this change's declared dependency, and none of its 14 tasks is built on main 61469e52a (`git grep -n "FR-454" -- packages/*/lib` finds only `engine/FR-454`, another capability). The proof on the merge tree and its cheap tier therefore do not exist to switch on.

## Fault layer

Spec

## Proposed replacement

> When the repository sets `loop: [land: [enqueue: true]]` (default false) and
> the watch starts its lander (`land: [auto:]`, `coding-loop/FR-598`), a loop
> whose change has every task done SHALL run no finish gate of its own; the
> lander's steps (`coding-loop/FR-155`, and `coding-loop/FR-454` once built)
> prove the entry. [...] A repository without that setting SHALL keep the
> finish gate and the waiting land of today.

S1: "**GIVEN** a repository with `land: [enqueue: true]` and the lander's start on, and a loop whose change `a` has its last task committed". S2: "**GIVEN** a repository without `land: [enqueue: true]`, and the loop of S1".

## Behavior change?

**YES**

Only which repositories take the new finish path: those that set it, not all.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md (the sentences above, S1 and S2's GIVEN lines)
- [ ] design.md D1 (the switch is the setting, not proof steps)
- [ ] tasks.md 1.1 (add `land: [enqueue:]` to `Lagrange.Loop.Config`; the fixture sets it instead of building proof steps)

## Alternatives considered

- Treat every repository's queue as having proof steps. Rejected: every loop on every host changes its finish at once, and a repository whose watch does not start the lander strands its entries.
- Wait until `prove-landings-in-measured-batches` is built and read its batch proof as the switch. Rejected for now: 14 open tasks, and the owner's goal ("development by agents never stops", 2026-11-19) is met by the setting alone, since today's lander already proves the rebased head, whose tree is the merge's.
- Read `land: [proof: :remote]` (`coding-loop/FR-682`) as the switch. Rejected: that setting chooses where the proof runs, not whether the loop waits for it.

## Decision

By: person (running ~/orch/landfix-work/accept.sh of lane landfix-1125)
Date: 2026-11-25
Rationale: accepted as recommended; a loop enqueues and ends only where its repository opts in, so no host changes its finish at once. Spec text replaced; design D1 and task 1.1 follow when the task is built.
