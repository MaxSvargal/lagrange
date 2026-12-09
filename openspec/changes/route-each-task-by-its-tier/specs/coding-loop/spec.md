## ADDED Requirements

### Requirement: `coding-loop/FR-2157` - one table maps a task's tier to its model and effort

`loop: [tiers: [NAME: entry]]` SHALL map a tier to a model entry of `coding-loop/FR-022`, a keyword of such entries by blast radius, or `:runner`. The platform defaults SHALL be `gate: :runner`, `mechanical: [model: "haiku", effort: "medium"]`, `standard: [model: "sonnet", effort: "medium"]` and `deep: [model: "opus", effort: "high"]`, and a product's `.gatehouse.exs` SHALL be able to replace any of them. The planner entry SHALL default to `[model: "opus", effort: "high"]` and the reviewer entry to `[model: "opus", effort: "medium"]`, with `effort: "high"` for a `critical` change. A coder turn of a tiered task SHALL launch on its tier's entry, whatever `loop: [models: [coder:]]` names; a task with no tier or an unknown one SHALL launch on the radius's coder entry of `coding-loop/FR-022`. `loop: [models: [mechanical:]]` of `coding-loop/FR-1952`, when set, SHALL stand for the `mechanical` entry. A batch SHALL hold tasks of one tier, ending where the next task's tier differs. A task whose check failed twice SHALL launch one tier up, `mechanical` to `standard` and `standard` to `deep`. The short-window fallback of `coding-loop/FR-1877` SHALL apply to `gate` and `mechanical` tasks only, read from the tier. `--model` on `mix lagrange.loop` SHALL replace the model of the `standard` entry only. Config load SHALL refuse a tier entry naming a model it does not validate, naming the tier.

#### Scenario: each tier on its entry {#coding-loop/FR-2157/S1}
- **GIVEN** a `coupled` change with tasks tiered `mechanical`, `standard` and `deep`, a task with no tier, and no `tiers:` setting
- **WHEN** the loop launches them
- **THEN** the launch records name `haiku`/`medium`, `sonnet`/`medium`, `opus`/`high`, and the radius's coder entry, and the change's review launches on `opus`/`medium`

#### Scenario: a product's override {#coding-loop/FR-2157/S2}
- **GIVEN** `loop: [tiers: [mechanical: [model: "haiku", effort: "low"], deep: [critical: [model: "opus", effort: "max"]]]]`
- **WHEN** a `mechanical` task and a `deep` task of a `critical` change launch
- **THEN** the first runs on `haiku`/`low` and the second on `opus`/`max`, and the other tiers keep their defaults

#### Scenario: batches end at a tier change {#coding-loop/FR-2157/S3}
- **GIVEN** tasks 1.1 and 1.2 `mechanical`, 2.1 `standard`, 2.2 `mechanical`, all ready, and `batch_tasks: 6`
- **WHEN** the loop forms batches
- **THEN** it forms three in order: 1.1 and 1.2, then 2.1, then 2.2

#### Scenario: escalation and the operator's model {#coding-loop/FR-2157/S4}
- **GIVEN** a `standard` task whose check failed twice, and a run started with `--model sonnet`
- **WHEN** its next turn launches, and a `mechanical` task launches
- **THEN** the first runs on the `deep` entry and the record names both models; the `mechanical` task runs on its own entry, not on `--model`

### Requirement: `coding-loop/FR-2158` - a gate task runs with no model turn

For a task of tier `gate` whose entry is `:runner`, the runner SHALL run, in the task's worktree and on the check seat its other gate runs use, the commands of its `Verify:` line, or else the backticked `mix` commands of its text. When all exit 0 it SHALL tick the task with the commands and their last output lines as its note and record a `turn` event with zero tokens and role `runner`. When one fails, or the task names no command, it SHALL launch a coder turn of tier `standard` on the same task with the failing command and its output in the brief.

#### Scenario: green gate commands tick the task {#coding-loop/FR-2158/S1}
- **GIVEN** task 4.1 `{tier: gate}` whose text runs `mix format --check-formatted` and `mix openspec.check`, both green
- **WHEN** the loop reaches it
- **THEN** the task is ticked with both commands in its note, no agent CLI is started, and one `turn` event with role `runner` and 0 tokens is recorded

#### Scenario: a red gate command goes to a model {#coding-loop/FR-2158/S2}
- **GIVEN** the same task with `mix openspec.check` red
- **WHEN** the loop reaches it
- **THEN** a coder turn launches on the `standard` entry with the command and its output in the brief, and the task stays open

### Requirement: `coding-loop/FR-2159` - token figures per tier

`metrics --tokens` (`coding-loop/FR-2107`) SHALL add the tier to each row and, for each tier over its last 20 closed tasks, print the weighted tokens per closed task, the first-pass share (closed with no failed check) and the escalations of `coding-loop/FR-2157`.

#### Scenario: the tier lines {#coding-loop/FR-2159/S1}
- **GIVEN** closed tasks of tiers `mechanical` and `standard`, one `mechanical` task escalated after two failed checks
- **WHEN** the report is taken
- **THEN** each tier has one line with its weighted tokens per closed task, first-pass share and escalation count, and the escalated task counts once, under `mechanical`

## MODIFIED Requirements

### Requirement: `coding-loop/FR-1952` - a task marked mechanical runs on the mechanical model

A task line of `tasks.md` that carries `{tier: mechanical}` SHALL launch on the model of `loop: [models: [mechanical:]]`, which SHALL default to `"haiku"`, whatever the account window holds. When its check has failed twice, its next turn SHALL launch one tier up, on the `standard` entry of `coding-loop/FR-2157`. The launch record SHALL name the model of each turn. A task without the marker SHALL launch as before, and `coding-loop/FR-1877` SHALL still apply to it.

#### Scenario: a marked task on sonnet {#coding-loop/FR-1952/S1}
- **GIVEN** a change with task 1.1 marked `{tier: mechanical}` and task 1.2 unmarked, `models: [coder: "opus", mechanical: "sonnet"]`
- **WHEN** the loop launches both
- **THEN** 1.1's launch record names `sonnet` and 1.2's names `opus`

#### Scenario: two failed checks move it to the coder model {#coding-loop/FR-1952/S2}
- **GIVEN** task 1.1 of S1 whose check fails twice, and `tiers: [standard: [model: "opus"]]`
- **WHEN** the loop launches its third turn
- **THEN** the turn runs on `opus`, the `standard` entry, and the record names both models

#### Scenario: haiku by default {#coding-loop/FR-1952/S3}
- **GIVEN** a task marked `{tier: mechanical}` and no `models: [mechanical:]` setting
- **WHEN** the loop launches it
- **THEN** its launch record names `haiku`
