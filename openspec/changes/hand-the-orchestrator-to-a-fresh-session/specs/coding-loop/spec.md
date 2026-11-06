## ADDED Requirements

### Requirement: `coding-loop/FR-196` - the orchestrator's state lives in the loop database and one command prints it

The loop database SHALL hold an orchestrator ledger: entries keyed by
project, kind and key, with kind one of `lane`, `merge`, `question`,
`decision` and `plan`, a state from the kind's set (`lane`: `running`,
`handed_back`, `landed`, `parked`; `merge`: `queued`, `merging`,
`landed`, `conflict`; `question`: `open`, `answered`, `dropped`; `plan`:
`open`, `done`; `decision`: none), a text of at most 280 characters, a
small `data` map, the writing holder and times. `mix lagrange.loop
ledger put|done|list` and the MCP tool `ledger` SHALL write and read
it; an unknown kind or state, or a longer text, SHALL be refused naming
the limit; a `decision` SHALL NOT be edited after it is written.
`mix lagrange.loop brief --orchestrator` and the MCP tool `brief` SHALL
print, in this order, a header (project, base sha, and the settings the
cycle uses with a hash), the loops and lanes, the merge queue, the
orchestrator's inbox, the person's inbox with the open `question`
entries and their recommended answers, the holds and the budget block,
and the open `plan` entries with the latest decisions, ending with a
`state-hash:` line over the body. The body SHALL be a pure function of
the database and the base ref: rows sort by stored times and keys, the
body holds no current time, and two runs with no write between them SHALL
print the same bytes. The body SHALL NOT exceed `loop: [orchestrator:
[brief_bytes:]]`: past it each section SHALL drop its oldest rows and
end with `+N more: <command>`, except open `question` and `plan`
entries, which SHALL stay and make the brief say it is over the cap. The
brief SHALL read the database and the base ref and open no file of the
worktree.

#### Scenario: another session's state is in the brief {#coding-loop/FR-196/S1}
- **GIVEN** session A wrote a `lane` entry `x` in state `running`, a `question` entry `q1` open with a recommended answer, and a `decision` entry with its reason, then ended
- **WHEN** session B runs `brief --orchestrator`
- **THEN** the brief lists lane `x` running, question `q1` with its recommended answer, and the decision with its reason, with no chat transcript read

#### Scenario: the picture survives a restart {#coding-loop/FR-196/S2}
- **GIVEN** a database with entries of all five kinds, two loops and an inbox, and the output of `brief --orchestrator`
- **WHEN** the loop's processes are stopped and started again and `brief --orchestrator` runs once more with no write between
- **THEN** the two bodies are byte-equal and their `state-hash:` lines are equal

#### Scenario: a body over the cap drops old rows, not open questions {#coding-loop/FR-196/S3}
- **GIVEN** 300 inbox items, 200 decisions, 3 open `question` entries and `brief_bytes` of 4096
- **WHEN** `brief --orchestrator` runs
- **THEN** the inbox and decision sections end with `+N more:` naming the command that lists them, the three open questions are printed whole, and the body is no longer than 4096 bytes

#### Scenario: open entries alone exceed the cap {#coding-loop/FR-196/S4}
- **GIVEN** open `question` and `plan` entries whose text alone is longer than `brief_bytes`
- **WHEN** `brief --orchestrator` runs
- **THEN** every open entry is printed and the brief states it is over the cap

#### Scenario: the ledger refuses what is not a pointer {#coding-loop/FR-196/S5}
- **WHEN** `ledger put` is given kind `notes`, then state `finished` for a `lane`, then a text of 281 characters, then an edit of an existing `decision`
- **THEN** each is refused, the first three naming the kind, the state and the limit of 280, and the fourth naming the decision as unchangeable

#### Scenario: lane mode needs no runner {#coding-loop/FR-196/S6}
- **GIVEN** a database created by `setup` with no loop run and three `lane` entries and one `merge` entry
- **WHEN** `brief --orchestrator` runs
- **THEN** it prints the lanes and the merge queue from the ledger and an empty loops section

### Requirement: `coding-loop/FR-197` - one orchestrator holds a project's lease at a time

