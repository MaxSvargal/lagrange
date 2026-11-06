## Context

`drive-a-loop-from-a-chat-within-limits` makes the loop code and the
chat a replaceable driver: the loop's database decides each command
(`coding-loop/FR-014`), items queue for the orchestrator
(`coding-loop/FR-054`) and `status` shows what waits (`coding-loop/FR-037`).
`ship-the-orchestrator-skill` tells a session how to orchestrate and
starts it with six reads. What neither holds is the part of the picture
that only the orchestrator knows: the lanes it started, what it queued
to merge, the questions it asked and has not had answered, and the
reasons for its decisions. It keeps them in its context, which a
compaction shortens and a long run makes expensive: every turn resends
the context, and the owner's run reached 90% of the weekly limit.

The loop database is Postgres through Ash (`Lagrange.Loop.Store`), one
per machine (`coding-loop/FR-008`). The loop's commands run from `mix
lagrange.loop` and from `mix lagrange.loop mcp`, whose connection is one
chat's. A Claude Code `SessionStart` hook receives `source` (`startup`,
`resume`, `clear` or `compact`) and may export environment variables; a
`PostToolUse` hook receives `session_id` and `transcript_path`, and the
transcript's assistant lines carry token usage.

## Decisions

### D1. The ledger holds pointers, five kinds, one row each

`lane` (a change started as a lane: branch, state), `merge` (a lane's
place in the orchestrator's merge order), `question` (asked of the person
in chat, with the recommended answer), `decision` (what was decided and
why) and `plan` (the next steps). Each entry: project, kind, key, state,
text of at most 280 characters, `data` (a small map such as branch or
sha), the holder that wrote it, and times. States by kind: `lane`
`running`, `handed_back`, `landed`, `parked`; `merge` `queued`,
`merging`, `landed`, `conflict`; `question` `open`, `answered`,
`dropped`; `plan` `open`, `done`; `decision` has none and is never
edited. A key is unique per project and kind; `put` with a known key
updates its state and text. The 280-character cap is the design: an
entry points at the repository (a change, a branch, a log line); it does
not copy a file or a report into the database. Alternative: a free-text
notes file (the memory-file habit this change replaces; rejected: it is
read whole, it cannot be sorted or capped, and it is one writer's).

### D2. Lane mode uses the same ledger

Lane mode runs without the loop's runner, not without its database:
`mix lagrange.loop setup` creates the database and the brief and ledger
commands need only it. In lane mode the `lane` and `merge` sections
come from ledger entries the orchestrator writes; in loop mode the
loops' own state is read from the store and the ledger adds what the
orchestrator holds. Alternative: a repository file for lane mode
(rejected: two stores and two readers for one picture; the lease needs
the database's row lock either way).

### D3. The brief is a pure function and is capped

Sections, in this order: header (project, base sha, a hash of the
settings the cycle uses and their values: plan, models per radius,
`session_tokens`, `batch_tasks`, lanes, staging host); loops and lanes;
merge queue; the orchestrator's inbox (count, then the ten oldest);
the person's inbox and the open `question` entries with their
recommended answers; holds and the budget block as `status` prints
them; open `plan` entries and the ten latest decisions. Rows sort by
their stored times and keys, never by the clock, and the body carries
no "now"; so two runs with no write between them print the same bytes,
and a final `state-hash:` line is the hash of the body. The lease is
shown on a line outside the hashed body, because a fresh session holds a
different lease than the old one. `brief_bytes` caps the body (initial
value 8192). Over the cap, each section drops its oldest rows and ends
with `+N more: <command>` naming the command that lists them; open
`question` and `plan` entries are never dropped, so the cap yields to
them and the brief then says it is over. The brief opens no file of the
worktree; it reads the database and the base ref. The point is that a
session never needs to open a script to learn where it stands.

### D4. One lease row per project

The project is the repository's identity on the host (the real path of
its git common directory), so linked worktrees share it and two
repositories do not. The row holds the holder (a Unix account and a
session id), `acquired`, `renewed` and a state, `held` or
`handing_off`. The session id is `LAGRANGE_ORCHESTRATOR_ID` when set (the
plugin's `SessionStart` hook exports the harness session id) and the
MCP connection's id otherwise. Acquire is one transaction under the
row lock (as `coding-loop/FR-014` already decides a command): granted
when the row is absent, lapsed (`renewed` older than `lease_minutes`,
initial value 30) or `handing_off`; otherwise refused with the holder,
the account and the age of its last renewal. Every command that takes
`--by orchestrator`, every ledger write and `brief --orchestrator`
renews or, when the lease is free, takes it. A command by a session that
is not the holder while the lease is held is refused; the read commands
(`status`, `inbox`, `log`, `brief --read-only`) are never refused, so a
second chat can look. `GATEHOUSE_ACTOR` `agent` and `runner` never
acquire, so a coder or reviewer cannot become the orchestrator
(`coding-loop/FR-009`). Only a person's `lease release` frees a held,
unlapsed lease; the orchestrator never forces. Alternatives: a lock file
(rejected: stale locks and no row lock to decide a race), no lease and
trust the skill (rejected: two accounts on one project is now a real
case).

### D5. Triggers are three inputs to one check

`handoff --check` takes the facts and answers `due: compaction`,
`due: context`, `due: landings` or `due: none`, with the figures. The
compaction flag and the context size come from the plugin hook, which
reads them from the harness (the `SessionStart` source `compact`; the
last assistant line's input, cache-read and cache-creation tokens in the
transcript); the landing count is read by the check from the loop's
events since the holder's `acquired` time. The hook reads an exported
copy of the three settings (the pattern of
`run-a-person-gated-command-after-a-chat-answer` D7: a JSON file beside
the build, rewritten by `session-start.sh`), so no Elixir starts on a
tool call, and it speaks only to the session that holds the lease (the
holder id file written by `brief`). It emits its instruction as
additional context once per trigger per session. It never stops a tool
call. Initial values: `on_compaction: true`, `context_tokens: 250000`,
`landings: 5`; they are settings, not claims.

### D6. Hand-off is a command and a skill step

`handoff --reason R --next TEXT` writes the `plan` entry `next`, sets the
lease `handing_off` and prints one line, `resume: <command>`, where the
command starts a fresh agent session in the project directory whose
first prompt names the orchestrator skill and `brief --orchestrator`.
The old holder's next act is refused as `handed_off`. A fresh session's
`brief --orchestrator` acquires the lease and prints a picture whose
`state-hash:` equals the one the old session printed last, plus the
`next` entry. In the desktop app the skill calls the session hand-off
tool with the resume prompt as the remaining plan; elsewhere it ends its
turn with the `resume:` line as its last line. It never ends with a
question (`coding-loop/FR-122`).

### D7. After a compaction, the brief is the only recovery

The compacted summary is a fallback, not the record. The skill's rule:
after a compaction the first loop call is `brief --orchestrator`, and a
file is read only by range or search for a stated reason, never whole to
"remember". A compaction is also a trigger (D5), so the usual path is
to hand off at once and spend the next session's first turn on the
brief.

## Risks / Trade-offs

- **The ledger drifts from what the orchestrator did.** An entry
  missing from the ledger is missing from the brief. The skill writes
  the entry in the same step as the act (a lane start, a question, a
  decision); the check on the skill reads that sentence, and the
  `ledger list` of a long session is a reviewer's evidence.
- **A hook mis-measures context.** The transcript format belongs to the
  harness; a line without usage leaves the size unknown and the trigger
  silent, and the compaction and landing triggers still fire.
- **A lapsed lease takes a live orchestrator by surprise.** A session
  that goes quiet for `lease_minutes` loses the lease on the next
  taker's acquire; its next act is refused with the new holder named, so
  it stops instead of deciding twice.
- **Hand-off costs a brief.** A fresh session pays the brief once
  instead of the whole context on every turn; the cap bounds it.

## Enforcement

`coding-loop/FR-196` and `FR-197` are tested in
`packages/lagrange_loop/test/lagrange/loop/orchestrator_test.exs` over the
loop's test database and fixture events. `coding-loop/FR-198` is tested
in `packages/lagrange_loop/test/lagrange/loop/orchestrator_handoff_test.exs`
and, for the hook, in
`packages/gatehouse_openspec/test/claude_plugin_orchestrator_handoff_test.exs`
through the plugin test harness with fixture transcripts.
`coding-loop/FR-199` is tested by reading the skill's files in the same
plugin test, by the name check of `coding-loop/FR-121`, and by a
live-tier scenario against the stub loop server of
`ship-the-orchestrator-skill`.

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
| `lease_minutes` | 30 | `loop: [orchestrator:]` |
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
