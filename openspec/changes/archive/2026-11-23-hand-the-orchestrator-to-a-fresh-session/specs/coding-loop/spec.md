## ADDED Requirements

### Requirement: `coding-loop/FR-196` - the orchestrator's notes live in the loop database, and one command prints the same picture to every client

The loop database SHALL hold an orchestrator ledger shared by every
client of a project: entries keyed by project, kind and key, with kind
one of `lane`, `merge`, `decision` and `plan`, a state from the kind's
set (`lane`: `running`, `handed_back`, `landed`, `parked`; `merge`:
`queued`, `merging`, `landed`, `conflict`; `plan`: `open`, `done`;
`decision`: none), a text of at most 280 characters, a small `data` map,
the writing person, a `rev` and times. `mix lagrange.loop ledger
put|done|list` and the MCP tool `ledger` SHALL write and read it; an
unknown kind or state, or a longer text, SHALL be refused naming the
limit; a `decision` SHALL NOT be edited after it is written. `mix
lagrange.loop brief --orchestrator` and the MCP tool `brief` SHALL print,
in this order, a header (project, base sha, the settings the cycle uses
with a hash, and the `rev` of each steerable subject of
`coding-loop/FR-207`), the loops and lanes, the merge queue, the items
that wait on a decision with their addressee, age and, when they carry
one, recommended answer, the open notices and digests, which wait on no
decision, the holds and the budget block, and the open
`plan` entries with the latest decisions, ending with a `state-hash:`
line over the body. The body SHALL be a pure function of the database and
the base ref: rows sort by stored times and keys, the body holds no
current time and nothing about who asks or how many clients are
connected, and two runs with no write between them SHALL print the same
bytes whoever runs them and whenever the client joined. The body SHALL
NOT exceed `loop: [orchestrator: [brief_bytes:]]`: past it each section
SHALL drop its oldest rows and end with `+N more: <command>`, except
items that wait and open `plan` entries, which SHALL stay and make the
brief say it is over the cap. A line outside the hashed body SHALL name
the people who acted within `presence_minutes` with the age of their last
act, read from events. The brief SHALL read the database and the base ref
and open no file of the worktree.

#### Scenario: another person's notes are in the brief {#coding-loop/FR-196/S1}
- **GIVEN** `ann` wrote a `lane` entry `x` in state `running`, a `decision` with its reason and a `plan` entry, then ended her session
- **WHEN** `bo` runs `brief --orchestrator` from a new session
- **THEN** the brief lists lane `x` running, the decision with its reason and the plan entry, each marked as written by `ann`, with no chat transcript read

#### Scenario: the picture survives a restart {#coding-loop/FR-196/S2}
- **GIVEN** a database with entries of all four kinds, two loops and waiting items, and the output of `brief --orchestrator`
- **WHEN** the loop's processes are stopped and started again and `brief --orchestrator` runs once more with no write between
- **THEN** the two bodies are byte-equal and their `state-hash:` lines are equal

#### Scenario: a client that joins mid-run sees what an old one sees {#coding-loop/FR-196/S3}
- **GIVEN** a run in progress and client `ann`, connected from the start, whose last `brief` is a minute old
- **WHEN** client `bo` joins and both run `brief --orchestrator` with no write between, and then the loop lands a task and both run it again
- **THEN** the two bodies are byte-equal and the two `state-hash:` lines are equal in each pair, and the second pair differs from the first

#### Scenario: presence stays outside the hashed body {#coding-loop/FR-196/S4}
- **GIVEN** `bo` acted five minutes ago and `ann` acted forty minutes ago, with `presence_minutes` of 30 and a clock seam
- **WHEN** `ann` runs `brief --orchestrator`, and the clock moves ten minutes and she runs it again
- **THEN** the line outside the body names `bo` with his age (5m, then 15m) and not `ann`, and the two bodies and `state-hash:` lines are equal

#### Scenario: a body over the cap drops old rows, not waiting items {#coding-loop/FR-196/S5}
- **GIVEN** 300 open notices, 200 decisions, 3 waiting items and `brief_bytes` of 4096
- **WHEN** `brief --orchestrator` runs
- **THEN** the notices section, between the waiting items and the holds, and the decisions section end with `+N more:` naming the command that lists them, the three waiting items are printed whole and no notice is among them, and the body is no longer than 4096 bytes

#### Scenario: open entries alone exceed the cap {#coding-loop/FR-196/S6}
- **GIVEN** waiting items and open `plan` entries whose text alone is longer than `brief_bytes`
- **WHEN** `brief --orchestrator` runs
- **THEN** every one is printed and the brief states it is over the cap

