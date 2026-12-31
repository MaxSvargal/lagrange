# Refuse a task that plans a declared module by hand

## Why
A product that replaces a family of hand-written modules by a declaration still gets new tasks that plan such a module by hand. No check reads the module names of a task, so the work is found in review, after it is written.
`testing/FR-12197` judges the written module by its source (`source_rules: [families:]`); a planned one has no source yet, only a name.

## What Changes
- `openspec: [task_families:]` lists families, each a name and a pattern of module names. A new open task that names an undefined module of a family is a finding with the change, the task and the family.
- The marker `{by hand: FAMILY, REASON}` lets a task write one. `openspec: [task_family_exit:]` sets the word.

## Non-Goals
- No family in this repository's own settings, and no reading of file paths in a task.
- Open tasks the base already holds are not judged.

## Capabilities
### New Capabilities
None.
### Modified Capabilities
- `verification`: `verification/FR-12283` is new.

## Consumers
1. A product with a declared screen family (`../resher`, its change 255, task 1.2): a second mechanism there would copy the reader of tasks.
2. `gatehouse_openspec` itself: the check is one of `Gatehouse.OpenSpec.checks/0`, off until a family is named.

Cost: one check, two settings.
Escape hatch: an empty `task_families:` list, the default.

## Impact
`Gatehouse.OpenSpec.TaskFamilies`, two keys of the `openspec:` section. A project with an `openspec/check.baseline` adds the row of the new check.

## Metric
| metric | now | target | where read |
|---|---|---|---|
| open_tasks_planning_a_declared_module | not counted | 0 new | `mix gatehouse.openspec.check` of the product |
