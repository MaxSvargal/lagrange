## Context

`drive-a-loop-from-a-chat-within-limits` makes the loop code and the
chat a replaceable driver: the loop's database decides each command
(`coding-loop/FR-014`), items queue for the orchestrator
(`coding-loop/FR-054`) and `status` shows what waits (`coding-loop/FR-037`).
`ship-the-orchestrator-skill` tells a session how to orchestrate and
starts it with six reads. What neither holds is the part of the picture
that only the orchestrator knows: the lanes it started, what it queued
to merge and the reasons for its decisions. It keeps them in its
context, which a compaction shortens and a long run makes expensive:
every turn resends the context, and the owner's run reached 90% of the
weekly limit.

The owner's decision of 2026-11-07 sets the shape. The loop runs by
itself with no orchestrator connected: it picks approved changes, runs
lanes, lands, and parks questions. Two or more people connect their own
orchestrator sessions (a local agent over MCP, or over SSH) to the same
project's loop at the same time. An orchestrator is a thin client of
the loop database and never the owner of state: it reads the brief,
answers parked questions, approves and steers. Concurrency is settled
per action, not per session. Sessions are not shared. The first form of
this draft held one orchestrator per project with a lease; the lease,
the `lease` command and tool and the `handed_off` refusal are gone.

The loop database is Postgres through Ash (`Lagrange.Loop.Store`), one
per machine (`coding-loop/FR-008`). The loop's commands run from `mix
lagrange.loop` and from `mix lagrange.loop mcp`, whose connection is one
chat's. `coding-loop/FR-014` already makes the first answer to a run's
ask win and refuses a later one by naming the winner, and makes `pause`,
`resume`, `stop` and `limits` idempotent. A Claude Code `SessionStart`
hook receives `source` (`startup`, `resume`, `clear` or `compact`) and
may export environment variables; a `PostToolUse` hook receives
`session_id` and `transcript_path`, and the transcript's assistant lines
carry token usage.

## Decisions

### D1. The ledger holds pointers, four kinds, one row each

`lane` (a change started as a lane: branch, state), `merge` (a lane's
place in the merge order), `decision` (what was decided and why) and
`plan` (the next steps). Each entry: project, kind, key, state, text of
at most 280 characters, `data` (a small map such as branch or sha), the
person who wrote it, a `rev` and times. States by kind: `lane`
`running`, `handed_back`, `landed`, `parked`; `merge` `queued`,
`merging`, `landed`, `conflict`; `plan` `open`, `done`; `decision` has
none and is never edited. A key is unique per project and kind; `put`
with a known key updates its state and text and raises its `rev`. There
is no `question` kind: a question to a person is an item in the loop's
inbox (`coding-loop/FR-054`), which already has an addressee, an age and
a recommended answer, and two queues for one question would disagree.
The 280-character cap is the design: an entry points at the repository
(a change, a branch, a log line); it does not copy a file or a report
into the database. The `plan` entry that carries a hand-off is keyed
`next:<person>`, one per person, so two people's next steps do not
overwrite each other. Alternative: a free-text notes file (the
memory-file habit this change replaces; rejected: it is read whole, it
cannot be sorted or capped, and it is one writer's).

### D2. Lane mode uses the same ledger

Lane mode runs without the loop's runner, not without its database:
`mix lagrange.loop setup` creates the database and the brief and ledger
commands need only it. In lane mode the `lane` and `merge` sections
come from ledger entries the orchestrator writes; in loop mode the
loops' own state is read from the store and the ledger adds what the
orchestrator holds. Alternative: a repository file for lane mode
(rejected: two stores and two readers for one picture, and no row lock
to decide a race between two people).

### D3. The brief is a pure function of the database and is capped

Sections, in this order: header (project, base sha, a hash of the
settings the cycle uses and their values: plan, models per radius,
`session_tokens`, `batch_tasks`, lanes, staging host, and the `rev` of
each steerable subject); loops and lanes; merge queue; the items that
wait on a decision (the count by addressee, then the oldest, each with
its recommended answer when it has one); holds and the budget block as
`status` prints them; open `plan` entries and the ten latest decisions.
Rows sort by their stored times and keys, never by the clock, and the
body carries no "now"; so two runs with no write between them print the
same bytes, and a final `state-hash:` line is the hash of the body. The
body does not depend on who asks, how many clients are connected or when
they joined, which is what makes a late joiner's picture equal an old
client's. A presence line sits outside the hashed body: it names the
people who acted within `presence_minutes` (initial value 30) and the
age of their last act, read from the run events, and it is information
for a person, not a lock. `brief_bytes` caps the body (initial value
8192). Over the cap, each section drops its oldest rows and ends with
`+N more: <command>` naming the command that lists them; waiting items
and open `plan` entries are never dropped, so the cap yields to them and
the brief then says it is over. The brief opens no file of the worktree;
it reads the database and the base ref. The point is that a session
never needs to open a script to learn where it stands.

### D4. The loop never reads a client

Starting an approved change, running its lanes, landing and parking an
item (`coding-loop/FR-054`) read the loop's own tables and the base ref,
not the ledger, the presence line or any client's session. The ledger is
output of clients for clients. This is checked, not asserted: the test
for `coding-loop/FR-197` runs the loop to its next start with two
databases that differ only in ledger rows and expects the same decision,
and runs a full stub run with no client ever connected. The cost of the
rule is that the ledger cannot gate the loop (a `plan` entry cannot hold
back a start); gating is what `pause`, `priority` and the holds are for,
and they are steered commands (D6).

### D5. Every act is recorded under a person

Each command of `mix lagrange.loop` and of its MCP server, and each
ledger write, records the person, the surface (`cli` or `mcp`) and the
client's session id when it has one. The person is `LAGRANGE_PERSON`
when set, else the Unix account of the process; a shared service account
sets `LAGRANGE_PERSON` per connection. The harness session id arrives
through the plugin's `SessionStart` export (`LAGRANGE_SESSION_ID`). They
go on the run event that `coding-loop/FR-014` already appends for each
command (it names the surface today) and on the ledger row, so `log
--person NAME` and `ledger list --person NAME` answer "who did what"
without a new table. The `agent` and `runner` actors
(`coding-loop/FR-009`) are refused the ledger writes and `handoff`: a
coder or a reviewer is not a client. Alternative: no person, only the
surface (rejected: with two people on `mcp` the log cannot say who).

### D6. A decision on an item is one conditional write

`coding-loop/FR-014` already makes the first answer to a run's ask win.
This change makes that the rule for every waiting item (an ask, an
approval, an accept or a reject, an escalation, a held breaker), keyed
by the item's id. The act runs in one transaction that locks the item's
row, checks that the actor may decide it (`coding-loop/FR-054`: an
orchestrator cannot decide a person's item) and that the answer is one
the item offers, and then, if the item is undecided, writes the decision,
the person and the time and applies the effect. If it is decided, the
act is refused with `already decided by NAME at TIME` and the winning
decision, and writes nothing but an `item_conflict` event; if it is the
same person with the same decision it succeeds with `already applied`
and applies nothing again. An invalid act does not take the win, so a
mistaken first act does not lock the item. `escalate` on a decided item
is a later act and is refused. The loser is not queued and not retried:
the answer to "which of us decided" is the item, and the loser reads the
brief and moves on. Alternatives: a lock held by a session (rejected:
the owner's decision, and a quiet session would block the other);
last-write-wins (rejected: the loser never learns that their answer did
nothing).

### D7. A steering command carries the `rev` it read

Steering is a change to something that outlives one action and that two
people can want different values for: the `priority` list, the `limits`,
the `lanes` count, a ledger entry. Each subject has a `rev`: an integer
from 0, raised by 1 on each accepted change, stored in
`Lagrange.Loop.Store.Subject` (one row per project and subject; ledger
entries carry their own `rev`) and printed by `brief` and `status`. A
command from the MCP server or with `--by orchestrator` must carry the
`rev` it read; the update is `where rev = :read`, so it is one
conditional write and needs no session state. On a mismatch it is
refused as `stale` with the subject, the current `rev` and value, the
person who set it and when, and a `steer_stale` event is appended. A
missing `rev` is refused, because a chat that did not read the subject
is the case the check exists for. A person at a terminal without
`--by orchestrator` may omit it and then acts on the current `rev`:
they read the value in the same moment, and a prompt for a version
would be friction with no gain. A retry by the same person of a command
whose effect is already the current value, with the `rev` one behind,
reports `already applied`. Different subjects do not conflict; two
people who steer different things both succeed. `pause`, `resume` and
`stop` stay idempotent as `coding-loop/FR-014` has them (stopping a
stopped loop is not an error, so no version is needed). Alternatives: a
version on the whole project (rejected: any write would make every
other client's steer stale, and people steer different things); a
merge of the two values (rejected: the order of a priority list has no
meaningful merge, and the refusal is cheap).

### D8. Triggers are three inputs to one check

`handoff --check` takes the facts and answers `due: compaction`,
`due: context`, `due: landings` or `due: none`, with the figures. The
compaction flag, the context size and the session's start time come from
the plugin hook and the session, which read them from the harness (the
`SessionStart` source `compact`; the last assistant line's input,
cache-read and cache-creation tokens in the transcript); the landing
count is read by the check from the loop's events since the session's
start. The session's start is the time of its first `brief
--orchestrator`, which the hook records in a client file under the git
common directory (`gatehouse/orchestrator-client-<session id>`) and
passes as a fact. The hook reads an exported copy of the three settings
(the pattern of `run-a-person-gated-command-after-a-chat-answer` D7: a
JSON file beside the build, rewritten by `session-start.sh`), so no
Elixir starts on a tool call, and it speaks only to a session that has a
client file. It emits its instruction as additional context once per
trigger per session. It never stops a tool call. Starting values:
`on_compaction: true`, `context_tokens: 250000`, `landings: 5`; they
are settings, not claims.

### D9. Hand-off is a client-side convenience

`handoff --reason R --next TEXT` writes the person's `plan` entry
`next:<person>` and prints the body's `state-hash:` and one line,
`resume: <command>`, where the command starts a fresh agent session in
the project directory whose first prompt names the orchestrator skill
and `brief --orchestrator`. It takes no lock, refuses nothing, and
changes nothing for another person's client: the old session may even
keep working until the person closes it, and both of them are clients
of the same database. The fresh session's `brief --orchestrator` prints
a body whose `state-hash:` equals the one printed at hand-off if
nothing was written since, plus the `next:<person>` entry; if something
was written, the hash differs and the body shows what. In the desktop
app the skill calls the session hand-off tool with the resume prompt as
the remaining plan; elsewhere it ends its turn with the `resume:` line
as its last line. It never ends with a question (`coding-loop/FR-122`).
Because hand-off is only "start a new client from the brief", a session
that crashes or is lost needs no recovery: a new one runs the same
`brief`.

### D10. After a compaction, the brief is the only recovery

The compacted summary is a fallback, not the record. The skill's rule:
after a compaction the first loop call is `brief --orchestrator`, and a
file is read only by range or search for a stated reason, never whole to
"remember". A compaction is also a trigger (D8), so the usual path is
to hand off at once and spend the next session's first turn on the
brief. After `stale` or `already decided` the same rule applies in
small: read the brief again, do not repeat the act and do not undo the
other person's.

## Risks / Trade-offs

- **The ledger drifts from what the orchestrator did.** An entry
  missing from the ledger is missing from every client's brief. The
  skill writes the entry in the same step as the act (a lane start, a
  decision); the check on the skill reads that sentence, and the
  `ledger list` of a long session is a reviewer's evidence.
- **Two people undo each other by turns.** A refused steer tells the
  loser the fresh value, but nothing stops them from setting it back
  with the new `rev`. That is a conversation between people, not a
  race; the `steer_stale` and the log by person make it visible. No
  rule would be better than a person's judgement here.
- **A hook mis-measures context.** The transcript format belongs to the
  harness; a line without usage leaves the size unknown and the trigger
  silent, and the compaction and landing triggers still fire.
- **A client written before `rev` omits it.** A chat tool call without a
  `rev` is refused with the missing field named, and the tool
  description and the skill say where to read it. This is deliberate:
  the quiet alternative is the overwrite this change removes.
- **Hand-off costs a brief.** A fresh session pays the brief once
  instead of the whole context on every turn; the cap bounds it.
- **An invalid first act is free; a valid one is final.** A person who
  answers an ask wrongly cannot take it back through the same item (the
  loop has already resumed). Correcting it is a new act on whatever the
  loop did next, as `coding-loop/FR-014` already works.

## Enforcement

`coding-loop/FR-196` is tested in
`packages/lagrange_loop/test/lagrange/loop/orchestrator_test.exs` over
the loop's test database and fixture events. `coding-loop/FR-197` is in
`.../clients_test.exs`, `coding-loop/FR-206` in `.../item_decision_test.exs`
and `coding-loop/FR-207` in `.../steer_rev_test.exs` (the concurrent
scenarios run 20 rounds of two simultaneous acts against the test
database). `coding-loop/FR-198` is tested in
`.../orchestrator_handoff_test.exs` and, for the hook, in
`packages/gatehouse_openspec/test/claude_plugin_orchestrator_handoff_test.exs`
through the plugin test harness with fixture transcripts.
`coding-loop/FR-199` is tested by reading the skill's files in the same
plugin test, by the name check of `coding-loop/FR-121`, and by live-tier
scenarios against the stub loop server of `ship-the-orchestrator-skill`.

## Starting values

These are starting guesses, not measurements. Each is to be replaced by
the first measured week (rows in `docs/agents/measurements.md` marked
`MEASURED <date>`, from the weekly report's orchestrator overhead), and
none is a claim about cost.

| Value | Starting guess | Where it is set |
|---|---|---|
| `context_tokens` | 250000 | `loop: [orchestrator:]` |
| `landings` | 5 | `loop: [orchestrator:]` |
| `on_compaction` | true | `loop: [orchestrator:]` |
| `presence_minutes` | 30 | `loop: [orchestrator:]` |
| `brief_bytes` | 8192 | `loop: [orchestrator:]` |
| Entry text cap | 280 characters | this spec |
| Decisions in the brief | the ten latest | this spec |

## Open Questions

None blocking. Noted for the person:

- The starting values above are guesses; the weekly report's
  orchestrator overhead shows whether to move them.
- Whether the landing queue of `land-every-lane-through-one-queue`
  should replace the `merge` kind outright once it lands (this change
  assumes yes, in a later task of that change).
- The change keeps the name `hand-the-orchestrator-to-a-fresh-session`
  because two sibling drafts cite it; its content is now wider (many
  clients, one loop). A rename such as `let-many-clients-drive-one-loop`
  would need those citations updated in the same commit.
