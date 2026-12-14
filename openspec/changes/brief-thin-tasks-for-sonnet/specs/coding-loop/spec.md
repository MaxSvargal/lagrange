## ADDED Requirements

### Requirement: `coding-loop/FR-2164` - a thin deep task is briefed before its coder starts

A task is thin when `verification/FR-9146` would warn for it. When the loop picks a thin task tiered `deep`, in a change that is not `critical` and whose tasks name no path of `openspec/guards.txt`, it SHALL first run one `brief` turn on the planner entry with the scout of `coding-loop/FR-2160`, unless `loop: [brief: false]`. The brief turn SHALL run under the planner entry's `max_turns:` and `max_budget_usd:`.

The turn SHALL append to the task's text in `tasks.md` the files, functions and scenario ids the task concerns, and SHALL either change its tier to `standard` or keep `deep` and add `{briefed: REASON}`. Before keeping it, the runner SHALL check that the edit changed only `tasks.md`, only that task's line and indented lines, kept every word the task had, and set a tier of `standard` or `deep`; an edit that fails the check SHALL be discarded and recorded as `brief_rejected` with the reason. A kept edit SHALL stay in the worktree's `tasks.md`, uncommitted, and land with that task's own commit (the task commit of the lane), so the brief adds no commit and the pre-commit gate runs once; the coder turn SHALL launch on the tier read after the edit, and a retry, an escalation or the review SHALL read the briefed text from the worktree or, once committed, from the branch.

A task SHALL NOT be briefed when it carries `{briefed:}`, which an author may also write to keep a thin task `deep` unbriefed, or when it is not thin. A brief turn that fails, is refused, or is rejected SHALL leave the task unchanged and `deep`; a task SHALL be briefed at most twice, after which its coder runs on `deep` without a brief. A briefed `standard` task that later escalates SHALL escalate by `coding-loop/FR-2157` and keep its brief. The tokens of brief turns SHALL be counted in the figures of `coding-loop/FR-2159` under the tier `brief`, and briefed tasks SHALL be shown apart there.

#### Scenario: a thin task becomes standard {#coding-loop/FR-2164/S1}
- **GIVEN** a `coupled` change whose task 2.1 is `{tier: deep}` and says "hold the account per model" with no file and no scenario id, and a brief turn that names `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex` and `coding-loop/FR-2168/S1` and re-tiers it
- **WHEN** the loop picks task 2.1
- **THEN** a `brief` turn on the planner entry runs first, task 2.1's text in `tasks.md` still holds "hold the account per model", names that file and scenario and carries `{tier: standard}`, no commit was made between the brief and the coder turn, and the coder turn launches on the `standard` entry

#### Scenario: a critical change is not briefed {#coding-loop/FR-2164/S2}
- **GIVEN** the same thin `deep` task in a `critical` change
- **WHEN** the loop picks it
- **THEN** no `brief` turn runs and the coder turn launches on the `deep` entry

#### Scenario: a failed brief changes nothing {#coding-loop/FR-2164/S3}
- **GIVEN** a thin `deep` task whose first brief turn ended refused by a usage limit and whose second brief turn failed
- **WHEN** the loop picks it a third time
- **THEN** its text in `tasks.md` is unchanged, no `brief` turn runs, and the coder turn launches on the `deep` entry

#### Scenario: an edit beyond the task is discarded {#coding-loop/FR-2164/S4}
- **GIVEN** a thin `deep` task 2.1 whose brief turn appends to 2.1 and also rewrites the text of task 2.2
- **WHEN** the brief turn ends
- **THEN** `tasks.md` is as before the turn, a `brief_rejected` event names task 2.1, and the coder turn launches on the `deep` entry

### Requirement: `coding-loop/FR-2165` - a review of gate and mechanical tasks runs on the light reviewer

A review whose covered tasks all ran at tier `gate` or `mechanical`, counted by the last tier each task ran at with escalations included, SHALL launch on `loop: [models: [light_reviewer:]]`, default `[model: "sonnet", effort: "medium"]`. A review covering any task of another tier, or of no tier, and the review of any `critical` change SHALL launch on the entry `coding-loop/FR-2157` picks for its highest tier. The configuration SHALL refuse a `light_reviewer` on the same model as the `mechanical` entry, as it refuses a reviewer on the coder's model.

#### Scenario: a mechanical change on sonnet {#coding-loop/FR-2165/S1}
- **GIVEN** a `coupled` change whose tasks are one `mechanical` and one `gate`, and no `light_reviewer` setting
- **WHEN** its review launches
- **THEN** the launch record names `sonnet`/`medium`

#### Scenario: one standard task keeps the reviewer {#coding-loop/FR-2165/S2}
- **GIVEN** a `coupled` change with two `mechanical` tasks and one `standard` task
- **WHEN** its review launches
- **THEN** the launch record names the `standard_reviewer` entry of `coding-loop/FR-2157`, `opus`/`medium` by default

#### Scenario: an escalated mechanical task keeps the reviewer {#coding-loop/FR-2165/S3}
- **GIVEN** a `coupled` change whose two tasks are tiered `mechanical`, one of which escalated and closed on the `standard` entry
- **WHEN** its review launches
- **THEN** the launch record names the `standard_reviewer` entry, not `light_reviewer`
