## ADDED Requirements

### Requirement: `coding-loop/FR-2164` - a thin deep task is briefed before its coder starts

When the loop picks a task tiered `deep` whose text names no repository file path or no scenario id, in a change that is not `critical` and whose tasks name no path of `openspec/guards.txt`, it SHALL first run one turn on the planner entry with the scout of `coding-loop/FR-2160`, unless `loop: [brief: false]`. The turn SHALL append to the task's line in `tasks.md` the files, functions and scenario ids the task concerns, and SHALL either change its tier to `standard` or keep `deep` and add `{briefed: REASON}`. It SHALL NOT remove words from the task, lower a tier below `standard`, or edit any other task. The edit SHALL be committed on the change's branch before the coder turn starts, and the coder turn SHALL launch on the task's tier after the edit. A task that carries `{briefed:}` or names both a file and a scenario id SHALL NOT be briefed. A brief turn that fails or is refused SHALL leave the task unchanged and `deep`.

#### Scenario: a thin task becomes standard {#coding-loop/FR-2164/S1}
- **GIVEN** a `coupled` change whose task 2.1 is `{tier: deep}` and says "hold the account per model" with no file and no scenario id, and a brief turn that names `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex` and `coding-loop/FR-2168/S1` and re-tiers it
- **WHEN** the loop picks task 2.1
- **THEN** a `brief` turn on the planner entry runs first, task 2.1's line in `tasks.md` names that file and scenario and carries `{tier: standard}`, the edit is committed, and the coder turn launches on the `standard` entry

#### Scenario: a critical change is not briefed {#coding-loop/FR-2164/S2}
- **GIVEN** the same thin `deep` task in a `critical` change
- **WHEN** the loop picks it
- **THEN** no `brief` turn runs and the coder turn launches on the `deep` entry

#### Scenario: a failed brief changes nothing {#coding-loop/FR-2164/S3}
- **GIVEN** a thin `deep` task whose brief turn ends refused by a usage limit
- **WHEN** the loop picks it again after the hold lifts
- **THEN** its line in `tasks.md` is unchanged and the loop may brief it again

### Requirement: `coding-loop/FR-2165` - a review of gate and mechanical tasks runs on the light reviewer

A review whose covered tasks are all tiered `gate` or `mechanical` SHALL launch on `loop: [models: [light_reviewer:]]`, default `[model: "sonnet", effort: "medium"]`. A review covering any task of another tier, or of no tier, SHALL launch on the reviewer entry of `coding-loop/FR-2157`. A `critical` change SHALL always use the reviewer entry.

#### Scenario: a mechanical change on sonnet {#coding-loop/FR-2165/S1}
- **GIVEN** a `coupled` change whose tasks are one `mechanical` and one `gate`, and no `light_reviewer` setting
- **WHEN** its review launches
- **THEN** the launch record names `sonnet`/`medium`

#### Scenario: one standard task keeps the reviewer {#coding-loop/FR-2165/S2}
- **GIVEN** a `coupled` change with two `mechanical` tasks and one `standard` task
- **WHEN** its review launches
- **THEN** the launch record names the reviewer entry, `opus`/`medium` by default
