## Why

The owner ran an orchestrator on 2026-11-06 and 2026-11-07 until the
weekly token limit stood at 90%. The session ran long, survived a
context compaction, and every turn resent the whole context. After the
compaction it re-read five whole scripts and a large hook to remember
what it had been doing. The owner's decision about the loop is that the
loop is code and the chat is replaceable
(`drive-a-loop-from-a-chat-within-limits`: a model that holds state
"loses them when its context is compacted"). The orchestrator's own
state does not follow that rule yet, and the owner has since corrected
the shape of the fix: the loop must not depend on any one orchestrator.

- **The orchestrator's picture lives in its context.** Which lanes run,
  what waits to merge, and why it decided what it decided are in the
  chat. The loop database holds the loop's runs, items and holds
  (`coding-loop/FR-037`, `coding-loop/FR-054`), but nothing holds the
  orchestrator's lanes, merges and decisions, and no command prints the
  whole picture. The skill's session start runs six reads (`status`,
  two inboxes, `results`, `roadmap`, `metrics`) and a friction report,
  and they do not hold those.
- **Nothing ends a long session.** Compaction is lossy and the context
  that survives it is still resent on every turn. No rule says to leave
  the session; the cheapest fix is a fresh one that starts from the
  records.
- **Two people cannot drive one loop safely.** Several chats can drive
  one loop without a race for a run's ask (`coding-loop/FR-014`), but
  every other item and every steering command is last-write-wins: two
  people who each connect an orchestrator can answer, approve or
  reprioritize over each other without either being told. The owner now
  runs more than one project, more than one account, and more than one
  person on a project.

The owner's decision of 2026-11-07, which replaces the first form of
this draft (one orchestrator per project, held by a lease): two or more
people, each from their own orchestrator session (a local agent over
MCP, or over SSH), connect to the same project's loop at the same time.
The loop runs by itself with no orchestrator connected. An orchestrator
is a thin client of the loop database and never the owner of state.
Concurrency is settled per action, not per session, and sessions are
never shared.

The owner's request of 2026-11-07, for the three drafts of this lane:
"make proposals into the platform so the platform learns and develops
itself from experience and metrics". This draft is the first: the
platform holds the orchestrator's state, so a session is disposable and
a second one is harmless.

The figures behind the owner's run are the owner's report, not a
measurement: no transcript of that session has been ingested yet. This
change adds no unmeasured number to a requirement; the thresholds below
are settings with starting values that the weekly report
(`report-cost-speed-and-quality-each-week`) shows the effect of.

## What Changes

- **An orchestrator ledger in the loop database** (`coding-loop/FR-196`).
  Entries of four kinds, `lane`, `merge`, `decision` and `plan`, each
  short (a pointer, not prose), written with `mix lagrange.loop ledger`
  and its MCP tool. Questions are not a ledger kind: the loop's waiting
  items (`coding-loop/FR-054`) are the one question queue.
- **One command prints the same picture to every client**
  (`coding-loop/FR-196`). `mix lagrange.loop brief --orchestrator`
  prints, in a fixed order and within a byte cap, the loops and lanes,
  the merge queue, the waiting items with their recommended answers,
  the holds and the budget block, the open plan and the latest
  decisions, the settings the cycle uses and the version of each
  steerable subject. Two runs with no write between them print the same
  bytes whoever runs them and whenever they joined, so a fresh session,
  a second person and a late joiner all see what an old session sees.
- **The loop needs no client; each act is recorded under a person**
  (`coding-loop/FR-197`). Starting, running, landing and parking items
  never read the ledger or any session. Every command and ledger write
  records the person, the surface and the session, and `log --person`
  filters by it.
- **The first valid act on an item wins** (`coding-loop/FR-206`). An
  answer, an approval, an accept or a reject is an event keyed by the
  item. A later act by someone else is refused with `already decided by
  NAME at TIME`; a repeat by the winner is a no-op.
- **A steering command carries the version it read**
  (`coding-loop/FR-207`). `priority`, `limits`, `lanes` and a ledger
  entry each have a `rev`; a command from a chat applies only to the
  `rev` it read, and a stale one is refused with the fresh state.
- **Hand-off is a convenience of one client** (`coding-loop/FR-198`). A
  compaction, a context size past a setting and a batch of landings
  each make `handoff --check` answer `due`. `handoff` records that
  person's next step and prints one resume command; it takes and
  releases nothing. A plugin hook raises the compaction and size
  triggers in the client session.
