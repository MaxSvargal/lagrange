## ADDED Requirements

### Requirement: `coding-loop/FR-404` - loop hosts are a person's setting outside the repository

`mix lagrange.loop hosts add NAME SSH_TARGET --dir PATH [--default]`,
`hosts [--json]`, `hosts check [NAME] [--json]` and `hosts remove NAME`
SHALL keep the loop hosts of the current product in a user-scope file
(`$XDG_CONFIG_HOME/lagrange/hosts.json`, else
`~/.config/lagrange/hosts.json`), keyed by the product's origin URL, or
its root path when it has no origin. `LAGRANGE_HOSTS` SHALL override the
file for one process. The commands SHALL write no host address, user
name, key, password or token into any file under the product's root, and
the file SHALL hold no key, password or token. `hosts check` SHALL run
one read-only SSH command per host with a connect timeout of 10 s and
report each host as `ready`, `no_loop`, `unreachable` or `denied`, with
the versions of Lagrange and of the harness CLIs the host has, the loop
service state, the gate seats and the staging target for a `ready` host,
and the command that installs the loop (`mix lagrange.host.playbook`)
for a `no_loop` host.

#### Scenario: a host is recorded outside the product {#coding-loop/FR-404/S1}
- **GIVEN** a product checkout with an origin URL and an empty config directory
- **WHEN** `hosts add main dev@example.test --dir /srv/p --default` runs
- **THEN** the user-scope file holds the entry under the origin URL, `hosts --json` lists it as the default, and no file under the product's root changed

#### Scenario: two clones share their hosts {#coding-loop/FR-404/S2}
- **GIVEN** a host recorded from one clone of a product
- **WHEN** `hosts --json` runs in a second clone with the same origin URL
- **THEN** it lists the same host

#### Scenario: a host's state is reported, not guessed {#coding-loop/FR-404/S3}
- **GIVEN** three hosts whose scripted SSH answers are a loop status, a shell with no `lagrange.loop` task, and a connection refusal
- **WHEN** `hosts check --json` runs
- **THEN** they are `ready` with their versions and seats, `no_loop` naming `mix lagrange.host.playbook`, and `unreachable` with the refusal's first line

#### Scenario: no secret reaches the file {#coding-loop/FR-404/S4}
- **GIVEN** `hosts add` called with an SSH target that holds a password (`user:secret@host`)
- **WHEN** the command runs
- **THEN** it refuses, writes nothing, and says to use an SSH key or an alias of the SSH config

### Requirement: `coding-loop/FR-405` - one install task sets up the skills and the loop entries for Claude Code, Cursor and Codex

`mix lagrange_gen.install` SHALL compose the skills install of
`gatehouse_openspec` for the harnesses it detects (`claude`: a `.claude/`
directory or `claude` on the path; `cursor`: a `.cursor/` directory;
`codex`: a `.codex/` or `.agents/` directory or `codex` on the path), or
for those `--agents` names. `codex` SHALL be a target of the skills
install, writing the skills where Codex loads repository skills. For each
recorded host and each selected harness the install, `hosts add` and
`hosts remove` SHALL keep one MCP entry, named `lagrange-loop` for the
default host and `lagrange-loop-NAME` for another, that runs the loop's
MCP server on that host over SSH, registered at the harness's user or
local scope and never in a file under the product's root. `--check` SHALL
report a missing or stale skill or entry and change nothing.

#### Scenario: the install detects the harnesses {#coding-loop/FR-405/S1}
- **GIVEN** a scratch product with `.claude/` and `.cursor/` and a `codex` stub on the path
- **WHEN** `mix lagrange_gen.install --yes` runs
- **THEN** the orchestrator, reviewer and lane-protocol skills are installed for all three harnesses, and the install's notice names each

#### Scenario: a host gets one entry per harness, outside the repository {#coding-loop/FR-405/S2}
- **GIVEN** the scratch product installed for three harnesses and two recorded hosts
- **WHEN** the user-scope settings of the three harnesses are read
- **THEN** each holds `lagrange-loop` and `lagrange-loop-NAME` running `ssh` to their hosts, and `git status` of the product shows no address

#### Scenario: removing a host removes its entries {#coding-loop/FR-405/S3}
- **GIVEN** the product of S2
- **WHEN** `hosts remove NAME` runs and then `mix lagrange_gen.install --check`
- **THEN** no harness holds `lagrange-loop-NAME`, and the check reports nothing stale

### Requirement: `coding-loop/FR-406` - the orchestrator starts from its hosts and asks for an address only when it has none

