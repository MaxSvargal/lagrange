## ADDED Requirements

### Requirement: `coding-loop/FR-200` - an orchestrator dispatch class is an entry of the class table, and one command prints its model

A dispatch class SHALL be one of `merge`, `draft`, `gate_fix`,
`implement`, `design` and `review`, and SHALL be routed when
`loop: [models: [classes:]]` (`coding-loop/FR-165`) holds a key of its
name, whose entry SHALL be accepted at config load with `radii: []` and
SHALL then resolve for no loop task. The arms of a routed dispatch class
SHALL be its entry's model, first, then the models listed under
`loop: [route: [dispatch_arms: [CLASS: [...]]]]`, each with the provider
kind `claude_cli`. `mix lagrange.loop dispatch CLASS [--radius R]` SHALL
print `model:` and `effort:`: for a routed class, the arm that the choice
of `coding-loop/FR-173` gives for the cell of role `dispatch`, no blast
radius and that class, with its step (`explore`, `measured` or
`placement`), the entry's effort for the entry's model and the `contained`
coder effort for another arm; for `--radius critical`, the coder entry of
`coding-loop/FR-022` for `critical`, with no exploration; for a class with
no key in `classes:`, the line `unrouted: CLASS has no entry` and the
session's own model; and for any other name, a refusal naming the six
classes. A routed choice SHALL append a `dispatch_choice` event with the
class, the arm, the step and the arms' samples and costs, and replaying
the recorded events SHALL give the same choice. The repository's loop
settings SHALL name entries for `merge`, `draft` and `gate_fix` and for
no other dispatch class.

#### Scenario: an entry with no radii is accepted and never used by a task {#coding-loop/FR-200/S1}
- **GIVEN** settings with `classes: [merge: [model: M1, effort: :low, radii: []]]` and a `coupled` change with a task marked `{class: merge}`
- **WHEN** the loop loads its settings and runs the task
- **THEN** the settings load, and the task's coder session runs on its radius's entry of `coding-loop/FR-022`

#### Scenario: a routed class prints its entry {#coding-loop/FR-200/S2}
- **GIVEN** the settings of S1 and no `dispatch_arms:`
- **WHEN** `mix lagrange.loop dispatch merge` runs
- **THEN** it prints `model: M1`, `effort: low` and the step `placement`, and one `dispatch_choice` event exists

#### Scenario: a measured cheaper arm is chosen {#coding-loop/FR-200/S3}
- **GIVEN** the settings of S1 with `dispatch_arms: [merge: [M2]]`, M1 preferred at a cost of 3.0 per accepted dispatch and M2 measured at 2.0 (`coding-loop/FR-203`), and a start that is not an exploration
- **WHEN** `mix lagrange.loop dispatch merge` runs
- **THEN** it prints `model: M2`, effort as the `contained` coder entry gives it, and the step `measured`

#### Scenario: an unmeasured arm is explored on the cadence {#coding-loop/FR-200/S4}
- **GIVEN** the settings of S3, M2 with 3 finished dispatches, and `explore_share: 0.1`
- **WHEN** the command runs ten times
- **THEN** nine runs print M1 and the tenth prints M2 with the step `explore`

#### Scenario: a critical change never explores and ignores the class {#coding-loop/FR-200/S5}
- **GIVEN** the settings of S3 and a `critical` coder entry M3
- **WHEN** `mix lagrange.loop dispatch merge --radius critical` runs ten times
- **THEN** every run prints M3, and no `dispatch_choice` event names `explore`

#### Scenario: a class without an entry is unrouted {#coding-loop/FR-200/S6}
- **GIVEN** the settings of S1
- **WHEN** `mix lagrange.loop dispatch design` runs
- **THEN** it prints `unrouted: design has no entry`, exits 0 and appends no event

#### Scenario: an unknown class is refused {#coding-loop/FR-200/S7}
- **WHEN** `mix lagrange.loop dispatch triage` runs
- **THEN** it is refused naming the six classes, and no event is appended

#### Scenario: the choice replays {#coding-loop/FR-200/S8}
- **GIVEN** the recorded `dispatch_choice` events of a day with 30 choices across three classes
- **WHEN** each choice is recomputed from the events before it
- **THEN** every recomputed arm equals the recorded one

#### Scenario: the repository names only the mechanical classes {#coding-loop/FR-200/S9}
- **GIVEN** the repository's loop settings
- **WHEN** a settings test loads them
- **THEN** `classes:` holds `merge`, `draft` and `gate_fix` with `radii: []`, and holds none of `implement`, `design` and `review`

