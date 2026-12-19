## ADDED Requirements

### Requirement: `coding-loop/FR-10305` - the plugin registers an orchestrator client on the client's own machine

The gatehouse-openspec plugin SHALL mark a session an orchestrator client
when the session loads the `lagrange-orchestrator` skill (a `PostToolUse`
of the Skill tool naming it, with or without the plugin's prefix) or
starts as the plugin's `lagrange-orchestrator` agent (a `SessionStart`
whose agent names it), by writing the session's client file
`gatehouse/orchestrator-client-<session>` under the git common directory
of the session's working directory, holding the time of registration, as
`brief --orchestrator` does (`coding-loop/FR-198`). The mark SHALL not
depend on where `brief` runs, on the hand-off settings file or on any
setting; a client file already there SHALL be kept. Any other tool call or
session SHALL write nothing, and the hook SHALL never stop a tool call.

#### Scenario: loading the skill or starting as the agent registers the session {#coding-loop/FR-10305/S1}
- **GIVEN** a checkout with no hand-off settings file and no client file
- **WHEN** one session loads `lagrange-reviewer` and runs a Bash call, a second loads `gatehouse-openspec:lagrange-orchestrator`, a third loads `lagrange-orchestrator`, and a fourth starts with agent `gatehouse-openspec:lagrange-orchestrator`
- **THEN** the first has no client file, each other one has a client file holding an ISO 8601 time, every run emits nothing and exits 0, and the Stop hook blocks the second's asleep stop with the inbox wait (`coding-loop/FR-756`)

### Requirement: `coding-loop/FR-10306` - every compaction of an orchestrator client re-orients it

On every `SessionStart` of source `compact` in an orchestrator client
session, with no setting needed, the plugin's hook SHALL add as
additional context the instruction to, before anything else: load the
`lagrange-orchestrator` skill again with the Skill tool; run `brief
--orchestrator` before any other loop call, through the loop host's MCP
server (`lagrange-loop`) or over ssh where the loop runs on a host; start
the inbox wait `inbox --for orchestrator --wait 600` in the background;
and read the memory index (`MEMORY.md`) and follow its hard rules. The
context SHALL come at each compaction, not once per session. With
`on_compaction: true` the hand-off trigger of `coding-loop/FR-198` SHALL
follow it in the same context. Any other session, and any other source,
SHALL get none.

#### Scenario: every compaction of a client re-orients it, with no setting {#coding-loop/FR-10306/S1}
- **GIVEN** a session registered by `coding-loop/FR-10305` and no hand-off settings file
- **WHEN** it is compacted twice, an unregistered session is compacted, the registered one starts with source `startup`, and then, with `on_compaction: true` exported, it is compacted again
- **THEN** each of its two compactions emits context naming the Skill tool, `brief --orchestrator` before any other loop call, the MCP server or ssh, `inbox --for orchestrator --wait 600` and `MEMORY.md`, and no `handoff`; the other two runs emit nothing; and the last compaction emits the re-orientation and `handoff --reason compaction`

### Requirement: `coding-loop/FR-10307` - a product's operator install enables the plugin and reaches the loop host

`mix gatehouse.openspec.skills --role operator` at project scope SHALL,
for the `claude` agent, enable the plugin `gatehouse-openspec@gatehouse`
at local scope, as the entry `enabledPlugins` of
`.claude/settings.local.json`, recorded, checked and uninstalled like its
other targets, keeping the file's other keys. When the estate located
from the checkout (`deployment/FR-492`) names a host for the checkout's
repository and the estate was not found as the host copy, the
`lagrange-loop` MCP entry of each agent SHALL run `ssh
LOOP_OWNER@ADDRESS 'cd ~/loops/REPO && mix lagrange.loop mcp'`, whether
or not the loop loads locally; otherwise it SHALL stay `mix lagrange.loop
mcp`, written only where the loop loads. The role `loop` SHALL write
neither.

#### Scenario: Claude Code gets the plugin enabled at local scope {#coding-loop/FR-10307/S1}
- **GIVEN** a checkout whose `.claude/settings.local.json` holds only `permissions`
- **WHEN** the operator role installs, checks and uninstalls for `claude`, then the loop role installs for `claude` and `codex` and the operator role for `codex` alone
- **THEN** the install adds `enabledPlugins` with `gatehouse-openspec@gatehouse` true beside `permissions`, the check reports nothing, the uninstall leaves only `permissions`, and the last two runs write no settings file

#### Scenario: a loop host's MCP entry runs the server there over ssh {#coding-loop/FR-10307/S2}
- **GIVEN** the loop host `gate@10.0.0.7` with checkout `~/loops/shop` and no local loop
- **WHEN** the operator role installs for `claude` and `codex`
- **THEN** `.mcp.json` holds `lagrange-loop` as `ssh` with the args `gate@10.0.0.7` and `cd ~/loops/shop && mix lagrange.loop mcp`, and `.codex/config.toml` holds the same command and args

