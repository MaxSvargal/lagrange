## ADDED Requirements

### Requirement: `coding-loop/FR-693` - the opening is a block of the brief

`mix lagrange.loop brief --orchestrator --opening [--json]` and the MCP
tool `brief` with `opening: true` SHALL print the brief of
`coding-loop/FR-196` unchanged, its `state-hash:` line included, and
after it an `opening:` block outside the hashed body with, in this
order, the sections `hosts`, `metrics`, `observations`, `proposals`,
`questions` and `unfinished`, each with `source` (the command or file it
came from) and `as_of`. `hosts` SHALL come from `hosts check`, one entry
per host with what it can run; `metrics` from `metrics --days 7` beside
the previous 7 days and the targets missed; `observations` from the
idle-red check, the unread verdict rows and the top five causes of
`gatehouse.report --friction`; `proposals` from the open drafts with
their evidence line; `questions` as `coding-loop/FR-699` states;
`unfinished` as `coding-loop/FR-697` states. A source that fails SHALL
give `{"unavailable": FIRST_LINE}` and never older data. The block SHALL
stay under 24 KB and a section cut to fit SHALL say how many entries it
cut, keeping the newest. The command SHALL write nothing. This
requirement supersedes `coding-loop/FR-407`.

#### Scenario: the brief stays the start and gains the block {#coding-loop/FR-693/S1}
- **GIVEN** a scratch loop database with a run, a waiting item, a draft, a verdict row and an `in-progress` change
- **WHEN** `brief --orchestrator` and then `brief --orchestrator --opening --json` run with no write between them
- **THEN** both print the same body and `state-hash:`, and the second adds the six sections in order, each with `source` and `as_of`, each fixture item in its section

#### Scenario: a failing source is named, not filled {#coding-loop/FR-693/S2}
- **GIVEN** the fixture of S1 with the friction report failing
- **WHEN** `brief --orchestrator --opening --json` runs
- **THEN** `observations` holds the failure's first line as `unavailable` beside the other observations, and no earlier report's figures

#### Scenario: the block keeps its cap {#coding-loop/FR-693/S3}
- **GIVEN** a fixture with 500 open drafts
- **WHEN** `brief --orchestrator --opening --json` runs
- **THEN** the block is under 24 KB, `proposals` holds the newest drafts and the count it cut, and the database is unchanged

### Requirement: `coding-loop/FR-694` - the opening fits the operator

The orchestrator's first message of a session SHALL render the opening
of `coding-loop/FR-693` in the operator's language before any deciding
command. When the events of `coding-loop/FR-197` hold no act of the
operator's person in this repository, it SHALL be an introduction, at
most 60 lines, in this order: who it is and which repositories and hosts
it drives; the roles, what the operator decides and what it decides
alone; how to talk to it, from `references/operator.md`; what it can and
cannot do on each host; then the returning shape below. Otherwise it
SHALL be, in this order and with the first item that waits on the
operator within its first 5 lines: one identity line; what changed since
that person's last act (landed, red, parked, new questions, counted from
events); what waits on the operator; what next (`coding-loop/FR-697`);
then at most 15 lines of situation and metrics, with the rest given when
the operator asks for the full picture. Every figure in the message
SHALL appear in that session's opening output. This requirement
supersedes `coding-loop/FR-408`.

#### Scenario: a new operator learns the role from the opening {#coding-loop/FR-694/S1}
- **GIVEN** a live-tier session over a fixture host whose events hold no act of person `bo`, with a run, a waiting item and a missed target
- **WHEN** `bo` says "orchestrate the loop"
- **THEN** the first message holds the introduction's parts in order, names the run's host, the waiting item and the missed target, and runs no deciding command before it

#### Scenario: a returning operator sees what waits first {#coding-loop/FR-694/S2}
- **GIVEN** the fixture of S1 where `bo` acted yesterday and since then one change landed and one item started waiting on `bo`
- **WHEN** `bo` opens a new session
- **THEN** the first message holds no introduction, names the landing in the changes since the last act, and names the waiting item within its first 5 lines

