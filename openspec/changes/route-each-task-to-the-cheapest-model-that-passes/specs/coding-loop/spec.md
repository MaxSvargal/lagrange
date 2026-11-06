## ADDED Requirements

### Requirement: `coding-loop/FR-200` - each orchestrator dispatch names a class, and the class names the model and effort

`ops/routing.tsv` SHALL hold, per dispatch class, a model, an effort, an
optional trial model, a `since` date and the change that last set the
row, for the classes `merge`, `draft`, `gate_fix`, `implement`, `design`
and `review`; a missing file SHALL mean the built-in rows. `mix
gatehouse.dispatch CLASS` SHALL print the class's model and effort, and
SHALL refuse an unknown class naming the known ones. When the row has a
trial model, the command SHALL print the trial model for the dispatch
whose number n, counted from its own `dispatch_choice` events since the
row's `since` date, satisfies `n mod trial_every == 0`, and the row's
model otherwise, and SHALL append a `dispatch_choice` event. A
`PreToolUse` hook on the agent-spawning tool SHALL, for a description
beginning `[class: NAME]` with no `[override: KEY]`, deny a `model` that
is missing or ranks above the row's (or the trial model's on a trial
dispatch) in `dispatch: [tiers:]`, printing a fix line that names the
model and the command; SHALL pass an equal or cheaper model; SHALL pass a
dispatch with an override and count it; SHALL pass a dispatch with no
class with one line naming the classes and count it `unclassified`; SHALL
never compare a model outside `tiers:`; and SHALL pass on any error of its
own. The orchestrator skill SHALL state the marker, the table command and
the override keys in `SKILL.md` and `references/lanes.md`.

#### Scenario: the six classes have rows {#coding-loop/FR-200/S1}
- **GIVEN** no `ops/routing.tsv`
- **WHEN** `mix gatehouse.dispatch` runs for each of `merge`, `draft`, `gate_fix`, `implement`, `design` and `review`, then for `triage`
- **THEN** the first six print a model and an effort, and the last is refused naming the six classes

#### Scenario: a costlier or missing model is refused with its fix {#coding-loop/FR-200/S2}
- **GIVEN** a row `merge` with model `sonnet`, `tiers:` of `haiku`, `sonnet`, `opus`, and dispatch inputs marked `[class: merge]` with model `opus`, with no model, with `sonnet` and with `haiku`
- **WHEN** the hook runs for each
- **THEN** the first two are denied with a line holding `sonnet` and `mix gatehouse.dispatch merge`, and the last two pass

#### Scenario: an override passes and is counted {#coding-loop/FR-200/S3}
- **GIVEN** the row of S2 and a dispatch marked `[class: merge] [override: conflict_hard]` with model `opus`
- **WHEN** the hook runs
- **THEN** it passes and one `override` count with key `conflict_hard` is recorded

#### Scenario: no class passes with a reminder {#coding-loop/FR-200/S4}
- **GIVEN** a dispatch whose description has no class marker and no model
- **WHEN** the hook runs
- **THEN** it passes, emits one line naming the six classes, and one `unclassified` count is recorded

#### Scenario: an unranked model is never compared {#coding-loop/FR-200/S5}
- **GIVEN** the row of S2 and a marked dispatch with model `fable`, which `tiers:` does not list
- **WHEN** the hook runs
- **THEN** it passes and counts the dispatch `unranked`

#### Scenario: the trial model comes every fourth time {#coding-loop/FR-200/S6}
- **GIVEN** a row `draft` with model `sonnet` and trial model `haiku`, `trial_every` of 4, and no `dispatch_choice` events
- **WHEN** `mix gatehouse.dispatch draft` runs eight times
- **THEN** runs 4 and 8 print `haiku` and the others `sonnet`, and eight `dispatch_choice` events exist

#### Scenario: a hook error passes the dispatch {#coding-loop/FR-200/S7}
- **GIVEN** a table file that cannot be parsed
- **WHEN** the hook runs for a marked dispatch
- **THEN** it passes and prints one line naming the file

#### Scenario: the skill states the marker {#coding-loop/FR-200/S8}
- **GIVEN** the skill's `SKILL.md` and `references/lanes.md`
- **WHEN** the plugin test reads them
- **THEN** together they hold `[class:`, `[override:`, `mix gatehouse.dispatch` and the six class names, and no file holds a Cyrillic letter

### Requirement: `coding-loop/FR-201` - every dispatch ends with a class, a model and an outcome