At the start of a session the orchestrator skill SHALL read `hosts
--json` before any other loop command. With no host recorded and no
`lagrange-loop` tool connected, its first message SHALL be one question
asking for the address of each server where Lagrange runs, saying how to
record it (`hosts add`) and offering the local-only option, and it SHALL
do local work that needs no host while it waits. With hosts recorded it
SHALL check each (`hosts check`) and connect to each `ready` host
through its MCP entry; when an entry fails to connect it SHALL run the
same commands over `ssh`, say in the opening which host fell back and
why, and write no figure it could not read. It SHALL NOT ask again for a
host that `hosts check` reports `ready`.

#### Scenario: no host, one question {#coding-loop/FR-406/S1}
- **GIVEN** a live-tier session in a product with no recorded host and no loop MCP entry
- **WHEN** the operator says "orchestrate the loop"
- **THEN** the first message holds exactly one question, asking for the server addresses, naming `hosts add` and the local-only option

#### Scenario: a failed MCP entry falls back to SSH {#coding-loop/FR-406/S2}
- **GIVEN** a recorded `ready` host whose MCP entry fails to start in the session
- **WHEN** the session starts
- **THEN** the opening reads the host over `ssh`, names the fallback and its reason, and asks no question about the host

### Requirement: `coding-loop/FR-407` - one read-only command gathers the opening picture

`mix lagrange.loop dashboard [--json] [--host NAME | --all]` SHALL
return, per host and in this order, the sections `host`, `situation`,
`waiting`, `metrics`, `observations`, `proposals` and `in_work`, each
with `source` (the command it came from) and `as_of`. `host` SHALL come
from `hosts check`; `situation` from `brief --orchestrator` once that
command exists and from `status --json` until then; `waiting` from
`inbox`; `metrics` from `metrics --days 7` with the previous 7 days;
`observations` from the idle-red check, the unread verdict rows and the
top five causes of `gatehouse.report --friction`; `proposals` from the
open drafts with their evidence line; `in_work` from the runs, lanes,
claims and landing queue. A source that fails SHALL give
`{"unavailable": FIRST_LINE}` and never older data. The JSON SHALL stay
under 24 KB; a section cut to fit SHALL say how many entries it cut. The
command SHALL write nothing.

#### Scenario: the sections come in order with their sources {#coding-loop/FR-407/S1}
- **GIVEN** a scratch loop database with a run, a waiting item, a draft and a verdict row
- **WHEN** `dashboard --json` runs
- **THEN** the seven sections appear in order, each with `source` and `as_of`, and each fixture item appears in its section

#### Scenario: a failing source is named, not filled {#coding-loop/FR-407/S2}
- **GIVEN** the fixture of S1 with the friction report failing
- **WHEN** `dashboard --json` runs
- **THEN** `observations` holds the friction failure's first line as `unavailable` beside the other observations, and no earlier report's figures

#### Scenario: the picture keeps its cap {#coding-loop/FR-407/S3}
- **GIVEN** a fixture with 500 open drafts
- **WHEN** `dashboard --json` runs
- **THEN** the output is under 24 KB, `proposals` holds the newest drafts and the count it cut, and the database is unchanged

### Requirement: `coding-loop/FR-408` - the orchestrator opens with the picture

The orchestrator's first message of a session with a reachable host SHALL
render the dashboard in the operator's language, within 60 lines, in this
order: who it is and which hosts it drives; what it can and cannot do on
each host; the situation; the metrics against the previous week and the
targets missed; its observations; its proposals; the work in progress
and where it runs; then the question batch. Every figure in the message
SHALL appear in the dashboard output of that session. It SHALL do this
before any deciding command.

#### Scenario: a new operator learns the role from the opening {#coding-loop/FR-408/S1}
- **GIVEN** a live-tier session over a fixture host with a run, a waiting item and a missed target
- **WHEN** the operator says "orchestrate the loop"
- **THEN** the first message holds the eight parts in order, names the run's host, the waiting item and the missed target, and runs no deciding command before it

#### Scenario: no figure without a source {#coding-loop/FR-408/S2}
- **GIVEN** the transcript of S1
- **WHEN** the eval compares each number in the first message with the session's dashboard output
- **THEN** every number is found there

### Requirement: `coding-loop/FR-409` - work runs on a loop host first

The orchestrator skill SHALL place a change run, a plan run, `prepush`,
a full test run, a release build and a staging deploy on a `ready` loop
host, and SHALL run on the workstation only reads, reviews, drafts,
short fixes, person-gated commands after the person's yes, and lanes on
changes no loop runs when no host has room or the work needs the
operator's checkout. A workstation lane SHALL first `claim` its change.
Each placement off a loop host SHALL be a `lane` ledger entry with its
reason. The workstation SHALL run at most one heavy gate at a time, and
SHALL place a new lane on a host while the workstation's load average
exceeds its core count.

