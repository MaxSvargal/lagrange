## ADDED Requirements

### Requirement: `coding-loop/FR-176` - a provider is one credential, and a grant gives it to a tenant's loop

The host profile's `providers` SHALL declare each capacity provider with
a name, a kind (`claude_cli`, `codex_cli`, `cursor_cli` or `api`), its
lanes and its grant. A provider SHALL serve a loop only when its grant
names the loop's tenant. At configuration the loop SHALL refuse a
provider whose kind declares no mechanism for an item of the adapter
contract (`model-access/FR-075`, `model-access/FR-076`,
`coding-loop/FR-181`), or whose CLI version no recorded fixture covers,
naming the provider, the kind and the item, and SHALL start when at
least one provider passes. With no `providers` key the loop SHALL serve
from one provider `default` of kind `claude_cli` running as the loop's
account. No output SHALL hold a credential's value.

#### Scenario: two accounts, one project {#coding-loop/FR-176/S1}
- **GIVEN** providers `claude-a` and `claude-b` of kind `claude_cli`, each with 1 lane and granted to `shop`, the loop's `lanes` set to 2, and two changes with an open task each
- **WHEN** `watch` runs
- **THEN** two coder turns run at once, one as the account `claude-a` and one as `claude-b`, and `log` names each turn's provider

#### Scenario: a provider not granted {#coding-loop/FR-176/S2}
- **GIVEN** a provider `codex-x` granted only to `blog`
- **WHEN** the loop of tenant `shop` runs `providers`
- **THEN** `codex-x` shows as not granted to `shop`, and no turn of `shop` runs on it

#### Scenario: a kind that misses an item {#coding-loop/FR-176/S3}
- **GIVEN** a provider `cur-a` whose kind declares no mechanism for keeping MCP servers out, and a provider `claude-a` that passes
- **WHEN** `watch` starts
- **THEN** `status` shows `cur-a` refused naming its kind and the item, turns run on `claude-a`, and with `claude-a` removed `watch` refuses to start naming `cur-a`

#### Scenario: no providers declared {#coding-loop/FR-176/S4}
- **GIVEN** a host profile with no `providers` key and `lanes: 1`
- **WHEN** `providers` runs
- **THEN** it lists one provider `default` of kind `claude_cli` with 1 lane, running as the loop's account

#### Scenario: no secret in the output {#coding-loop/FR-176/S5}
- **GIVEN** a provider of kind `api` whose `key_env` names `KEY_ONE`, set in the loop's environment
- **WHEN** `status --json`, `providers` and `log` run
- **THEN** each names `KEY_ONE` and that it is set, and none holds any part of its value

### Requirement: `coding-loop/FR-177` - the runner picks a provider before each turn by a fixed rule

Before each turn the runner SHALL keep a started batch on the provider
of its first turn, and otherwise SHALL pick, among the providers granted
to the tenant that placement allows (`coding-loop/FR-180`), that map the
role's model and that are neither held nor full, the first by placement
order, then by the lowest share of their weekly allowance used, then by
name, with an uncalibrated provider after every calibrated one. With no
candidate the turn SHALL wait, and `status` SHALL name each provider's
reason. Each batch SHALL start a fresh session, and no harness process
SHALL remain after its batch. On a `:quota` refusal whose reset is later
than `switch_after` or unnamed, the batch SHALL end without counting the
turn against a repair bound, keep the worktree's diff, and start its
remaining tasks in a fresh session on the next pick.

#### Scenario: a batch stays on its provider {#coding-loop/FR-177/S1}
- **GIVEN** a batch whose first turn ran on `claude-b`, and `claude-a` free with less of its week used
- **WHEN** the batch's first check fails and its repair turn starts
- **THEN** the repair resumes the batch's session on `claude-b`

#### Scenario: the order among free providers {#coding-loop/FR-177/S2}
- **GIVEN** no placement, `claude-a` at 40% of its week, `claude-b` at 10%, and `claude-c` uncalibrated
- **WHEN** a new batch starts
- **THEN** it runs on `claude-b`, and with `claude-b` full on `claude-a`, and with both full on `claude-c`

#### Scenario: no candidate {#coding-loop/FR-177/S3}
- **GIVEN** `claude-a` held for `:quota` until 18:00 and `codex-a` with its lane busy
- **WHEN** a batch is ready to start
- **THEN** it waits, and `status` names `claude-a` held until 18:00 and `codex-a` full

#### Scenario: a short limit waits {#coding-loop/FR-177/S4}
- **GIVEN** `switch_after` of 15 minutes and a batch on `claude-a`
- **WHEN** its turn is refused for `:quota` with a reset in 10 minutes
- **THEN** the batch waits and resumes the same session on `claude-a` at the reset, with its repair count unchanged

