## ADDED Requirements

### Requirement: `coding-loop/FR-2157` - one table maps a task's tier to its model and effort

`loop: [tiers: [NAME: entry]]` SHALL map a tier to a model entry of `coding-loop/FR-022`, a keyword of such entries by blast radius, or `:runner`; a radius keyword that names only some radii SHALL take the others from that tier's default. The platform defaults SHALL be `gate: :runner`, `mechanical: [model: "haiku", effort: "medium"]`, `standard: [model: "sonnet", effort: "medium"]` and `deep: [model: "opus", effort: "high"]`, and a product's `.gatehouse.exs` SHALL be able to replace any of them. The planner entry SHALL default to `[model: "opus", effort: "high"]`. A coder turn of a tiered task SHALL launch on its tier's entry, whatever `loop: [models: [coder:]]` names; a task with no tier or an unknown one SHALL launch on the radius's coder entry of `coding-loop/FR-022`. `loop: [models: [mechanical:]]` of `coding-loop/FR-1952`, when the product sets it, SHALL stand for the `mechanical` entry; the configuration SHALL no longer give that key a default.

The review of a change SHALL launch on a model other than the one that wrote most of its code, chosen by the highest tier any covered task last ran at: `deep`, or any task with no tier, on the reviewer entry of `coding-loop/FR-022` (today the fallback entry, sonnet, unless a product sets `reviewer:`); `standard` on `loop: [models: [standard_reviewer:]]`, default `[model: "opus", effort: "medium"]` and `effort: "high"` for a `critical` change; `gate` or `mechanical` alone as `coding-loop/FR-2165` sets. Config load SHALL refuse a `standard_reviewer` on the model of the `standard` entry, as it refuses a reviewer on the coder's or planner's model.

A batch SHALL hold tasks of one tier: a task of another tier SHALL end it, and which ready task comes next SHALL stay as the scheduler chooses today. A task whose check failed twice on its tier, counted per task and per tier from the event log so a restart keeps the count, SHALL launch one tier up, `mechanical` to `standard` and `standard` to `deep`, before the `repairs:` limit can end it; the count SHALL not depend on which models the entries name. The short-window fallback of `coding-loop/FR-1877` SHALL apply to `gate` and `mechanical` tasks only, read from the tier, and SHALL never move a task to a dearer model than its tier's. `--model` on `mix lagrange.loop` SHALL replace the model of the `standard` entry and of untiered coder turns only; the planner, the reviewers, the scout, the brief and the `deep` and `mechanical` entries SHALL ignore it. Config load SHALL refuse a tier entry naming a model it does not validate, naming the tier.

#### Scenario: each tier on its entry {#coding-loop/FR-2157/S1}
- **GIVEN** a `coupled` change with tasks tiered `mechanical`, `standard` and `deep`, a task with no tier, and no `tiers:` setting
- **WHEN** the loop launches them
- **THEN** the launch records name `haiku`/`medium`, `sonnet`/`medium`, `opus`/`high`, and the radius's coder entry, configuration loads without an independence error, and the change's review launches on the reviewer entry because a task has no tier

#### Scenario: a standard change gets the opus reviewer {#coding-loop/FR-2157/S5}
- **GIVEN** a `coupled` change whose tasks are tiered `mechanical` and `standard`, and no reviewer settings
- **WHEN** its review launches
- **THEN** the launch record names `opus`/`medium`; with one `deep` task added it names the reviewer entry instead

#### Scenario: a product's override {#coding-loop/FR-2157/S2}
- **GIVEN** `loop: [tiers: [mechanical: [model: "haiku", effort: "low"], deep: [critical: [model: "opus", effort: "max"]]]]`
- **WHEN** a `mechanical` task, a `deep` task of a `critical` change and a `deep` task of a `coupled` change launch
- **THEN** they run on `haiku`/`low`, `opus`/`max` and `opus`/`high` (the `coupled` radius taken from the default), and the other tiers keep their defaults

#### Scenario: batches end at a tier change {#coding-loop/FR-2157/S3}
- **GIVEN** tasks 1.1 and 1.2 `mechanical`, 2.1 `standard`, 2.2 `mechanical`, all ready, and `batch_tasks: 6`
- **WHEN** the loop forms batches
- **THEN** no batch holds tasks of two tiers and 2.1 runs in a batch of its own