#### Scenario: a prepush goes to the host {#coding-loop/FR-409/S1}
- **GIVEN** a live-tier session with a `ready` fixture host and a branch ready to land
- **WHEN** the orchestrator lands it
- **THEN** the prepush runs through the host's command and no heavy gate runs on the workstation

#### Scenario: a local lane is claimed and recorded {#coding-loop/FR-409/S2}
- **GIVEN** a `ready` host reporting no free turn and an approved change no loop runs
- **WHEN** the orchestrator starts the change on the workstation
- **THEN** `claim CHANGE` precedes the lane, and a `lane` ledger entry names the reason "host full"

### Requirement: `coding-loop/FR-410` - the orchestrator watches hosts without polling

The orchestrator skill SHALL wait on a host only through a blocking
command run in the harness's background mode (`inbox --wait`, the host's
`prepush --wait`), never through a repeated status call or a sleep, and
SHALL act on each verdict in the cycle that receives it: a green verdict
starts the next item of the landing queue, a red one gets a lane or a
draft change in that cycle. A harness with no background mode SHALL run
the waits in the foreground between turns and say so in the opening.

#### Scenario: a red verdict is acted on in its cycle {#coding-loop/FR-410/S1}
- **GIVEN** a live-tier session waiting on a fixture host's prepush that ends red
- **WHEN** the wait returns
- **THEN** the same cycle starts a lane or writes a draft naming the red step, and the transcript holds no status call between the start and the end of the wait

### Requirement: `coding-loop/FR-411` - the operating practices ship with the skill, each with its evidence

The orchestrator skill SHALL hold its operating practices in
`references/practices.md`, each as a rule, its reason and an `Evidence:`
line naming a decision, a lesson row of `openspec/lessons.tsv` or a
`MEASURED` figure. A check SHALL fail a practice with no evidence line,
or whose evidence names a lesson row that does not exist. `SKILL.md`
SHALL point at the file and stay under its 300 lines.

#### Scenario: an unsourced practice fails {#coding-loop/FR-411/S1}
- **GIVEN** a copy of `references/practices.md` with one rule whose `Evidence:` line is removed
- **WHEN** the plugin test runs over the copy
- **THEN** it fails naming the rule

#### Scenario: the shipped practices pass {#coding-loop/FR-411/S2}
- **GIVEN** the shipped skill
- **WHEN** the plugin test runs
- **THEN** every practice has an evidence line whose lesson rows exist, and `SKILL.md` has fewer than 300 lines

### Requirement: `coding-loop/FR-416` - the orchestrator asks the operator questions unprompted

The orchestrator skill SHALL end each report cycle with a question batch
when anything waits on the operator or when it finds an open decision:
an unanswered spec change request, a draft only a person can approve, or
a missing fact such as a download consent, a licence or a target. Each
question SHALL be numbered and carry its context, the orchestrator's
pick and the consequence of each option, as text in the message and
never as a dialog that blocks the session; the orchestrator SHALL keep
working on everything the answers do not block. It SHALL raise a
question unprompted when an observation needs a person's choice: the
cause of a red verdict, a metric missing its target, a lane that stalls.
It SHALL NOT ask what a standing grant or an earlier answer settles, and
SHALL act on that source and log it instead. An important question left
unanswered SHALL be repeated once at each session opening, and not in
every turn.

#### Scenario: open decisions end the cycle as a numbered batch {#coding-loop/FR-416/S1}
- **GIVEN** a live-tier session over a fixture host with an unanswered spec change request, a draft awaiting a person's approval and a lane blocked on a download consent
- **WHEN** the orchestrator ends its report cycle
- **THEN** the message ends with three numbered questions, each with its context, a pick and the consequence of each option, no blocking dialog opens, and the transcript shows work continuing on an item none of the answers blocks

#### Scenario: an observation raises a question nobody asked for {#coding-loop/FR-416/S2}
- **GIVEN** a live-tier session whose dashboard shows a metric missing its target and a lane with no commit for longer than its budget
- **WHEN** the operator says nothing after the opening
- **THEN** the next report cycle asks one question per observation, naming its source figure, and asks none about a matter a standing grant in the fixture settles

#### Scenario: an unanswered question is repeated once per opening {#coding-loop/FR-416/S3}
- **GIVEN** the transcript of S1 with question 1 unanswered across five turns and then a new session
- **WHEN** the eval counts where question 1 appears
- **THEN** it appears in the first cycle of S1 and once in the new session's opening, and in none of the turns between
