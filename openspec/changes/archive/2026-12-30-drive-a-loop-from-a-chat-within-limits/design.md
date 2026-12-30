## Context

`run-a-change-through-a-coding-loop` runs a change's tasks from the
terminal that started it. A person who drives it from another machine or
from an agent chat needs it to outlive that terminal, to hear when a task
waits, to hold it, and to keep its coders within the subscription their
CLI is signed in with.

## Decisions

- **Everything of a run on one machine.** The loop, its worktrees, its
  database and its coder sit together, and a person drives them over SSH
  (`coding-loop/FR-008`). Alternative: the loop on the person's machine
  and the coder on a server. Rejected: the coder edits the worktree and
  the runner grades the same worktree, so either the worktree or the gate
  would run on two machines, with two copies of the branch and the hooks.
- **The loop is code; the person's chat is the orchestrator.**
  Scheduling, state, grading and bounds stay in the engine, because a
  model that holds them loses them when its context is compacted or its
  process ends, cannot replay why it skipped a task, and drifts over a
  long run. The owner's decision of 2026-11-05 sets the roles:

  | Role | Who | Decides | Never |
  |---|---|---|---|
  | Person | a human | the proposal and specs; the escalation items (`coding-loop/FR-054`); `accept` and `reject` of landed changes; lifting the change-request breaker; production | - |
  | Orchestrator | the agent in the person's chat, through `mix lagrange.loop mcp` | approvals that need no person (`approve --by orchestrator`); `priority:`; the loop's questions it can answer; an out-of-turn staging deploy or a staging pause | anything unattended depends on it: it runs only while the chat is open |
  | Runner | deterministic code, no model | order, locks, queue, batches, grading, landing, reverts, the staging deploy by rule, each item's addressee | judgment a rule cannot state |
  | Planner | one model session per change | design, tasks, the proposed contract, a replan | what runs, any approval |
  | Coder | a model session per batch | the task's code and tests | commits, ticks, the specs |
  | Reviewer | a read-only model session | verdicts | any write |

  The orchestrator acts through the same commands as the person, marked
  `--by orchestrator` (`coding-loop/FR-009`), so `log` tells the two
  apart. Alternative: the chat spawns and watches coder sessions
  itself. Rejected for the reasons above; it stays fine for one-off
  parallel work outside the loop.