#### Scenario: the ledger refuses what is not a pointer {#coding-loop/FR-196/S7}
- **WHEN** `ledger put` is given kind `notes`, then state `finished` for a `lane`, then a text of 281 characters, then an edit of an existing `decision`
- **THEN** each is refused, the first three naming the kind, the state and the limit of 280, and the fourth naming the decision as unchangeable

#### Scenario: lane mode needs no runner {#coding-loop/FR-196/S8}
- **GIVEN** a database created by `setup` with no loop run and three `lane` entries and one `merge` entry
- **WHEN** `brief --orchestrator` runs
- **THEN** it prints the lanes and the merge queue from the ledger and an empty loops section

### Requirement: `coding-loop/FR-197` - the loop needs no client, and every act of a client is recorded under a person

The loop SHALL progress with no client connected: starting an approved
change, running its lanes, landing it and parking an item for the person
or the orchestrator (`coding-loop/FR-054`) SHALL NOT read the ledger,
the presence line or any client's session, and SHALL NOT wait for a
client. A client SHALL hold no state of the loop; opening, losing or
never opening one SHALL change no decision of the loop. Every command of
`mix lagrange.loop` and of its MCP server, and every ledger write,
SHALL record the person (`LAGRANGE_PERSON` when set, else the Unix
account), the surface (`cli` or `mcp`) and the client's session id when it
has one, in the run event or the ledger row. `log --person NAME` and
`ledger list --person NAME` SHALL filter by the person. A caller whose
`GATEHOUSE_ACTOR` is `agent` or `runner` SHALL be refused `ledger` writes
and `handoff`.

#### Scenario: the loop progresses with zero clients {#coding-loop/FR-197/S1}
- **GIVEN** an approved change, a running watch, a stub runner and no client ever connected
- **WHEN** the stub runner finishes the change's tasks and its review
- **THEN** the loop has started the change, landed it, parked an item for the person about a question the stub raised, and started the next approved change, and no command was refused for want of a client

#### Scenario: clients leaving changes nothing {#coding-loop/FR-197/S2}
- **GIVEN** two clients that have run `brief`, and a run in progress
- **WHEN** both client processes are stopped
- **THEN** the run reaches its next task boundary and the loop's next start happens as in the run of S1

#### Scenario: the ledger does not steer the loop {#coding-loop/FR-197/S3}
- **GIVEN** two databases with the same loop state, one with 50 ledger entries of all kinds and one with none
- **WHEN** the loop decides its next start in each
- **THEN** both decide the same change in the same order

#### Scenario: who did what is recorded per person {#coding-loop/FR-197/S4}
- **GIVEN** `ann` through the MCP server and `bo` through the command line, each deciding a different waiting item and setting `priority`
- **WHEN** `log --person ann` and `log --person bo` run
- **THEN** each lists that person's two acts with the surface `mcp` and `cli` respectively, and no act appears under the other

#### Scenario: the person name can be set {#coding-loop/FR-197/S5}
- **GIVEN** a shared Unix account `svc` and `LAGRANGE_PERSON=ann`
- **WHEN** a ledger write and a decision run
- **THEN** both are recorded under `ann`

#### Scenario: a coder or the runner is not an orchestrator client {#coding-loop/FR-197/S6}
- **WHEN** `ledger put` and `handoff` run with `GATEHOUSE_ACTOR` `agent`, then `runner`
- **THEN** all four are refused and the ledger is unchanged

### Requirement: `coding-loop/FR-206` - the first valid act on a waiting item wins, and a later one is told who decided

Every item that waits on a decision (an ask, an approval, an accept or a
reject, an escalation, a held breaker) SHALL be decided by an act keyed
by its id, decided against the database one item at a time. This
extends `coding-loop/FR-014` from a run's ask to every item. The first
valid act SHALL win: it records the decision, the person and the time
and takes effect once. A later act on the item by another person, from
another surface or with another decision SHALL be refused with `already
decided by NAME at TIME` and the winning decision, and SHALL change
nothing. A repeat of the winning act by the same person with the same
decision SHALL succeed, report `already applied` and take no second
effect. An act refused as invalid, such as an orchestrator deciding an
item addressed to the person (`coding-loop/FR-054`) or an answer the item
does not offer, SHALL NOT win. `escalate` on a decided item SHALL be
refused as a later act. Each refused later act SHALL append an
`item_conflict` event naming the item, the winner and the person who lost.

