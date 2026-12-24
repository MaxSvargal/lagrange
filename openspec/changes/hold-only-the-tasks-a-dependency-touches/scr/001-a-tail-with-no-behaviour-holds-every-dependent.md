# SCR-001: gates, a measurement or a person's act left open in a dependency hold every task of its dependents

Status: accepted

Recommended: accept; an open task that by its own mark writes no behaviour holds nothing.

## Trigger

Signature: contradiction
Criterion: verification/FR-9123
Iterations affected: none in a loop; measured on a product's loop, 2026-12-24 12:30Z
Cost to date on this criterion: not a coder cost; 37 of 40 lanes idle under a hold

## Current text

> or when either side's write set is unknown: the task names no path, an open task of the dependency names no path, or the dependency has no open task.

## Why the loop cannot satisfy it

A change ends in tasks that write no behaviour: its gates, a measurement, a
signature. They name no path, or only the change's own folder. By the text
above the first such task makes the dependency's write set unknown, so it
holds every task of every dependent, though all the code they need is on the
base. Only a cited anchor lifted it (`verification/FR-1293`), and most edges
cite none. In that product's tree 23 changes had nothing else left open, and
104 of its 169 approved changes with an open task had a free one.

Each such task already says what it is: `{no-behavior: REASON}` (or the
product's own spelling, read by `Gatehouse.OpenSpec.Tier`), `{person: PATH}`
or `{later: TARGET REASON}`. The rule read only the last.

## Fault layer

Spec. The code did what the text says; the text calls "unknown" what the task
declares.

## Proposed replacement

> An open task of the dependency's tail, one marked `{later:}`, `{person:}` or `{no-behavior: REASON}` with a reason, in every spelling of `spec-process/FR-006`, SHALL hold nothing: a dependency that has tasks and none open but of its tail SHALL be met (`verification/FR-1293`), archived or not; a tail task SHALL NOT make the write set unknown, and an open one SHALL be no evidence for or against a cited requirement. An unmet dependency SHALL hold an open numbered task of the dependent only when [the reasons as now], or when either side's write set is unknown: the task names no path, an open task of the dependency outside its tail names no path, or the dependency has no task.

`verification/FR-1295`, `--chains`: add "and SHALL print the approved changes with a free task".

## Behavior change?

**YES**

A dependent starts while its dependency's gates, measurement or signature is
still open. If those gates then turn red, the fix lands under the dependent, as
any later fix on the base does. Archive, finish and `rule: :archived` keep
reading such a task as open (`DependencyMet.finished?/1` is unchanged).

## Blast radius

contained
Capabilities affected: verification, coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/verification/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for verification/FR-9123 and coding-loop/FR-2104 (`dependency_held_test.exs`, `held_task_start_test.exs`, on this branch)

## Alternatives considered

Have each product move its closing tasks to `{later:}`: rejected, since a gate
run is not deferred work, and every new change would hold its dependents until
someone rewrote the line. Treat any open task that names no path as writing
nothing: rejected, since an unmarked task may write anything (S2 stays).

## Decision

By: orchestrator, under grant 12 of 2026-11-13
Date: 2026-12-25
Rationale: an open task that by its own mark writes no behaviour cannot conflict with a dependent; 37 of 40 lanes stood idle under such holds.