The loop database SHALL hold at most one orchestrator lease per project,
the project being the real path of the repository's git common
directory. A lease SHALL name its holder (the Unix account and a session
id), when it was acquired, when it was last renewed and its state,
`held` or `handing_off`. `brief --orchestrator`, every ledger write and
every loop command that takes `--by orchestrator` SHALL take the lease
when it is free and renew it when the caller holds it. A lease SHALL be
free when no row exists, when its last renewal is older than `loop:
[orchestrator: [lease_minutes:]]`, or when its state is `handing_off`.
A caller that is not the holder of a held, unlapsed lease SHALL be
refused, the refusal naming the holder's account, the session and the age
of its last renewal; a read command (`status`, `inbox`, `log`, `brief
--read-only`) SHALL never be refused. A caller whose `GATEHOUSE_ACTOR` is
`agent` or `runner` SHALL never take a lease. Taking a lapsed lease
SHALL append a `lease_taken_over` run event naming the previous holder.
Only `lease release`, refused to an agent actor, SHALL free a held,
unlapsed lease. Leases of different projects SHALL be independent.

#### Scenario: a second orchestrator on the same project {#coding-loop/FR-197/S1}
- **GIVEN** session A holds the lease of project P, renewed a minute ago
- **WHEN** session B runs `brief --orchestrator` for P, then `priority --by orchestrator`
- **THEN** both are refused naming A's account, A's session and the age of A's renewal, and A's lease is unchanged

#### Scenario: another project is not affected {#coding-loop/FR-197/S2}
- **GIVEN** session A holds P's lease
- **WHEN** session B takes the lease of project Q, a different repository
- **THEN** both leases are held, each by its own session

#### Scenario: two accounts share one project by the lease {#coding-loop/FR-197/S3}
- **GIVEN** account `ann` holds P's lease and account `bo` runs a session on P
- **WHEN** `bo` runs `brief --orchestrator` and then, after `ann` hands off, runs it again
- **THEN** the first is refused naming `ann`, and the second is granted and shows `bo` as holder

#### Scenario: acting renews, silence lapses {#coding-loop/FR-197/S4}
- **GIVEN** `lease_minutes` of 30, a holder that renews at minute 20 by a ledger write, and a clock seam
- **WHEN** a second session tries at minute 40, then again at minute 60
- **THEN** the first try is refused (renewed 20 minutes ago) and the second is granted with a `lease_taken_over` event naming the first holder

#### Scenario: a lapsed holder stops {#coding-loop/FR-197/S5}
- **GIVEN** the lease taken over from session A by session B
- **WHEN** A runs `priority --by orchestrator`
- **THEN** it is refused naming B as holder, and the loop's state is unchanged

#### Scenario: a coder or the runner is never the orchestrator {#coding-loop/FR-197/S6}
- **GIVEN** a free lease
- **WHEN** `brief --orchestrator` runs with `GATEHOUSE_ACTOR` `agent`, then `runner`
- **THEN** both are refused and the lease stays free

#### Scenario: only a person frees a live lease {#coding-loop/FR-197/S7}
- **GIVEN** a held, unlapsed lease
- **WHEN** `lease release` runs with `GATEHOUSE_ACTOR` `agent`, then as a person, and a second session then runs `brief --orchestrator`
- **THEN** the first is refused, the second frees the lease, and the third takes it

### Requirement: `coding-loop/FR-198` - a trigger makes the orchestrator hand off, and the next session resumes from the brief

`mix lagrange.loop handoff --check` and the MCP tool SHALL answer `due:
compaction` when the session reports a compaction and `loop:
[orchestrator: [handoff: [on_compaction:]]]` is true, `due: context`
when the reported context size is at least `context_tokens:`, `due:
landings` when the loop's events show at least `landings:` landings
since the holder acquired the lease, and `due: none` otherwise, each
with its figures, a `nil` setting turning its trigger off. `handoff
--reason R --next TEXT` SHALL write the `plan` entry `next`, set the
lease `handing_off` and print one line `resume: <command>`, where the
command starts a fresh agent session in the project directory whose
first prompt names the orchestrator skill and `brief --orchestrator`;
the holder's next act SHALL be refused as `handed_off`. The next
session's `brief --orchestrator` SHALL take the lease and print a body
whose `state-hash:` equals the last one the old session printed, plus
the `next` entry. The gatehouse-openspec plugin's hook SHALL, in the
session that holds the lease, raise the compaction and context triggers
as additional context once per trigger, SHALL be silent in any other
session, and SHALL never stop a tool call.

#### Scenario: a compaction is due {#coding-loop/FR-198/S1}
- **GIVEN** `on_compaction: true` and a session that reports a compaction
- **WHEN** `handoff --check` runs
- **THEN** it answers `due: compaction`

#### Scenario: context size decides {#coding-loop/FR-198/S2}
- **GIVEN** `context_tokens` of 250000
- **WHEN** `handoff --check` runs with a reported size of 249999, then of 250000, then with `context_tokens: nil`
- **THEN** it answers `due: none`, then `due: context` with both figures, then `due: none`