#### Scenario: a long limit moves the batch {#coding-loop/FR-177/S5}
- **GIVEN** `switch_after` of 15 minutes, a batch of three tasks on `claude-a` whose first task is ticked, and `codex-a` free
- **WHEN** the second task's turn is refused for `:quota` with a reset in 5 hours
- **THEN** the batch ends with its diff still in the worktree and its repair count unchanged, and the second and third tasks start a fresh session on `codex-a` whose first prompt holds the handoff and a check of the current tree

#### Scenario: no coder process between batches {#coding-loop/FR-177/S6}
- **GIVEN** a batch that finished on `claude-a`
- **WHEN** the next batch of the same change starts
- **THEN** it starts a new session, and no harness process of the first batch is running

#### Scenario: the same inputs, the same pick {#coding-loop/FR-177/S7}
- **GIVEN** any set of provider rows, placements and roles
- **WHEN** the pick runs twice on the same inputs
- **THEN** it returns the same provider, never one that is held, full, not granted or not allowed by placement

### Requirement: `coding-loop/FR-178` - each provider has its own lanes and its own holds

A turn SHALL start only with room in both the loop's `lanes` and its
provider's lanes. `limits PROVIDER N` SHALL set a provider's lanes, and a
lowered limit SHALL NOT cut short a turn in progress. A `:quota` or
`:rate_limit` refusal SHALL hold only the provider that met it, and
`pause --provider` and `resume --provider` SHALL hold and release one
provider. With one provider the loop SHALL behave as
`coding-loop/FR-012` and `coding-loop/FR-013` state.

#### Scenario: one spent, one serving {#coding-loop/FR-178/S1}
- **GIVEN** `claude-a` and `claude-b`, each with 1 lane, and three changes with an open task
- **WHEN** a turn on `claude-a` is refused for `:quota` with a reset at 18:00
- **THEN** `claude-a` is held until 18:00, turns keep starting on `claude-b`, and the orchestrator's inbox holds one notice naming `claude-a` and 18:00

#### Scenario: a provider's lanes lowered {#coding-loop/FR-178/S2}
- **GIVEN** `claude-a` with 2 lanes and two turns running on it
- **WHEN** a person runs `limits claude-a 1`
- **THEN** both turns complete, and the next turn on `claude-a` starts only when one is left running

#### Scenario: a provider paused by hand {#coding-loop/FR-178/S3}
- **WHEN** a person runs `pause --provider claude-b`
- **THEN** no new turn starts on `claude-b`, its running turn completes, `status` names the pause and its setter, and `resume --provider claude-b` lets turns start again

### Requirement: `coding-loop/FR-179` - the week is kept and paced per provider

The weekly ledger of `coding-loop/FR-060` SHALL key each row by week,
provider and model, and calibration, forecast and pace SHALL run per
provider with its own `plan`, `weekly_tokens`, `weekly_turns` and
`reserve`. A turn of a kind that declares usage `:not_reported` SHALL be
recorded as a turn with no token figures and counted against the
provider's `weekly_turns`, and the loop SHALL NOT estimate its tokens. A
provider with no allowance and no calibration SHALL show as unpaced.

#### Scenario: two weeks apart {#coding-loop/FR-179/S1}
- **GIVEN** `claude-a` at 80% of its week and `claude-b` at 10%, each calibrated
- **WHEN** `status` runs
- **THEN** it shows each provider's use and forecast apart, and the pace slows starts only on `claude-a`

#### Scenario: a kind that reports no usage {#coding-loop/FR-179/S2}
- **GIVEN** a provider `cur-a` whose kind declares `:not_reported` and `weekly_turns: 200`
- **WHEN** 50 turns end on it this week
- **THEN** its ledger shows 50 turns of 200 and no token figures, and no other provider's week is marked incomplete

#### Scenario: no allowance {#coding-loop/FR-179/S3}
- **GIVEN** a provider with no `weekly_tokens`, no `weekly_turns` and no calibration
- **WHEN** `providers` runs
- **THEN** it shows the provider unpaced with its turns this week, and only its lanes and holds bound it

### Requirement: `coding-loop/FR-180` - placement may pin a role to kinds or providers

`loop: [placement:]` SHALL let each role name the kinds or providers it
may run on, in order. `reviewer_apart:` SHALL default to `false`; set to
`:provider` or `:kind`, the reviewer of a batch SHALL run on a provider,
or a kind, other than the batch's coder, and SHALL wait, naming the
setting, when none is free. A placement naming a provider the profile
does not declare SHALL refuse `run` and `watch` at start, naming it.

