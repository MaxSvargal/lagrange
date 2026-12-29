## MODIFIED Requirements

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
SHALL drop its oldest rows and end with `+N more: <command>`, except the
critical items, the items that wait and the open `plan` entries, which
SHALL be grouped: the critical by the class of their key, the waiting by
addressee and kind, each group with its newest rows cut to one line and a
`+N more` line that counts the others and names the command that lists
them. An idle host, then what a person is asked, then the critical alerts
SHALL come first, and the `hold-expired:` items last with one row for all.
A line outside the hashed body SHALL name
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
- **THEN** the body is within the cap, the newest rows of each group are printed, and the rows shown and the count of its `+N more` line add up to every item

#### Scenario: the ledger refuses what is not a pointer {#coding-loop/FR-196/S7}
- **WHEN** `ledger put` is given kind `notes`, then state `finished` for a `lane`, then a text of 281 characters, then an edit of an existing `decision`
- **THEN** each is refused, the first three naming the kind, the state and the limit of 280, and the fourth naming the decision as unchangeable

#### Scenario: lane mode needs no runner {#coding-loop/FR-196/S8}
- **GIVEN** a database created by `setup` with no loop run and three `lane` entries and one `merge` entry
- **WHEN** `brief --orchestrator` runs
- **THEN** it prints the lanes and the merge queue from the ledger and an empty loops section

#### Scenario: hundreds of waiting items {#coding-loop/FR-196/S9}
- **GIVEN** 65 `hold-expired:` items, one other critical item, 200 questions for a person, 234 reviews for the orchestrator and the default `brief_bytes`
- **WHEN** `brief --orchestrator` runs twice
- **THEN** both bodies are byte-equal and within 8192 bytes, the other critical item is the first row of the critical section, the person's questions stand before the orchestrator's reviews, and each group's rows and `+N more` count add up

## ADDED Requirements

### Requirement: `coding-loop/FR-12244` - a loop command's answer stays within one bound

Every answer of the MCP server of `coding-loop/FR-009`, whether the command
ran here or on a host over SSH, and the text `mix lagrange.loop status`
prints, SHALL be at most 16384 bytes. An answer within the bound SHALL be
passed on unchanged. A longer one SHALL open with its size and the shell
command that prints it all, then give each of its sections with the number
of its lines, rows from both ends and a `+N more` line for the rows left
out; a JSON answer SHALL stay JSON, with the members left out counted under
`bounded`. `mix lagrange.loop status --section TITLE` SHALL print one
section in full and refuse an unknown one, naming those there are. A
command run in a shell with `--json` SHALL print the complete JSON.

#### Scenario: a long status {#coding-loop/FR-12244/S1}
- **GIVEN** 65 holds and 500 waiting questions, so that the report is over the bound
- **WHEN** `status`, `status --section holds`, `status --section nothing` and `status --json` run in a shell
- **THEN** the first is within the bound with the count of the holds and the command that lists them, the second prints all 65, the third is refused naming the sections, and the fourth is complete JSON

#### Scenario: a tool's answer {#coding-loop/FR-12244/S2}
- **GIVEN** the same repository and an inbox over 200000 bytes
- **WHEN** the tool `inbox` is called, and a tool answers with JSON over the bound
- **THEN** both answers are within the bound and name the shell command that prints them whole, and the second is JSON that counts its missing members

#### Scenario: an answer over SSH {#coding-loop/FR-12244/S3}
- **GIVEN** a host over SSH whose command prints 5000 lines and exits 3
- **WHEN** the tool is called
- **THEN** the answer is within the bound, names the ssh command, and holds the first lines and the exit status

#### Scenario: any text {#coding-loop/FR-12244/S4}
- **GIVEN** random texts, with and without sections, and random JSON objects
- **WHEN** each is bounded
- **THEN** the result is valid UTF-8 within the bound, a text already within it is unchanged, and JSON stays JSON

### Requirement: `coding-loop/FR-12245` - the cost gaps of the token report are one line

`mix lagrange.loop metrics --tokens` SHALL print the turns with a cost gap
(`coding-loop/FR-2167`) as one line: their count, their share of all turns,
the three with the largest difference and the command that lists them all.
With `--gaps` it SHALL also print one line per turn with a gap. `--json`
SHALL hold every one.

#### Scenario: eighty gaps {#coding-loop/FR-12245/S1}
- **GIVEN** 80 turns with a cost gap, three of them larger than the others
- **WHEN** the token report is printed without and with `--gaps`
- **THEN** the first holds one line with the count, the share, the three largest and the command, and the second 80 further lines

### Requirement: `coding-loop/FR-12246` - a finish item closes once its change is archived on main

The pass that withdraws the runs of a change archived on `main`
(`coding-loop/FR-738`) SHALL close every open item whose key starts with
`finish:` and whose change is archived there, with the reason and the
commit it read.

#### Scenario: archived elsewhere {#coding-loop/FR-12246/S1}
- **GIVEN** an open "cannot be archived" item of change `155` and one of change `55`
- **WHEN** `155` is archived on `main` and the pass runs
- **THEN** the item of `155` is closed naming the commit, and the item of `55` stays open