#### Scenario: the estate names the loop host of this checkout's repository {#coding-loop/FR-10307/S3}
- **GIVEN** an estate whose repository `shop` is on host `loop` (owner `gate`, address `10.0.0.7`) and whose repository `lib` has no host
- **WHEN** the loop host is asked for `shop` found by the pointer or the environment, for `shop` found as the host copy, for `lib`, for no repository, for no estate and for an unreadable one
- **THEN** the first two answer `gate@10.0.0.7` and `~/loops/shop`, and every other answers none

## MODIFIED Requirements

### Requirement: `coding-loop/FR-198` - a client can hand off to a fresh session, which resumes from the brief

`mix lagrange.loop handoff --check` and the MCP tool SHALL answer `due:
compaction` when the session reports a compaction and `loop:
[orchestrator: [handoff: [on_compaction:]]]` is true, `due: context`
when the reported context size is at least `context_tokens:`, `due:
landings` when the loop's events show at least `landings:` landings since
the time the session reports as its start, and `due: none` otherwise,
each with its figures, a `nil` setting turning its trigger off. Each
trigger SHALL be off unless the operator's settings turn it on: the
defaults SHALL be `on_compaction: false`, `context_tokens: nil` and
`landings: nil`. `handoff
--reason R --next TEXT` SHALL write the person's `plan` entry
`next:<person>` and print the body's `state-hash:` and one line `resume:
<command>`, where the command starts a fresh agent session in the project
directory whose first prompt names the orchestrator skill and `brief
--orchestrator`. A hand-off SHALL take no lock, refuse no command of any
client and change nothing for another person's client. The next session's
`brief --orchestrator` SHALL print a body whose `state-hash:` equals the
one printed at hand-off if nothing was written since. The gatehouse-openspec
plugin's hook SHALL, in an orchestrator client session (one that has run
`brief --orchestrator`, or one `coding-loop/FR-10305` registered), raise the compaction and context triggers as additional context once per
trigger; SHALL be silent in any other session and after that session's
hand-off; and SHALL never stop a tool call.

#### Scenario: a compaction is due {#coding-loop/FR-198/S1}
- **GIVEN** `on_compaction: true` and a session that reports a compaction
- **WHEN** `handoff --check` runs
- **THEN** it answers `due: compaction`

#### Scenario: context size decides {#coding-loop/FR-198/S2}
- **GIVEN** `context_tokens` of 250000
- **WHEN** `handoff --check` runs with a reported size of 249999, then of 250000, then with `context_tokens: nil`
- **THEN** it answers `due: none`, then `due: context` with both figures, then `due: none`

#### Scenario: a batch of landings is due {#coding-loop/FR-198/S3}
- **GIVEN** `landings: 5`, a session that started at time T, four `landed` events after T and one before T
- **WHEN** `handoff --check` runs, then a fifth `landed` event after T is recorded and it runs again
- **THEN** it answers `due: none`, then `due: landings` showing 5

#### Scenario: the hand-off prints the resume command {#coding-loop/FR-198/S4}
- **GIVEN** `ann`'s session with open `plan` entries
- **WHEN** it runs `handoff --reason compaction --next "land lane x, then ask q2"`
- **THEN** the output ends with the `state-hash:` and one `resume:` line whose command names the project directory and `brief --orchestrator`, and the ledger holds `plan` entry `next:ann`

#### Scenario: the fresh session sees the same picture {#coding-loop/FR-198/S5}
- **GIVEN** the hand-off of S4 and no write since
- **WHEN** a new session runs `brief --orchestrator`
- **THEN** its `state-hash:` equals the one printed at hand-off, and the body lists the `next:ann` entry

#### Scenario: another person's client is untouched {#coding-loop/FR-198/S6}
- **GIVEN** `ann`'s hand-off and `bo`'s session, which has run `brief`
- **WHEN** `bo` runs a ledger write and a decision
- **THEN** both are accepted

#### Scenario: the hook speaks to a client session, once {#coding-loop/FR-198/S7}
- **GIVEN** a fixture transcript whose last assistant line carries 300000 input tokens, the exported settings with `context_tokens` 250000, one session that ran `brief --orchestrator` and one that did not
- **WHEN** the hook runs twice for the first and once for the second
- **THEN** the first's first run emits additional context naming `handoff`, its second run emits nothing, the second session's run emits nothing, and every run exits 0 without a deny

#### Scenario: a source of compact raises the compaction trigger {#coding-loop/FR-198/S8}
- **GIVEN** the exported settings with `on_compaction: true` and the `SessionStart` input with source `compact` for a session that ran `brief --orchestrator`
- **WHEN** the hook runs
- **THEN** it emits additional context naming `handoff --reason compaction` and `brief --orchestrator`

#### Scenario: a transcript the hook cannot read changes nothing {#coding-loop/FR-198/S9}
- **GIVEN** a transcript path that is missing, and one whose last line holds no usage
- **WHEN** the hook runs for a client session
- **THEN** it exits 0 and emits nothing for the context trigger

#### Scenario: the defaults raise no trigger {#coding-loop/FR-198/S10}
- **GIVEN** the default `handoff:` settings and a session that reports a compaction, a context size of 300000 and six landings since its start
- **WHEN** `handoff --check` runs and two tool calls finish in the session
- **THEN** it answers `due: none`, and the hook adds no hand-off trigger (a compaction still re-orients a client, `coding-loop/FR-10306`)