### Requirement: `coding-loop/FR-201` - a hook warns when a dispatch has no class, no model or an off-table model, and never blocks

A `PreToolUse` hook `dispatch-model.sh` on the agent-spawning tool SHALL
read the class from a description that begins `[class: NAME]`. For a
routed class (`coding-loop/FR-200`) it SHALL add one line of context,
naming the class, the arms and `mix lagrange.loop dispatch NAME`, when the
call has no `model` or a `model` that is not an arm of the class. For a
description with no class marker it SHALL add one line naming the six
classes. It SHALL stay silent for a routed class whose model is an arm,
and for a class with no entry. It SHALL append a `dispatch_warned` event
holding only the kind (`no_model`, `off_arm` or `unclassified`) and the
class; print no `deny` and exit 0 in every case, including its own errors;
read the entries and arms from the settings copy that
`session-start.sh` exports; and print nothing when `dispatch: [warn:]` is
`false`. The orchestrator skill's `SKILL.md` and `references/lanes.md`
SHALL state the marker, the command and that the hook warns.

#### Scenario: a missing model warns {#coding-loop/FR-201/S1}
- **GIVEN** a routed class `merge` with arm M1 and a dispatch input marked `[class: merge]` with no `model`
- **WHEN** the hook runs
- **THEN** it prints one JSON object whose context line names `merge`, `M1` and `mix lagrange.loop dispatch merge`, and exits 0

#### Scenario: an off-table model warns {#coding-loop/FR-201/S2}
- **GIVEN** the class of S1 and a dispatch marked `[class: merge]` with model `opus`
- **WHEN** the hook runs
- **THEN** it prints one context line naming `opus` and the arm M1, and exits 0

#### Scenario: an arm passes silently {#coding-loop/FR-201/S3}
- **GIVEN** the class of S1 with `dispatch_arms: [merge: [M2]]` and dispatches marked `[class: merge]` with models M1 and M2
- **WHEN** the hook runs for each
- **THEN** it prints nothing for either and exits 0

#### Scenario: no class is a reminder {#coding-loop/FR-201/S4}
- **GIVEN** a dispatch whose description has no class marker
- **WHEN** the hook runs
- **THEN** it prints one line naming the six classes, appends one `unclassified` event, and exits 0

#### Scenario: a class without an entry is silent {#coding-loop/FR-201/S5}
- **GIVEN** a dispatch marked `[class: design]` with no model, and no `design` entry
- **WHEN** the hook runs
- **THEN** it prints nothing and appends no event

#### Scenario: a warning is never a block {#coding-loop/FR-201/S6}
- **GIVEN** the inputs of S1, S2 and S4, and an unreadable settings copy
- **WHEN** the hook runs for each
- **THEN** every exit code is 0, no output holds `deny`, and the unreadable copy prints nothing

#### Scenario: the event holds a kind and a class {#coding-loop/FR-201/S7}
- **GIVEN** the input of S2 whose description also holds `SECRET-TEXT-42`
- **WHEN** the hook runs
- **THEN** the events file holds one `dispatch_warned` event with kind `off_arm` and class `merge` and does not contain `SECRET-TEXT-42`

#### Scenario: the hook can be silenced {#coding-loop/FR-201/S8}
- **GIVEN** `.gatehouse.exs` with `dispatch: [warn: false]` and the input of S1
- **WHEN** the hook runs
- **THEN** it prints nothing and appends no event

#### Scenario: the skill states the marker {#coding-loop/FR-201/S9}
- **GIVEN** the skill's `SKILL.md` and `references/lanes.md`
- **WHEN** the plugin test reads them
- **THEN** together they hold `[class:`, `mix lagrange.loop dispatch`, the six class names and the words `warns`, and no file holds a Cyrillic letter

### Requirement: `coding-loop/FR-202` - every classified dispatch ends with a class and an outcome

The session ingest of `coding-loop/FR-168` SHALL set on each subagent's
`agent_usage` event the `class` read from the `[class:` marker in the
spawning tool use of its parent, storing nothing else of the description,
and an `outcome`: `failed` when its hand-back failed or it did not
finish, `rework` when it finished and was resumed or nudged at least
once, `accepted` otherwise. `mix gatehouse.dispatch.mark AGENT
accepted|rework|failed --reason KEY` SHALL append a mark with `KEY` one
of `wrong_result`, `incomplete`, `conflict_left`, `style` and `other`;
the latest mark SHALL decide the outcome every reader reports; and a
free-text reason SHALL be refused. An ingest of unchanged transcripts
SHALL add nothing.