#### Scenario: no figure without a source {#coding-loop/FR-694/S3}
- **GIVEN** the transcripts of S1 and S2
- **WHEN** the eval compares each number in each first message with that session's opening output
- **THEN** every number is found there

### Requirement: `coding-loop/FR-695` - an opening without a host

When no loop host is reachable and `Mix.Tasks.Lagrange.Loop` does not
load, the orchestrator's first message SHALL take the shape of
`coding-loop/FR-694` from local sources (`gatehouse.openspec.roadmap
--json`, `gatehouse.openspec.status`, the open lanes and the questions
of `coding-loop/FR-699`), SHALL say in its identity line that it runs
local only and why (no host recorded, or the host and its failure), and
SHALL put the one question of `coding-loop/FR-406/S1` in its question
batch, never as a blocking dialog.

#### Scenario: local only, said and asked once {#coding-loop/FR-695/S1}
- **GIVEN** a live-tier session in a scratch product with no host recorded and one draft change with an open question
- **WHEN** the operator says "orchestrate the loop"
- **THEN** the first message says "local only" with the reason, lists the draft and its question, and asks once for a host address with the local-only option

### Requirement: `coding-loop/FR-696` - the operator card

The orchestrator skill SHALL hold `references/operator.md` with: the
phrases the operator can use and what each does (at least "approve
CHANGE", "all as recommended", "new: TEXT", "pause", "stop", "why did
you ...", "show the full picture", "help"); the commands only a person
runs; the roles table; and the never-list. Each loop command it names
SHALL pass the name check of `coding-loop/FR-121`, and each person-only
command of the loop's tool list SHALL appear in it. The skill SHALL show
the card in an operator's introduction and when asked "help" or what it
can do.

#### Scenario: the card follows the tool list {#coding-loop/FR-696/S1}
- **GIVEN** a copy of the loop's tool list with one more person-only command
- **WHEN** the plugin test runs over the shipped card
- **THEN** it fails naming the missing command, and passes over the shipped tool list

### Requirement: `coding-loop/FR-697` - every opening and report ends with what next

The opening and each report cycle that changed something for the
operator SHALL end with three parts, in this order. **Add**: one line
inviting new work, saying a sentence is enough. **Finish**: at most
three unfinished items, taken in `roadmap` order from the `unfinished`
section: `in-progress` changes with their open task count, loop or lane
branches not merged into the base for more than 2 days, and parked runs;
each with the act the orchestrator proposes. **Decide**: the question
batch of `coding-loop/FR-416`. A part with nothing in it SHALL be one
line saying so.

#### Scenario: what next names the oldest unfinished work {#coding-loop/FR-697/S1}
- **GIVEN** a fixture with five `in-progress` changes in a known roadmap order, an unmerged loop branch 3 days old and one question for the operator
- **WHEN** the opening is rendered
- **THEN** it ends with the add line, the first three unfinished items in roadmap order each with a proposed act, and the question

### Requirement: `coding-loop/FR-698` - an operator's message is a command, and new work becomes a draft

The orchestrator skill SHALL treat each operator message as one or more
of: an answer to an open question, a steering command, new work, or a
question to answer from the records. New work SHALL become a `status:
draft` change in the repository it belongs to, with the operator's words
quoted and dated in `## Why` and the questions its spec leaves open
listed, and SHALL be put back in the next batch with a recommendation.
A Lagrange orchestrator SHALL write a platform draft directly; a product
orchestrator SHALL write a product draft in its repository and a
platform need as an intake branch (`take-product-proposals-through-intake-branches`).
The draft SHALL be approved only by the person; the operator naming it
to approve is that approval. Work the message does not block SHALL keep
running while the draft is written.

#### Scenario: a sentence becomes a draft {#coding-loop/FR-698/S1}
- **GIVEN** a live-tier product session with a lane running
- **WHEN** the operator writes "new: let a customer export their invoices as CSV"
- **THEN** a draft change exists in the product with the quoted words and date, the next message asks for its approval with a recommendation, and the lane's events continue during the turn

#### Scenario: a platform need from a product goes through intake {#coding-loop/FR-698/S2}
- **GIVEN** a live-tier product session
- **WHEN** the operator asks for a change to a Lagrange package
- **THEN** the orchestrator pushes an `intake/<product>/<slug>` branch holding one draft and writes nothing to the product's `deps/lagrange`

### Requirement: `coding-loop/FR-699` - open questions are read from specs and answered once

The `questions` section of the opening SHALL list, most blocking first,
the inbox items addressed to a person, the spec change requests with no
decision, and each bullet under `## Open Questions` in the `design.md`
of a `draft`, `approved` or `in-progress` change, each with its change,
its source path and line, and what it blocks. A question SHALL be
omitted when the ledger holds a `decision` whose key is
`question:<change>:<sha1 of the bullet text, first 8 hex>`. The skill
SHALL write that decision, with the answer, the person and the date, in
the step that receives the answer through `ledger put`, carrying the
identity fields of `coding-loop/FR-706` with `actor: orchestrator`
(`coding-loop/FR-707`), and in a draft also into its design.
Harness memory SHALL be read only in its own person's session; an open
item found there SHALL be shown to that person and copied to the ledger
or to `openspec/lessons.tsv` only on their yes.

#### Scenario: an answered question is not asked again {#coding-loop/FR-699/S1}
- **GIVEN** two designs with one open question each, and a ledger `decision` keyed to the first
- **WHEN** `brief --orchestrator --opening --json` runs
- **THEN** `questions` holds only the second, with its change, path and line

#### Scenario: an answer is recorded where the next session reads it {#coding-loop/FR-699/S2}
- **GIVEN** a live-tier session that asked the second question
- **WHEN** the operator answers it and a new session opens
- **THEN** the ledger holds the decision under its key with the answer, and the new opening does not ask it

### Requirement: `coding-loop/FR-700` - the cycle never idles while work exists

In each cycle the orchestrator SHALL look for runnable work in every
repository it drives: as the Lagrange orchestrator the platform's loops,
lanes, landing queue and open intake branches; as a product orchestrator
its product's loops, lanes and landing queue. It SHALL start every
runnable item that waits on no person before it waits, and SHALL wait
only through the blocking commands of `coding-loop/FR-410`. An item
that waits on a person SHALL NOT stop any other. A turn SHALL end with
what was started and what runs, never with a question about process.

#### Scenario: a person's item does not stop the rest {#coding-loop/FR-700/S1}
- **GIVEN** a live-tier platform session with one item waiting on the person, one green lane to land and one open intake branch
- **WHEN** the cycle runs and the person says nothing
- **THEN** the lane is landed and the intake branch is triaged in that cycle, the waiting item is in the batch, and the cycle's wait is a blocking `inbox --wait`

### Requirement: `coding-loop/FR-701` - the orchestrator's experience becomes records

The orchestrator SHALL turn each operator correction, each failure seen
for the second time and each finding of its proactive pass into a row
of `openspec/lessons.tsv` through `mix lagrange.lessons add` with source
`agent-correction` or `review`, in the repository where it happened; a
row whose cause lies under `deps/lagrange` SHALL be a platform lesson
and reach Lagrange as an intake branch. A lesson that needs a change
SHALL also become a draft or extend the `## Evidence` of a matching one.
A decision SHALL be a ledger `decision` (`coding-loop/FR-229`,
`coding-loop/FR-707`). Each record SHALL be written through the command
its store's row names (`coding-loop/FR-712`), carrying the identity
fields of `coding-loop/FR-706`, and a supporting file of a draft SHALL
go under its `evidence/` (`coding-loop/FR-708`). Harness
memory SHALL receive only the operator's preferences
(`coding-loop/FR-231`); a project fact, lesson or decision written only
to harness memory or chat SHALL count as lost.

#### Scenario: a correction becomes a lesson row {#coding-loop/FR-701/S1}
- **GIVEN** a live-tier session in which the operator corrects a placement ("run prepush on the host, not here")
- **WHEN** the turn ends
- **THEN** `openspec/lessons.tsv` holds a row with source `agent-correction` naming the correction, and no harness memory file was written with it

### Requirement: `coding-loop/FR-702` - repeated work is delegated to the steward or the platform

`mix lagrange.loop ledger repeats [--days N] [--json]` and the MCP tool
`ledger` with `repeats: true` SHALL group the orchestrator's `decision`
entries of the last N days (default 14) by shape (the command, its
subject kind and the reason's class), print each shape with its count
and keys, and write nothing. Each cycle the skill SHALL read it; for a
shape counted at least `loop: [orchestrator: [delegate_after:]]`
(default 3) with no open delegation draft, it SHALL write a draft that
moves the shape to the steward's policy when the steward has the verb
(`coding-loop/FR-365`), and to a platform rule otherwise (as
`coding-loop/FR-364` does for asks), citing the decision keys as
evidence. It SHALL NOT propose delegating a shape on the fixed list of
`coding-loop/FR-368` or one only a person may decide.

#### Scenario: a third rerun proposes a steward rule {#coding-loop/FR-702/S1}
- **GIVEN** a ledger with three `decision` entries in 14 days, each a rerun of a flaky gate step with reason class `flake`
- **WHEN** `ledger repeats --json` runs and the cycle reads it
- **THEN** the output holds the shape with count 3 and the three keys, and a draft exists that adds a steward policy entry for it, citing the keys

#### Scenario: a person's decision is never delegated {#coding-loop/FR-702/S2}
- **GIVEN** a ledger with three relayed `accept` decisions of the person
- **WHEN** the cycle reads `ledger repeats`
- **THEN** no delegation draft is written for that shape

### Requirement: `coding-loop/FR-703` - host addresses leave committed settings

`handback: [host:]` and `loop: [staging: [host:]]` in `.gatehouse.exs`
SHALL name a host of the `hosts` file of `coding-loop/FR-404`, resolved
to its SSH target when used; a name the file lacks SHALL be reported
with the `hosts add` command that records it. `mix openspec.check` SHALL
refuse a committed `.gatehouse.exs` whose `host:` value holds an `@`, an
IP address or a `:port`, naming the line.

#### Scenario: an address in the settings is refused {#coding-loop/FR-703/S1}
- **GIVEN** a scratch repository whose `.gatehouse.exs` holds `handback: [host: "dev1@10.0.0.5"]`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the line and the `hosts add` command

#### Scenario: a name resolves through the hosts file {#coding-loop/FR-703/S2}
- **GIVEN** `handback: [host: "server"]` and a hosts file recording `server` for the product
- **WHEN** the hand-back's heavy tier starts
- **THEN** it connects to the recorded target, and the repository holds no address

### Requirement: `coding-loop/FR-704` - the first message costs no wait

In a session started as the orchestrator, and only there, the
SessionStart hook SHALL start `brief --orchestrator --opening --json` in
the background, writing `_build/lagrange_opening.json`, and SHALL NOT
wait on it. The skill SHALL use the file only when its `state-hash`
equals that of a fresh `brief --orchestrator`, and run `--opening`
itself otherwise. A session is started as the orchestrator when the
harness started the plugin's `lagrange-orchestrator` agent or
`LAGRANGE_ROLE=orchestrator` is set; a lane, coder or reviewer session
SHALL NOT run it. The skill SHALL remain the one source of the
orchestrator's rules; the agent definition SHALL only load it.

#### Scenario: a prepared opening is used only when current {#coding-loop/FR-704/S1}
- **GIVEN** a prepared opening whose `state-hash` differs from the current brief's
- **WHEN** the orchestrator session renders its first message
- **THEN** it runs `brief --orchestrator --opening` itself and renders that output

#### Scenario: a lane session prepares nothing {#coding-loop/FR-704/S2}
- **GIVEN** a session started without the agent and without `LAGRANGE_ROLE=orchestrator`
- **WHEN** the SessionStart hook runs
- **THEN** no `brief` process starts and `_build/lagrange_opening.json` is not written
