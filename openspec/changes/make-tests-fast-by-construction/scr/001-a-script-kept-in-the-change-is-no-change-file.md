# SCR-001: task 2.2 keeps its rewrite script in the change, which the change-files check refuses as no change document

Status: accepted (orchestrator, item 13)

Recommended: run the script from the scratchpad, keep it in history only, and write its command in design.md; behaviour NO.

Covers: openspec/changes/make-tests-fast-by-construction/tasks.md#2.2

## Trigger

Signature: contradiction
Criterion: tasks.md 2.2 against `Gatehouse.OpenSpec.ChangeFiles`
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> 2.2 Rewrite, with a script kept in the change, every module that uses a kit case and passes no `async:` to say `async: false` with no reason, and write the resulting count as the `hygiene_sync_no_reason` row of each package's `test.ceiling`.

## Why the loop cannot satisfy it

The host loop did as the task says and committed
`openspec/changes/make-tests-fast-by-construction/explicit_async.exs`
(1eb411881). `mix gatehouse.openspec.check` then fails in
`Gatehouse.OpenSpec.ChangeFiles`: a one-off script is not a change's
document, grader or evidence, and belongs in the session's scratchpad with
its command written in design.md. The task and the check cannot both hold
while the script stays in the change.

## Fault layer

Task

The task's wording asks for a file the change-files rule forbids. The code
the script wrote is right and stays; only where the script lives changes.

## Proposed replacement

> 2.2 Rewrite, with a one-off script whose command design.md records, every module that uses a kit case and passes no `async:` to say `async: false` with no reason, and write the resulting count as the `hygiene_sync_no_reason` row of each package's `test.ceiling`.

## Behavior change?

**NO**

The rewritten `use` lines and `test.ceiling` rows are the same under both
wordings; only the script's place moves, from the change to history
(`git show 1eb411881:...`) and the scratchpad.

## Blast radius

contained
Capabilities affected: none (task text only)

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/<capability>/spec.md
- [x] tasks.md (2.2's wording and its Verify line)
- [ ] tests for <criterion ids>

## Alternatives considered

Keep the script as evidence under `evidence/`: rejected, because evidence
holds outputs, not the code that produced them, and the check would still
read the script as a one-off.

## Decision

By: orchestrator, under the owner's standing permission 13
Date: 2026-11-19
Rationale: the check's rule for one-off scripts holds for every change; the rewrite it produced is unchanged.