#### Scenario: the class comes from the marker {#coding-loop/FR-202/S1}
- **GIVEN** a fixture parent transcript whose spawning tool use has the description `[class: merge] fix the base`, and the subagent's transcript
- **WHEN** the ingest runs
- **THEN** the subagent's `agent_usage` event has class `merge`, and the events file does not contain `fix the base`

#### Scenario: outcomes follow the rule {#coding-loop/FR-202/S2}
- **GIVEN** three finished fixture subagents, one with a text hand-back and no resume, one resumed once, and one whose last message is a tool use only
- **WHEN** the ingest runs
- **THEN** their outcomes are `accepted`, `rework` and `failed`

#### Scenario: an unmarked dispatch has no class {#coding-loop/FR-202/S3}
- **GIVEN** a fixture subagent whose spawning description has no marker
- **WHEN** the ingest runs
- **THEN** its `agent_usage` event holds no class, and `coding-loop/FR-168`'s fields are as before

#### Scenario: the orchestrator's mark decides {#coding-loop/FR-202/S4}
- **GIVEN** the `accepted` subagent of S2
- **WHEN** `mix gatehouse.dispatch.mark` marks it `rework` with reason `wrong_result`, then `failed` with `incomplete`
- **THEN** every reader reports `failed`, and two mark events exist

#### Scenario: free text is refused {#coding-loop/FR-202/S5}
- **WHEN** `mix gatehouse.dispatch.mark A rework --reason "it deleted my file"` runs
- **THEN** it is refused naming the five reason keys, and no event is appended

#### Scenario: an unchanged ingest adds nothing {#coding-loop/FR-202/S6}
- **GIVEN** the result of S1 and S2
- **WHEN** the ingest runs again
- **THEN** the events file is unchanged

### Requirement: `coding-loop/FR-203` - classified dispatches are finished tasks of the measured table

`Lagrange.Loop.Route` SHALL count each `agent_usage` event with a class
and an outcome, read from the project's events file, as a finished task
of the cell of role `dispatch`, no blast radius and that class, on the arm
of provider kind `claude_cli` and the event's model, accepted when its
outcome is `accepted`. The spend of the task SHALL be the event's tokens
weighted as `coding-loop/FR-060` weights a turn. The table of
`coding-loop/FR-172` and `coding-loop/FR-174`, in `status`, `metrics
--json` and the `metrics` tool, SHALL then hold for such a cell the
tasks, the accepted tasks, the first-pass share (the accepted share), the
tokens per task and the cost per accepted task, and SHALL show `-` for
repairs and reviewer rejections. A dispatch with no outcome yet, or with
no class, SHALL be in no cell.

#### Scenario: accepted dispatches give a cost {#coding-loop/FR-203/S1}
- **GIVEN** an events file with 8 classified `merge` dispatches on M1, all `accepted`, spending 16 weighted units in all
- **WHEN** the table is computed
- **THEN** the cell `dispatch`/`merge` shows arm M1 with 8 tasks, 8 accepted, a first-pass share of 100 and a cost of 2.0 per accepted task

#### Scenario: rework and failure are charged and not accepted {#coding-loop/FR-203/S2}
- **GIVEN** 10 `merge` dispatches on M2, 6 `accepted`, 3 `rework` and 1 `failed`, spending 24 weighted units in all
- **WHEN** the table is computed
- **THEN** M2 shows 10 tasks, 6 accepted, a first-pass share of 60 and a cost of 4.0 per accepted task

#### Scenario: an unfinished or unclassified agent is in no cell {#coding-loop/FR-203/S3}
- **GIVEN** a classified subagent with no outcome yet and a finished subagent with no class
- **WHEN** the table is computed
- **THEN** neither is in any cell

#### Scenario: fields that mean nothing are dashes {#coding-loop/FR-203/S4}
- **GIVEN** the cell of S1
- **WHEN** `status` runs
- **THEN** the row shows `-` for repairs and for reviewer rejections

#### Scenario: the chat reads the same table {#coding-loop/FR-203/S5}
- **GIVEN** the cell of S1
- **WHEN** a chat calls the `metrics` tool
- **THEN** its row for the cell equals the one `metrics --json` prints, and the figures a `dispatch_choice` event names equal the table's at that time

#### Scenario: a mark changes the table {#coding-loop/FR-203/S6}
- **GIVEN** the table of S1 and one of its dispatches marked `failed`
- **WHEN** the table is computed again
- **THEN** the cell shows 7 accepted and a cost of about 2.29 per accepted task