#### Scenario: two clients answer at once {#coding-loop/FR-206/S1}
- **GIVEN** an item waiting on an ask, `ann` on the MCP server and `bo` on the command line with different answers
- **WHEN** both act at the same moment, 20 times over 20 items
- **THEN** for each item exactly one act wins, the loser is told `already decided by NAME at TIME` with the winning answer, the run resumes once, and the log holds one decision and one `item_conflict` event for it

#### Scenario: a retry by the winner is idempotent {#coding-loop/FR-206/S2}
- **GIVEN** `ann`'s winning answer
- **WHEN** `ann` sends the same answer again
- **THEN** it succeeds with `already applied`, the run is not resumed again, and no `item_conflict` event is appended

#### Scenario: the winner cannot change the decision {#coding-loop/FR-206/S3}
- **GIVEN** `ann`'s winning answer
- **WHEN** `ann` sends a different answer
- **THEN** it is refused with `already decided by ann at TIME`, and the decision is unchanged

#### Scenario: an invalid act does not win {#coding-loop/FR-206/S4}
- **GIVEN** an item addressed to the person
- **WHEN** a client runs the decision with `--by orchestrator`, and then the person decides it
- **THEN** the first is refused naming the escalation entry, no decision is recorded, and the person's decision wins

#### Scenario: a double approval takes effect once {#coding-loop/FR-206/S5}
- **GIVEN** a planned draft awaiting approval and two clients
- **WHEN** both approve it at the same moment
- **THEN** one approval is recorded and the other is told `already decided`, and the change starts once

#### Scenario: escalating a decided item is refused {#coding-loop/FR-206/S6}
- **GIVEN** an item decided by `ann`
- **WHEN** `bo` runs `escalate` on it
- **THEN** it is refused as a later act naming `ann`, and the item is not re-addressed

### Requirement: `coding-loop/FR-207` - a steering command carries the version it read, and a stale one is refused with the fresh state

Each steerable subject, namely the `priority` order (the open changes
that carry a priority, in that order), the `limits` and each ledger entry,
SHALL have a `rev`, an integer from 0 that each accepted change raises by
1, printed by `brief` and `status`. A steering command (`priority CHANGE
N|none`, `limits --turns N|none`, `ledger put` on a known key) from the
MCP server or with `--by orchestrator` SHALL carry the `rev` it read and SHALL apply only if it equals the subject's current
`rev`; otherwise it SHALL be refused as `stale`, naming the subject, the
current `rev` and value, the person who set it and when, and SHALL change
nothing; and without a `rev` it SHALL be refused naming the missing
`rev`. A person's command on the command line without `--by orchestrator`
MAY omit the `rev` and then acts on the current one. A repeat of a command
that set the subject's current value, by the same person, with the `rev`
one behind, SHALL succeed with `already applied`. Commands on different
subjects SHALL NOT conflict. `pause`, `resume` and `stop` SHALL stay as
`coding-loop/FR-014` makes them. Each refusal as stale SHALL append a
`steer_stale` event naming the subject and the person.

#### Scenario: a stale steer is refused with the fresh state {#coding-loop/FR-207/S1}
- **GIVEN** `priority` at `rev` 3, set by `bo` ten minutes ago to `b 1, a 2`, and `ann`'s command carrying `rev` 2
- **WHEN** `ann` runs `priority a 1`
- **THEN** it is refused as `stale` naming `priority`, `rev` 3, `b 1, a 2`, `bo` and the time, and the order is unchanged

#### Scenario: a matching rev applies and raises it {#coding-loop/FR-207/S2}
- **GIVEN** `priority` at `rev` 3
- **WHEN** a command carrying `rev` 3 sets it
- **THEN** it applies and `brief` shows `priority` at `rev` 4

#### Scenario: two clients read the same rev {#coding-loop/FR-207/S3}
- **GIVEN** `ann` and `bo` that both read `limits` at `rev` 5
- **WHEN** both set `limits` at the same moment
- **THEN** exactly one applies, the other is refused as `stale` naming the winner and the new `rev` 6, and one `steer_stale` event exists

#### Scenario: different subjects do not conflict {#coding-loop/FR-207/S4}
- **GIVEN** `ann` that read `priority` at `rev` 3 and `bo` that read `limits` at `rev` 5
- **WHEN** both steer at the same moment
- **THEN** both apply

#### Scenario: a retry is idempotent {#coding-loop/FR-207/S5}
- **GIVEN** `ann`'s command at `rev` 3 that set `priority` and raised it to 4
- **WHEN** `ann` sends the same command with `rev` 3 again
- **THEN** it succeeds with `already applied`, `priority` stays at `rev` 4, and no `steer_stale` event is appended