- **The skill starts from the brief and hands off** (`coding-loop/FR-199`).
  The orchestrator skill's session start becomes `brief --orchestrator`,
  its cycle writes the ledger as it works and carries the `rev` it read,
  and at a trigger it hands off: in the desktop app through the session
  hand-off tool, elsewhere by printing the resume command as its last
  line.

## Non-Goals

- A lease, a lock or a leader among orchestrators. No client owns the
  project; the first draft's lease (`coding-loop/FR-197` as first
  written) is dropped.
- Sharing a session between people. Each person runs their own
  orchestrator session; the only thing they share is the database.
- Moving the loop's own state. Runs, tasks, items and holds already live
  in the loop database; the brief reads them through the commands that
  exist (`status`, `inbox`, `results`, `roadmap`).
- Making any unattended work depend on a client. The loop goes on with
  no chat (`coding-loop/FR-054`); it is the property
  `coding-loop/FR-197` states and tests.
- Choosing the orchestrator's model or trimming what its subagents
  report. `route-each-task-to-the-cheapest-model-that-passes` and
  `learn-agent-practices-from-run-metrics` own those.
- Several machines sharing one project's loop. One loop runs on one host
  (`run-the-loop-the-same-on-every-host`); clients reach that host's
  database over MCP or SSH.
- Merging or ordering what two people ask for. A losing act is refused
  and told who won; the loser decides again from the fresh state.
- A new store for lane mode. Lane mode reads and writes the same ledger;
  only the loop's runner is absent. The landing queue of
  `land-every-lane-through-one-queue` replaces the `merge` entries when
  it lands; this change does not wait for it.

## Metric

- Whole-file re-reads by an orchestrator after a compaction: the 2026-11-06
  run re-read five scripts and a hook (the owner's report); target none,
  because the first loop call of a resumed session is `brief`. Measured
  by the waste signals of `learn-agent-practices-from-run-metrics` once
  they exist.
- Orchestrator overhead tokens per accepted landed task
  (`report-cost-speed-and-quality-each-week`, overhead): not measured
  yet; the weekly report sets the baseline in its first four weeks.
- Orchestrator sessions longer than the context-size setting: target
  none; each is a missed trigger.
- `item_conflict` and `steer_stale` events per week, per project: no
  target. They count how often two people act on the same thing, and the
  weekly report shows the counts so the owner can see whether a project
  needs a clearer split of work.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-196` to `coding-loop/FR-199`, and
  `coding-loop/FR-206` and `coding-loop/FR-207`.

## Impact

- `packages/lagrange_loop`: resources `Lagrange.Loop.Store.LedgerEntry`
  and `Lagrange.Loop.Store.Subject` (the `rev` of each steerable
  subject) with their migration and snapshot, the decision fields on the
  item row (winner, person, time, decision), `Lagrange.Loop.Orchestrator`
  (ledger, brief, hand-off check), the `ledger`, `brief` and `handoff`
  commands of `mix lagrange.loop` and their MCP tools, the `--rev` option
  of `priority`, `limits`, `lanes` and `ledger put`, the person field on
  run events, `log --person`; `loop:` key `orchestrator: [brief_bytes:,
  presence_minutes:, handoff: [on_compaction:, context_tokens:,
  landings:]]`.
- `packages/gatehouse_openspec`: a hook script `orchestrator-handoff.sh`
  and its entries in `hooks/hooks.json`, `session-start.sh` exporting the
  hand-off settings, the orchestrator skill's `SKILL.md`,
  `references/tools.md` and a new `references/handoff.md`.
- `ops` (app `lagrange_ops`): `test/orchestrator_skill_names_test.exs` (the
  three new tool names) and `test/orchestrator_skill_live_test.exs` (live
  tier, the stub loop server).

## Consumers

- Every person who drives a project's loop from a chat. Cost: none to
  adopt; connecting a second client needs nothing. A command from a
  chat now carries a `rev`, and the skill and the tool descriptions say
  so. A session that never calls `brief` still works for reads; for a
  steering command it reads the `rev` from `status`.
- RESHER, axonn, Reelsberry: the same loop database; nothing in a
  product changes.
- Escape hatch: `nil` for `context_tokens:` or `landings:` and `false`
  for `on_compaction:` turn a hand-off trigger off; the ledger, the
  decision rule and the `rev` check stay, because they are what makes a
  second client safe.