The session ingest of `coding-loop/FR-168` SHALL set on each subagent's
`agent_usage` event the `class` and the `override` key read from the
`[class:` and `[override:` markers in the spawning tool use of its parent,
storing nothing else of the description, and an `outcome`: `failed` when
its hand-back failed or it did not finish, `rework` when it finished and
was resumed or nudged at least once, `accepted` otherwise. The event
SHALL hold, beside the outcome, the model, the input and output tokens,
the tool uses and the duration between its first and last timestamps.
`mix gatehouse.dispatch.mark AGENT accepted|rework|failed --reason KEY`
SHALL append a mark with `KEY` one of `wrong_result`, `incomplete`,
`conflict_left`, `style` and `other`, the latest mark SHALL decide the
outcome every reader reports, and a free-text reason SHALL be refused.
An ingest of unchanged transcripts SHALL add nothing.

#### Scenario: class and override come from the markers {#coding-loop/FR-201/S1}
- **GIVEN** a fixture parent transcript whose spawning tool use has the description `[class: merge] [override: risk] fix the base`, and the subagent's transcript
- **WHEN** the ingest runs
- **THEN** the subagent's `agent_usage` event has class `merge` and override `risk`, and the events file does not contain `fix the base`

#### Scenario: outcomes follow the rule {#coding-loop/FR-201/S2}
- **GIVEN** three finished fixture subagents, one with a text hand-back and no resume, one resumed once, and one whose last message is a tool use only
- **WHEN** the ingest runs
- **THEN** their outcomes are `accepted`, `rework` and `failed`

#### Scenario: the figures are on the event {#coding-loop/FR-201/S3}
- **GIVEN** a fixture subagent with 110 input tokens, 55 output tokens, 4 tool uses, first line at 10:00:00 and last at 10:03:30
- **WHEN** the ingest runs
- **THEN** its event holds model, 110, 55, 4 and a duration of 210000 ms

#### Scenario: the orchestrator's mark decides {#coding-loop/FR-201/S4}
- **GIVEN** the `accepted` subagent of S2
- **WHEN** `mix gatehouse.dispatch.mark` marks it `rework` with reason `wrong_result`, then `failed` with `incomplete`
- **THEN** every reader reports `failed`, and two mark events exist

#### Scenario: free text is refused {#coding-loop/FR-201/S5}
- **WHEN** `mix gatehouse.dispatch.mark A rework --reason "it deleted my file"` runs
- **THEN** it is refused naming the five reason keys, and no event is appended

#### Scenario: an unchanged ingest adds nothing {#coding-loop/FR-201/S6}
- **GIVEN** the result of S1 to S3
- **WHEN** the ingest runs again
- **THEN** the events file is unchanged

### Requirement: `coding-loop/FR-202` - a review compares tiers per class and writes a maintenance draft for one step

`mix gatehouse.dispatch.review` SHALL read the `agent_usage` events with a
class over `dispatch: [window_days:]` and print, per class and model, the
dispatches, the accepted, rework and failed shares, the median tokens in
and out and the list-price USD with its price date. With at least
`min_sample` dispatches at each tier compared it SHALL, per class and in
this order of precedence, propose: `up` when the row's model has a
rework-plus-failed share above `rework_ceiling` and a costlier tier
exists; `end_trial` when the row has a trial model with a sample and its
accepted share is below the row model's less `tolerance`; `adopt` when the
trial model has a sample and its accepted share is at least the row
model's less `tolerance`; `trial` when the row has no trial, its model has
a sample, its rework-plus-failed share is at most `settle_ceiling` and a
cheaper tier exists. The `review` class SHALL be proposed `up` only. A
class under `min_sample` at a tier SHALL print `n of min_sample` and
propose nothing. With `--write` it SHALL create, for each proposal, a
maintenance draft `openspec/changes/route-CLASS-KIND-DATE/` holding
`.openspec.yaml` (`status: draft`, `skip_specs: true`, `origin: agent`,
`blast_radius: contained`), `proposal.md` with the window's figures and
the rule that fired, `tasks.md` and `routing-move.tsv`, at most one per
class and two per run, none for a class that has an open draft, and
SHALL write and commit nothing else. The output SHALL be a function of
the events, the table and the settings.

#### Scenario: a settled class gets a trial {#coding-loop/FR-202/S1}
- **GIVEN** `min_sample` 8, `settle_ceiling` 0.10, a class `merge` at `sonnet` with 10 dispatches, 10 accepted
- **WHEN** the review runs
- **THEN** it proposes `trial` with `haiku` for `merge`, showing 10 of 10 accepted

#### Scenario: a good trial is adopted {#coding-loop/FR-202/S2}
- **GIVEN** a row with model `sonnet`, trial `haiku`, `tolerance` 0.10, `sonnet` at 10 of 10 accepted and `haiku` at 9 of 10
- **WHEN** the review runs
- **THEN** it proposes `adopt` making `haiku` the model