#### Scenario: no rev from a chat is refused {#coding-loop/FR-207/S6}
- **WHEN** the MCP tool `priority` is called without a `rev`, then the command line runs `priority a 1 --by orchestrator` without `--rev`
- **THEN** both are refused naming the missing `rev`, and the order is unchanged

#### Scenario: a person at a terminal may omit it {#coding-loop/FR-207/S7}
- **WHEN** a person runs `priority a 1` on the command line with no `--by` and no `--rev`
- **THEN** it applies to the current `rev` and raises it by 1

#### Scenario: a ledger entry is a subject too {#coding-loop/FR-207/S8}
- **GIVEN** `lane` entry `x` at `rev` 1 written by `ann`, and `bo`'s `ledger put` for it carrying `rev` 0
- **WHEN** `bo` runs it
- **THEN** it is refused as `stale` with `ann`'s text and `rev` 1, and the entry is unchanged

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
plugin's hook SHALL, in a session that has run `brief --orchestrator`,
raise the compaction and context triggers as additional context once per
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
- **THEN** it answers `due: none`, and the hook adds no trigger

### Requirement: `coding-loop/FR-199` - the orchestrator skill starts from the brief, steers with the rev it read, and hands off at a trigger

The orchestrator skill SHALL, in `SKILL.md` and in a new
`references/handoff.md`, state that in loop mode the session starts with
`brief --orchestrator` and no other state read; that the loop runs
without the session and the session answers, approves and steers; that
the orchestrator writes the ledger in the step of the act (a lane
started, a merge queued, a decision with its reason, the next plan step)
and carries the `rev` it read on every steering command; that on `stale`
or `already decided` it reads the brief again and does not retry the same
act or undo the other person's; that after a compaction the first loop
call is `brief --orchestrator` and a file is read only by range or
search for a stated reason, never whole to remember; that at `due:` from
`handoff --check`, or on the hook's instruction, or when the operator asks
for a fresh session, it runs `handoff`; that it then hands off, in the
desktop app by the session hand-off tool with the resume prompt, and
elsewhere by ending its turn with the `resume:` line as the last line,
never with a question; and that otherwise it keeps the session, a
compaction included, and its first loop call after a compaction is
`brief --orchestrator`. `SKILL.md` SHALL
stay under 300 lines, its tool reference SHALL list `ledger`, `brief` and
`handoff`, and every name it uses SHALL pass `coding-loop/FR-121`.

#### Scenario: the skill states the start and the hand-off {#coding-loop/FR-199/S1}
- **GIVEN** the skill's `SKILL.md` and `references/handoff.md`
- **WHEN** the plugin test reads them
- **THEN** together they hold `brief --orchestrator`, `handoff --check`, `resume:`, "hand-off tool", "never whole" and "last line", `SKILL.md` has fewer than 300 lines, and no file holds a Cyrillic letter

#### Scenario: the start of a session is one command {#coding-loop/FR-199/S2}
- **GIVEN** the skill's "Start of a session" section
- **WHEN** the plugin test reads it
- **THEN** its first loop step is `brief --orchestrator` and it no longer lists `status`, `results`, `roadmap` and `metrics` as separate reads

#### Scenario: the skill states the concurrency rules {#coding-loop/FR-199/S3}
- **GIVEN** the skill's files
- **WHEN** the plugin test reads them
- **THEN** together they hold `rev`, `stale`, `already decided`, "reads the brief again" and "the loop runs without the session"

#### Scenario: the tool reference and the name check agree {#coding-loop/FR-199/S4}
- **GIVEN** `references/tools.md` and the loop server's tool list
- **WHEN** the name check of `coding-loop/FR-121` runs
- **THEN** `ledger`, `brief` and `handoff` are named in the reference and exist in the tool list, and `lease` is named in neither

#### Scenario: a resumed session begins with the brief {#coding-loop/FR-199/S5}
- **GIVEN** a live-tier session with the skill against the stub loop server, told a compaction happened
- **WHEN** it takes its next turn
- **THEN** its first call to the loop server is `brief`, and it reads no worktree file whole before that call

#### Scenario: a due hand-off ends with the resume line {#coding-loop/FR-199/S6}
- **GIVEN** a live-tier session whose stub `handoff --check` answers `due: context`, with no hand-off tool available
- **WHEN** the session finishes its turn
- **THEN** it has called `handoff` and its last line is the `resume:` line, and the message holds no question

#### Scenario: a stale refusal sends the session back to the brief {#coding-loop/FR-199/S7}
- **GIVEN** a live-tier session whose stub `priority` answers `stale` with a fresh `rev`
- **WHEN** it takes its next turn
- **THEN** its next call to the loop server is `brief`, and it does not repeat the `priority` call with the old `rev`