#### Scenario: a role pinned to a kind {#coding-loop/FR-180/S1}
- **GIVEN** `placement: [planner: [kinds: [:claude_cli]]]` and free providers of kinds `claude_cli` and `codex_cli`
- **WHEN** a planner turn starts
- **THEN** it runs on the `claude_cli` provider

#### Scenario: the reviewer apart {#coding-loop/FR-180/S2}
- **GIVEN** `reviewer_apart: :provider`, a batch coded on `claude-a`, and `claude-a` and `claude-b` free
- **WHEN** the batch's reviewer starts
- **THEN** it runs on `claude-b`

#### Scenario: apart with no other provider {#coding-loop/FR-180/S3}
- **GIVEN** `reviewer_apart: :kind` and only `claude_cli` providers granted
- **WHEN** a reviewer is due
- **THEN** it waits, and `status` names `reviewer_apart`

#### Scenario: the default {#coding-loop/FR-180/S4}
- **GIVEN** no `reviewer_apart` setting, a batch coded on `claude-a`, and only `claude-a` free
- **WHEN** the reviewer is due
- **THEN** it runs on `claude-a`

#### Scenario: an unknown provider {#coding-loop/FR-180/S5}
- **GIVEN** `placement: [coder: [providers: ["claude-z"]]]` and no provider `claude-z`
- **WHEN** `watch` starts
- **THEN** it refuses naming `claude-z`, and no run starts

### Requirement: `coding-loop/FR-181` - each kind loads the role's skill in its own format from the one source

Before a session the kind SHALL render the role's skill
(`coding-loop/FR-144`) from the shipped skill source into the format its
harness reads, outside the change's tracked files, and SHALL write it
again only when the source's hash differs from the one it was rendered
from. The session's first run event SHALL name the skill, the source's
SHA-256 and the rendered file's SHA-256.

#### Scenario: a Codex coder {#coding-loop/FR-181/S1}
- **GIVEN** a coder batch picked onto a provider of kind `codex_cli`
- **WHEN** its session starts
- **THEN** the provider's `AGENTS.md` holds the coder skill rendered from the source, and the first run event names the skill, the source hash and the rendered hash

#### Scenario: nothing to commit {#coding-loop/FR-181/S2}
- **GIVEN** a skill rendered into the worktree for a kind that reads it there
- **WHEN** the coder's session ends
- **THEN** `git status` of the worktree shows no rendered skill file

#### Scenario: the source moves {#coding-loop/FR-181/S3}
- **GIVEN** a rendered skill, and the source's skill changed since
- **WHEN** the next session on that provider starts
- **THEN** the skill is rendered again, and the first run event names the new source hash

#### Scenario: an API turn {#coding-loop/FR-181/S4}
- **GIVEN** a reviewer turn picked onto a provider of kind `api`
- **WHEN** it starts
- **THEN** its system prompt begins with the reviewer skill's text, and the first run event names both hashes

### Requirement: `coding-loop/FR-182` - the orchestrator sees each provider and sets its lanes within its bound

`providers`, as a subcommand and an MCP tool, SHALL list each provider
with its kind, account, lanes busy and limit, state (free, busy, held
until a time, paused, or refused with its item), week use against its
allowance or turns, and forecast. The orchestrator SHALL be allowed
`tune PROVIDER.lanes N` up to the provider's `lanes_max`, recorded as a
run event, and SHALL be refused past it, naming the bound and that
widening it is the person's edit of the host profile.

#### Scenario: the pool at a glance {#coding-loop/FR-182/S1}
- **GIVEN** `claude-a` busy on 2 of 2 lanes at 40% of its week, and `codex-a` held for `:quota` until 18:00
- **WHEN** the orchestrator calls `providers`
- **THEN** it reads `claude-a` busy 2 of 2 at 40% with its forecast, and `codex-a` held until 18:00

#### Scenario: within the bound {#coding-loop/FR-182/S2}
- **GIVEN** `claude-a` with 2 lanes and `lanes_max: 3`
- **WHEN** the orchestrator runs `tune claude-a.lanes 3`
- **THEN** `claude-a` takes a third turn at once, and `log` records the change with `orchestrator` as its actor

#### Scenario: past the bound {#coding-loop/FR-182/S3}
- **GIVEN** the provider of S2
- **WHEN** the orchestrator runs `tune claude-a.lanes 4`
- **THEN** it is refused naming `lanes_max` 3 and the host profile, and the lanes stay 2