#### Scenario: escalation and the operator's model {#coding-loop/FR-2157/S4}
- **GIVEN** a `standard` task whose check failed twice, the loop restarted between the two failures, and a run started with `--model sonnet`
- **WHEN** its next turn launches, a `mechanical` task launches and the planner launches
- **THEN** the first runs on the `deep` entry and the record names both models; the `mechanical` task runs on its own entry and the planner on `opus`/`high`, neither on `--model`

### Requirement: `coding-loop/FR-2158` - a gate task runs with no model turn

For a task of tier `gate` whose entry is `:runner`, the runner SHALL take the backticked commands of its `Verify:` line, or else of its text, and run them only when every one is a `mix` task the checkout defines (`Gatehouse.OpenSpec.Ready.defined/1`) or `openspec validate`, with plain arguments: no `&&`, `;`, pipe, redirection or substitution. It SHALL run them without a shell, in the task's worktree and on the check seat its other gate runs use. When all exit 0 it SHALL tick the task with the commands and their last output lines as its note, commit it through the task commit, and record a `turn` event with zero tokens and role `runner`. When one fails, that SHALL count as one failed check and the runner SHALL launch a coder turn of tier `standard` on the same task with the failing command and its output in the brief. A task that names no command, or any command outside that set, SHALL launch a `mechanical` coder turn, and the runner SHALL record `gate_text` naming what it refused to run.

#### Scenario: green gate commands tick the task {#coding-loop/FR-2158/S1}
- **GIVEN** task 4.1 `{tier: gate}` whose text runs `mix format --check-formatted` and `mix openspec.check`, both green
- **WHEN** the loop reaches it
- **THEN** the task is ticked with both commands in its note, no agent CLI is started, and one `turn` event with role `runner` and 0 tokens is recorded

#### Scenario: a red gate command goes to a model {#coding-loop/FR-2158/S2}
- **GIVEN** the same task with `mix openspec.check` red
- **WHEN** the loop reaches it
- **THEN** a coder turn launches on the `standard` entry with the command and its output in the brief, and the task stays open

#### Scenario: a command outside the set goes to a model {#coding-loop/FR-2158/S3}
- **GIVEN** task 4.1 `{tier: gate}` whose `Verify:` line holds `mix openspec.check` and `rm -rf _build && mix test`
- **WHEN** the loop reaches it
- **THEN** no command runs on the runner, a `gate_text` event names `rm -rf _build && mix test`, and a coder turn launches on the `mechanical` entry

### Requirement: `coding-loop/FR-2159` - token figures per tier

`metrics --tokens` (`coding-loop/FR-2107`) SHALL add the tier and role to each row and, for each tier over its last 20 closed tasks, print the weighted tokens per closed task, the cost per closed task when `turn` events carry `cost`, the first-pass share (closed with no failed check) and the escalations of `coding-loop/FR-2157`. A task SHALL count under the tier it started at. Tier lines and the share of coder turns per model SHALL count turns of role `coder` only; `runner`, `brief`, `scout`, planner and reviewer turns SHALL have lines of their own.

#### Scenario: the tier lines {#coding-loop/FR-2159/S1}
- **GIVEN** closed tasks of tiers `mechanical` and `standard`, one `mechanical` task escalated after two failed checks
- **WHEN** the report is taken
- **THEN** each tier has one line with its weighted tokens per closed task, first-pass share and escalation count, and the escalated task counts once, under `mechanical`

## MODIFIED Requirements

### Requirement: `coding-loop/FR-1952` - a task marked mechanical runs on the mechanical model

A task line of `tasks.md` that carries `{tier: mechanical}` SHALL launch on the `mechanical` entry of `coding-loop/FR-2157`, `"haiku"` by default, or on `loop: [models: [mechanical:]]` when the product sets it, whatever the account window holds. When its check has failed twice, its next turn SHALL launch one tier up, on the `standard` entry of `coding-loop/FR-2157`. The launch record SHALL name the model of each turn. A task without the marker SHALL launch as before, and `coding-loop/FR-1877` SHALL still apply to it.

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