#### Scenario: a failing trial ends {#coding-loop/FR-202/S3}
- **GIVEN** the row of S2 with `haiku` at 6 of 10 accepted
- **WHEN** the review runs
- **THEN** it proposes `end_trial` and names both shares

#### Scenario: rework moves a class up {#coding-loop/FR-202/S4}
- **GIVEN** a class `implement` at `sonnet` with 10 dispatches, 5 rework, 1 failed, `rework_ceiling` 0.30
- **WHEN** the review runs
- **THEN** it proposes `up` to `opus`, and proposes no trial for the class

#### Scenario: too few dispatches propose nothing {#coding-loop/FR-202/S5}
- **GIVEN** a class with 7 dispatches at its model and `min_sample` 8
- **WHEN** the review runs
- **THEN** it prints `7 of 8` for the class and proposes nothing

#### Scenario: review is never moved down {#coding-loop/FR-202/S6}
- **GIVEN** the `review` class at `opus` with 20 dispatches, all accepted
- **WHEN** the review runs
- **THEN** it proposes nothing for `review`

#### Scenario: the draft is a maintenance draft and nothing else changes {#coding-loop/FR-202/S7}
- **GIVEN** the proposal of S1 and a clean tree
- **WHEN** `mix gatehouse.dispatch.review --write` runs
- **THEN** `git status` shows only the new change directory, its metadata reads `skip_specs: true`, `origin: agent` and `status: draft`, it holds no `specs/` and no contract, its `routing-move.tsv` names `merge`, `trial`, `sonnet` and `haiku`, and no commit was made

#### Scenario: the caps hold {#coding-loop/FR-202/S8}
- **GIVEN** three classes with proposals, and an open draft already proposing a move for one of them
- **WHEN** `--write` runs
- **THEN** it writes drafts for two of the other classes at most, none for the class with an open draft, and names the one left over

#### Scenario: the same events give the same review {#coding-loop/FR-202/S9}
- **GIVEN** a fixture events file, table and settings
- **WHEN** the review runs twice
- **THEN** the two outputs are byte-equal

### Requirement: `coding-loop/FR-203` - a routing move is applied only from an approved draft, by a person or a standing rule

`mix gatehouse.dispatch.apply CHANGE` SHALL read the change's
`routing-move.tsv` and rewrite exactly the one row of `ops/routing.tsv`
it names, append a `routing_changed` event with the class, the old and new
values and the change, and commit nothing. It SHALL refuse a change whose
status is not `approved` or `in-progress`, a move whose `from` is not the
table's current value, a missing or malformed move file, and a caller
whose `GATEHOUSE_ACTOR` is `agent` or `runner`. No other command, task
or hook of the gatehouse tooling SHALL write `ops/routing.tsv`, and the
contract guard SHALL refuse an agent's direct edit of it.

#### Scenario: an approved draft moves one row {#coding-loop/FR-203/S1}
- **GIVEN** the approved draft of `coding-loop/FR-202/S1` and the table
- **WHEN** `mix gatehouse.dispatch.apply` runs for it
- **THEN** the `merge` row gains trial model `haiku` and the new change name, the other five rows are unchanged, one `routing_changed` event exists, and nothing is committed

#### Scenario: a draft that is not approved changes nothing {#coding-loop/FR-203/S2}
- **GIVEN** the same draft with status `draft`
- **WHEN** `apply` runs
- **THEN** it is refused naming the status, and the table is unchanged

#### Scenario: stale figures are refused {#coding-loop/FR-203/S3}
- **GIVEN** an approved draft whose move starts from `sonnet`, and a table whose `merge` row now reads `opus`
- **WHEN** `apply` runs
- **THEN** it is refused naming both values, and the table is unchanged

#### Scenario: an agent cannot apply {#coding-loop/FR-203/S4}
- **GIVEN** an approved draft
- **WHEN** `apply` runs with `GATEHOUSE_ACTOR` `agent`, then `runner`
- **THEN** both are refused and the table is unchanged

#### Scenario: nothing else writes the table {#coding-loop/FR-203/S5}
- **GIVEN** the table's hash
- **WHEN** `dispatch`, `dispatch.mark`, `dispatch.review --write`, the session ingest and the hook run over fixtures
- **THEN** the table's hash is unchanged

#### Scenario: a direct edit by an agent is refused {#coding-loop/FR-203/S6}
- **GIVEN** the plugin's contract guard and an edit of `ops/routing.tsv` by a session whose actor is `agent`
- **WHEN** the guard runs
- **THEN** it denies the edit, naming the path and `mix gatehouse.dispatch.apply`