- **The loop's questions go to the orchestrator first**
  (`coding-loop/FR-054`). Most of what the loop asks (a park on a spent
  bound, a request rejected twice, a plan finding, an overflow the
  planner could not decide, a staging failure) is a question an agent
  that reads the evidence can answer or turn into a note. Sending all of
  it to the person made the person the loop's bottleneck for questions
  they would answer by asking the chat. So the runner computes each
  item's addressee from the item alone, by a fixed table: the escalation
  list that `keep-people-on-the-specs-and-agents-on-the-code` records
  (principles and `openspec:` settings, an unresolved spec finding or a
  contradiction, a contract wider than its proposal or touching tenant
  isolation, money, security or lost data, landed results, the
  change-request breaker) goes to the person through `on_wait`;
  everything else queues for the orchestrator. The table is in the
  runner, not in the orchestrator's judgment, so an orchestrator cannot
  keep an escalation item from the person, and `--by orchestrator` on a
  person's item is refused. The orchestrator can always widen the
  person's share with `escalate`. Because the orchestrator runs only
  while a chat is open, its items queue and hold only the run they name;
  the person's idle digest counts them (`coding-loop/FR-025`), so a
  person who opens no chat still learns that questions wait.
  Alternatives: everything to the person (rejected by the owner: the
  person repeats the orchestrator's reading); the orchestrator required
  for progress (rejected: nothing unattended may depend on an open
  chat); an orchestrator item that escalates itself after a timeout
  (rejected for now: it turns the person's channel into a timer, and
  the digest's count already reaches them; revisit if queued items age
  past a day in practice).
- **The escalation list matches the person's list in
  `keep-people-on-the-specs-and-agents-on-the-code`, and staging stays
  with the orchestrator** (debt 68 of the 2026-11-05 register). That
  change's list also names a production deploy or push and spending
  over the budget; `coding-loop/FR-054` now names both (the budget as a
  start over the weekly budget and the machine's `budget` hold of
  `coding-loop/FR-064`). A staging deploy, its failure and a staging
  pause are the orchestrator's by the roles table, so FR-054 says
  outright that they are not escalation items, and `FR-054/S1` checks a
  staging failure queues for the orchestrator. The approved change's
  design paragraph predates this routing, so the reconciliation is
  proposed as its SCR-001 rather than edited in place; the two texts
  agree on the list, and this one adds the addressee rule.
- **MCP over standard input and output.** The chat names a command such
  as `ssh server 'cd /srv/product && mix lagrange.loop mcp'`, so the
  server opens no port and the person's SSH key is the only credential.
  The answer tool is the person's act: a product's agent settings should
  not pre-approve it, so the chat asks before it answers. A coder cannot
  reach the server because `:delegated_cli` already starts every agent
  with `--strict-mcp-config` and only the servers its caller names
  (`cli/args.ex`); the loop names none (`coding-loop/FR-009/S2`).
- **A command, not a channel, tells the person.** `on_wait` is a shell
  command the product configures, fed JSON on standard input. A loop is a
  dev tool with no members, so the platform's member notifications have
  nobody to address; a command reaches a Telegram bot, a desktop
  notification or mail with the secret in the server's environment.
  Alternative: send through `lagrange_kernel` notifications. Rejected:
  it would need a person record in a dev database.
- **Pause is not stop.** `stop` ends the loop's process and leaves runs
  for `--from`; `pause` keeps the process and its place, so `resume`
  needs no run id. Both take effect between steps, for the reason `stop`
  does: a turn cut in half leaves a worktree no check graded.
- **A limit belongs to an account.** The owner's direction of 2026-11-08:
  there are several agent accounts, and a refusal names one. The loop
  knows its account from the agent CLI's configuration directory
  (`CLAUDE_CONFIG_DIR`, else `~/.claude`), where the CLI keeps its
  sign-in and its usage state. Each OS account has its own home, its own
  host profile (`$XDG_CONFIG_HOME/lagrange/loop_host.exs`), its own
  credential in its environment and, by the profile's `database`, its own
  loop database, so the loops of one account share a database and a
  configuration directory and the loops of another share neither. The hold
  is a row of `holds` with the target `limit:<configuration directory>`,
  checked before each coder turn against the loop's own account, so it
  holds the loops of that account and no others even when two accounts
  point at one database (`coding-loop/FR-013/S4`).
- **Limits are the machine's, not a loop's.** The turn limit, unlike the
  refusal's hold, draws on the machine's lanes, so it lives in the loop database, one
  row per machine. A limit is checked before a turn starts: the runner
  cannot stop a CLI turn halfway without losing it. An unset limit is
  shown as none, as `metering/FR-005` asks of a cap nobody enforces. The
  token window is deferred: the refusal below already holds the machine
  when the subscription is spent.
- **The loop runs as one node per machine, and its limit and holds are
  rows, not Oban queue settings.** The owner's review asked whether an
  Oban queue `limit` and `Oban.pause_queue/2` (`deps/oban/lib/oban.ex`,
  `pause_queue` and `resume_queue`) could carry them. They cannot:
  `StageWorker` starts a stage and returns, so a running stage holds no
  queue slot (`workers/stage_worker.ex:11-13`), and a queue `limit`
  bounds starts, not running turns; and `SettleStageWorker` shares the
  `:stages` queue (`workers/settle_stage_worker.ex:20`), so pausing it
  would also hold the settle of the turn in progress and its check would
  not run, breaking `coding-loop/FR-011/S1`. The pipeline's `stage_cap`
  (`max_children:` of the per-pipeline supervisor, `stage_runner.ex:6-8`)
  does cap running stages, but it is read at boot
  (`pipeline/dsl/extension.ex:450`) and cannot follow `limits`. So the
  turn limit and holds stay loop rows read before each turn starts, and
  `stage_cap` stays the node's ceiling above them.
- **A spent subscription is a wait, not a failure.** Today `result_refusal/1`
  (`cli/events.ex:713`) reads a refusal only from `API Error: NNN`, so a
  usage-limit message with `is_error: true` and `subtype: "success"`
  classifies as `{:ok, :success}`, and the check that follows fails on
  an unchanged diff and spends a repair. `model-access/FR-066` reads it as
  `:quota` with the reset time in `retry_after_ms`, and the loop waits the
  refused turn's account, since every other turn on it would be refused the
  same way. The stream names the refusal as a `rate_limit_event` with status
  `rejected`, its `resetsAt` (epoch seconds) and its `rateLimitType`
  (`seven_day` is `:quota`, any other `:rate_limit`); a `result` with
  `is_error` and the usage-limit message is read the same way when no such
  event came.
- **The loop's database is the one place a command is decided.** Several
  chats are several MCP servers over several SSH connections, all
  writing to one database. Each command takes the run's row lock, reads
  the state and acts or refuses, as `Lagrange.Engine.Cancellation`
  already does for two cancels (`cancellation.ex`). No chat holds state
  the loop needs; a chat that closes loses nothing.
- **One hold for every target.** A loop, the machine, and the targets
  later drafts name (the change-request breaker of `coding-loop/FR-036`)
  are held the same way: a row naming target, reason, setter and lift,
  listed in `status`. Each later draft adds a target, not a pause of its
  own.
- **The inbox is what waits on a decision, and says on whom.** The
  orchestrator and then the person are the last steps of the loop's
  ladder (repairs, one restart, a change request, the reviewer), so
  `status` leads with the items only they can move, each with its
  addressee, why it reached them and where the evidence is
  (`coding-loop/FR-037`); `on_wait` and the digest carry the same item.
  `inbox --wait` lets an open chat block on the next item instead of
  polling `status`.
  A tool is added by adding a subcommand (`coding-loop/FR-009`); the
  loop's agents get none, so nothing in a coder's or reviewer's session
  can answer, approve or resume.

## Deferred

- **`--rule NAME` and `--stream NAME` hold targets.** Standing rules are
  deferred (`approve-small-work-by-a-standing-rule`) and no draft left
  holds a stream (`revert-a-red-base-and-stop-on-cost` defers its
  breaker). Build with the first draft that holds one.
- **The token window** (`coding-loop/FR-012/S2`, the id stays reserved).
  The `:quota` refusal (`model-access/FR-066`) already holds the machine
  until the reset. Build when a product needs to leave part of its
  subscription for people: a rolling count of `extract_usage/1`'s tokens
  per machine, checked before a turn.

## Reuse record

- `Lagrange.Engine.Mcp`'s conventions for `mix lagrange.loop mcp`: a
  tool's failure is an `isError` result, never a JSON-RPC error. The
  server is `Lagrange.Loop.Mcp`, one tool per command.
- `Lagrange.ModelAccess.Backend.Refusal` with `:rate_limit`, `:quota` and
  `retry_after_ms`, already the shape of a provider's refusal.
- Not `concurrent_run_cap` for the turn limit: it is a per-tenant column
  of `TenantAdmission`, and `Admission.occupy` skips the cap for a
  resuming run, so a repair would pass it. The loop counts its own turns.
- `lagrange_model_access` `:delegated_cli`'s `--strict-mcp-config`,
  which keeps the loop's server from its coders.
- `Lagrange.Engine.Cancellation` for one decision per run under its row
  lock.

## Risks / Trade-offs

- **The addressee table misses a case.** An item the table sends to the
  orchestrator may still need the person, for example a park whose
  findings reveal a money rule the change did not name. The orchestrator
  escalates it; when no chat is open the item waits, holding only its
  change, and the digest counts it. The table grows when a review of
  escalated items shows a kind the orchestrator always escalates.
- **`--by orchestrator` is the caller's word.** Nothing in a command
  tells a person's keystroke from the orchestrator's call, the gap
  `keep-people-on-the-specs-and-agents-on-the-code` records. The harness
  asking before each call that is not pre-approved is the guard.

- **A chat answers an ask the person did not give.** The answer tool is
  not pre-approved, so the person sees each answer before it goes; the
  answer is a run event with the words sent, and `log` shows it.
- **The usage-limit message is the harness's wording, not an API.** A new
  harness version may change it, and the turn would read as a success
  again. The fixture is recorded from a real run, and a result with
  `is_error: true` that matches nothing is a run event the person sees.
- **The token window is an estimate.** The harness's count is not the
  subscription's meter; a window set too high meets the refusal, which
  still pauses the machine correctly, only later.
- **A server holds the product's code and the agent's credentials.** The
  product's own rules decide what may be on it; the loop adds no copy of
  either to the person's machine.

## Enforcement

The MCP server calls the same functions as the command line, so it can do
nothing the command line cannot; the coder's lack of it is checked by
`coding-loop/FR-009/S2`. `resume` reads `GATEHOUSE_ACTOR` and refuses an
agent (`coding-loop/FR-011/S4`). A test per scenario runs the loop over a
fixture repository with a scripted CLI in place of the agent.

## Open Questions

None.
