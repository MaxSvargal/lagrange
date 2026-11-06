## Why

The owner ran an orchestrator on 2026-11-06 and 2026-11-07 until the
weekly token limit stood at 90%. The session ran long, survived a
context compaction, and every turn resent the whole context. After the
compaction it re-read five whole scripts and a large hook to remember
what it had been doing. The owner's decision about the loop is that the
loop is code and the chat is replaceable
(`drive-a-loop-from-a-chat-within-limits`: a model that holds state
"loses them when its context is compacted"). The orchestrator's own
state does not follow that rule yet:

- **The orchestrator's picture lives in its context.** Which lanes run,
  what waits to merge, which questions it asked the person and has not
  had answered, and why it decided what it decided are in the chat. The
  loop database holds the loop's runs, items and holds
  (`coding-loop/FR-037`, `coding-loop/FR-054`), but nothing holds the
  orchestrator's lanes, merges, questions and decisions, and no command
  prints the whole picture. The skill's session start runs six reads
  (`status`, two inboxes, `results`, `roadmap`, `metrics`) and a friction
  report, and they do not hold those.
- **Nothing ends a long session.** Compaction is lossy and the context
  that survives it is still resent on every turn. No rule says to leave
  the session; the cheapest fix is a fresh one that starts from the
  records.
- **Nothing keeps two orchestrators apart.** Several chats can drive one
  loop without a race (`coding-loop/FR-014`), but two orchestrators on
  one project would each decide, ask and start lanes. The owner now
  runs more than one project and more than one account.

The owner's request of 2026-11-07, for the three drafts of this lane:
"make proposals into the platform so the platform learns and develops
itself from experience and metrics". This draft is the first: the
platform holds the orchestrator's state, so a session is disposable.

The figures behind the owner's run are the owner's report, not a
measurement: no transcript of that session has been ingested yet. This
change adds no unmeasured number to a requirement; the thresholds below
are settings with initial values that the weekly report
(`report-cost-speed-and-quality-each-week`) shows the effect of.

## What Changes

- **An orchestrator ledger in the loop database** (`coding-loop/FR-196`).
  Entries of five kinds, `lane`, `merge`, `question`, `decision` and
  `plan`, each short (a pointer, not prose), written with `mix
  lagrange.loop ledger` and its MCP tool.
- **One command prints the whole picture** (`coding-loop/FR-196`).
  `mix lagrange.loop brief --orchestrator` prints, in a fixed order and
  within a byte cap, the loops and lanes, the merge queue, the
  orchestrator's and the person's inbox, the open questions with their
  recommended answers, the holds and the budget block, the open plan and
  the latest decisions, and the settings the cycle uses. Two runs with
  no write between them print the same bytes, so a fresh session's
  picture equals the old one's.
- **A lease keeps one orchestrator per project** (`coding-loop/FR-197`).
  The first orchestrator command takes it, every act renews it, and a
  second orchestrator on the same project is refused by name. Projects
  hold their own leases, so loops on other projects do not collide; two
  accounts on one project share the one lease.
- **Hand-off triggers** (`coding-loop/FR-198`). A context compaction, a
  context size past a setting and a batch of landings each make
  `handoff --check` answer `due`. `handoff` records the plan's next
  step, releases the lease for the next session and prints one resume
  command. A plugin hook raises the compaction and size triggers in the
  session.
- **The skill hands off** (`coding-loop/FR-199`). The orchestrator
  skill's session start becomes `brief --orchestrator`, its cycle writes
  the ledger as it works, and at a trigger it hands off: in the desktop
  app through the session hand-off tool, elsewhere by printing the
  resume command as its last line.

## Non-Goals

- Moving the loop's own state. Runs, tasks, items and holds already live
  in the loop database; the brief reads them through the commands that
  exist (`status`, `inbox`, `results`, `roadmap`).
- Making any unattended work depend on an orchestrator. The loop goes on
  with no chat (`coding-loop/FR-054`); a lapsed lease stops nothing.
- Choosing the orchestrator's model or trimming what its subagents
  report. `route-each-task-to-the-cheapest-model-that-passes` and
  `learn-agent-practices-from-run-metrics` own those.
- Forcing a lease away from a live holder. Only a person releases a
  lease that has not lapsed.
- Several machines sharing one project's orchestrator. One loop runs on
  one host (`run-the-loop-the-same-on-every-host`); the lease lives in
  that host's loop database.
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

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-196` to `coding-loop/FR-199`.

## Impact

- `packages/lagrange_loop`: resources `Lagrange.Loop.Store.LedgerEntry`
  and `Lagrange.Loop.Store.Lease` with their migration and snapshot,
  `Lagrange.Loop.Orchestrator` (ledger, brief, lease, hand-off check),
  the `ledger`, `brief`, `lease` and `handoff` commands of `mix
  lagrange.loop` and their MCP tools, and the lease check on commands
  that take `--by orchestrator`; `loop:` key `orchestrator: [lease_minutes:,
  brief_bytes:, handoff: [on_compaction:, context_tokens:, landings:]]`.
- `packages/gatehouse_openspec`: a hook script `orchestrator-handoff.sh`
  and its entries in `hooks/hooks.json`, `session-start.sh` exporting the
  hand-off settings and the holder id, the orchestrator skill's
  `SKILL.md`, `references/tools.md` and a new `references/handoff.md`.
- `ops` (app `lagrange_ops`): `test/orchestrator_skill_names_test.exs` (the
  four new tool names) and `test/orchestrator_skill_live_test.exs` (live
  tier, the stub loop server).

## Consumers

- Every orchestrator session of a project that runs the loop. Cost: none
  to adopt; the first `--by orchestrator` command takes the lease. A
  session that never calls `brief` still works; it reads what it read
  before.
- RESHER, axonn, Reelsberry: the same loop database; nothing in a
  product changes.
- Escape hatch: `nil` for `context_tokens:` or `landings:` and `false`
  for `on_compaction:` turn a trigger off; the ledger and the lease stay.