#### Scenario: a batch of landings is due {#coding-loop/FR-198/S3}
- **GIVEN** `landings: 5`, a lease acquired at time T, four `landed` events after T and one before T
- **WHEN** `handoff --check` runs, then a fifth `landed` event after T is recorded and it runs again
- **THEN** it answers `due: none`, then `due: landings` showing 5

#### Scenario: the hand-off prints the resume command and releases {#coding-loop/FR-198/S4}
- **GIVEN** a holder with open `question` and `plan` entries
- **WHEN** it runs `handoff --reason compaction --next "land lane x, then ask q2"`
- **THEN** the output ends with one `resume:` line whose command names the project directory and `brief --orchestrator`, the lease is `handing_off`, and the holder's next ledger write is refused as `handed_off`

#### Scenario: the fresh session sees the same picture {#coding-loop/FR-198/S5}
- **GIVEN** the old session's last `state-hash:` and the hand-off of S4
- **WHEN** a new session runs `brief --orchestrator`
- **THEN** it holds the lease, its `state-hash:` equals the old one, and the body lists the `next` entry

#### Scenario: the hook speaks to the holder only, once {#coding-loop/FR-198/S6}
- **GIVEN** a fixture transcript whose last assistant line carries 300000 input tokens, the exported settings with `context_tokens` 250000, and two sessions, one the holder
- **WHEN** the hook runs twice for the holder and once for the other session
- **THEN** the holder's first run emits additional context naming `handoff`, its second run emits nothing, the other session's run emits nothing, and every run exits 0 without a deny

#### Scenario: a source of compact raises the compaction trigger {#coding-loop/FR-198/S7}
- **GIVEN** the holder's `SessionStart` input with source `compact`
- **WHEN** the hook runs
- **THEN** it emits additional context naming `handoff --reason compaction` and `brief --orchestrator`

#### Scenario: a transcript the hook cannot read changes nothing {#coding-loop/FR-198/S8}
- **GIVEN** a transcript path that is missing, and one whose last line holds no usage
- **WHEN** the hook runs for the holder
- **THEN** it exits 0 and emits nothing for the context trigger

### Requirement: `coding-loop/FR-199` - the orchestrator skill starts from the brief and hands off at a trigger

The orchestrator skill SHALL, in `SKILL.md` and in a new
`references/handoff.md`, state that in loop mode the session starts with
`brief --orchestrator` and no other state read; that the orchestrator
writes the ledger in the step of the act (a lane started, a merge queued,
a question put to the person with its recommended answer, a decision with
its reason, the next plan step); that after a compaction the first loop
call is `brief --orchestrator` and a file is read only by range or search
for a stated reason, never whole to remember; that at `due:` from
`handoff --check`, or on the hook's instruction, it runs `handoff`; and
that it then hands off, in the desktop app by the session hand-off tool
with the resume prompt, and elsewhere by ending its turn with the
`resume:` line as the last line, never with a question. `SKILL.md` SHALL
stay under 300 lines, its tool reference SHALL list `ledger`, `brief`,
`lease` and `handoff`, and every name it uses SHALL pass
`coding-loop/FR-121`.

#### Scenario: the skill states the start and the hand-off {#coding-loop/FR-199/S1}
- **GIVEN** the skill's `SKILL.md` and `references/handoff.md`
- **WHEN** the plugin test reads them
- **THEN** together they hold `brief --orchestrator`, `handoff --check`, `resume:`, "hand-off tool", "never whole" and "last line", `SKILL.md` has fewer than 300 lines, and no file holds a Cyrillic letter

#### Scenario: the start of a session is one command {#coding-loop/FR-199/S2}
- **GIVEN** the skill's "Start of a session" section
- **WHEN** the plugin test reads it
- **THEN** its first loop step is `brief --orchestrator` and it no longer lists `status`, `results`, `roadmap` and `metrics` as separate reads

#### Scenario: the tool reference and the name check agree {#coding-loop/FR-199/S3}
- **GIVEN** `references/tools.md` and the loop server's tool list
- **WHEN** the name check of `coding-loop/FR-121` runs
- **THEN** `ledger`, `brief`, `lease` and `handoff` are named in the reference and exist in the tool list

#### Scenario: a resumed session begins with the brief {#coding-loop/FR-199/S4}
- **GIVEN** a live-tier session with the skill against the stub loop server, told a compaction happened
- **WHEN** it takes its next turn
- **THEN** its first call to the loop server is `brief`, and it reads no worktree file whole before that call

#### Scenario: a due hand-off ends with the resume line {#coding-loop/FR-199/S5}
- **GIVEN** a live-tier session whose stub `handoff --check` answers `due: context`, with no hand-off tool available
- **WHEN** the session finishes its turn
- **THEN** it has called `handoff` and its last line is the `resume:` line, and the message holds no question
