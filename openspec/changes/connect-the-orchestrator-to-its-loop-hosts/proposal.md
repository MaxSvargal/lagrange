## Why

The owner asked on 2026-11-14 for the orchestrator to work for any
operator the way it works for the owner today:

> The operator clones the product repository, installs the dependencies
> and runs one mix install task that installs Lagrange with its skills.
> In their harness (Cursor, Claude Code, Codex) they see the skill. On
> start the orchestrator expects the address of the server or servers
> where Lagrange is installed, and asks the user if none was given. The
> orchestrator and the local platform can then run deploys, start
> autonomous loops and watch them remotely. It can also run a local loop,
> or work with the harness's own sub-agents in parallel with the
> autonomous loop, but it prefers to run tasks remotely. At the very
> start it connects to the loop and tells the user, like a dashboard,
> about itself, its capabilities, the current situation, statuses,
> metrics, observations, proposals and tasks in work, taking the data
> from Lagrange's commands.

Most of the machinery is approved and not built: the loop's MCP server
(`drive-a-loop-from-a-chat-within-limits`, task 1.2), the shared brief
(`hand-the-orchestrator-to-a-fresh-session`, `coding-loop/FR-196`), and
the one store for orchestration state
(`keep-orchestration-state-in-one-store`). What no change covers:

- **Where the loop lives.** The skill assumes one `lagrange-loop` MCP
  entry that a person registered by hand, with the host written into the
  command. No command records the hosts, checks them, or registers them
  for a harness. A session whose MCP entry fails (this one, on
  2026-11-14: `lagrange-loop` closed its connection at start) has no
  defined fallback and no way to ask for an address.
- **One install for three harnesses.** `mix lagrange_gen.install` adds
  the gates; `mix gatehouse.openspec.skills --agents claude,cursor`
  copies the skills. They are two steps, and Codex is not a target.
- **Where work runs.** The skill's two modes are exclusive: loop mode
  forbids local coders, lane mode runs everything on the workstation.
  The owner's practice since 2026-11-06 is a mix: heavy gates, prepush
  and loops on the server; drafts, reads, reviews and short lanes on the
  workstation, side by side. The rule lives in memory files, not in the
  skill. On 2026-11-14 the workstation reached a load average of 94 with
  lanes queued behind one local gate seat for over two hours, while the
  server's prepush seat ran free.
- **The opening.** The session start gathers six commands and then
  writes "what moved". It does not tell a new operator who the
  orchestrator is, what it can do on their hosts, or what it observes
  and proposes; a new operator learns that by asking.
- **The practices.** Twenty-odd working rules the owner corrected into
  the orchestrator (questions as text with a pick, person commands run
  after a yes, an exact base in each lane brief, react to every verdict,
  one prepush per batch) live in one person's memory directory.
- **Questions only when asked for.** The owner asked on 2026-11-14
  (translated from Russian):

  > The orchestrator skill must not only propose next moves, options and
  > decisions, but also ask questions and be proactive.

  The skill writes
  a question batch only in its opening; an unanswered spec change
  request, a draft only a person can approve, a missing consent or a
  red verdict's cause waits until the operator happens to ask.

## What Changes

- **Loop hosts are a person's setting outside the repository**
  (`coding-loop/FR-404`). `mix lagrange.loop hosts add NAME SSH_TARGET
  --dir PATH`, `hosts`, `hosts check` and `hosts remove` keep a
  user-scope file of hosts per product. No address, user or credential
  is written into a repository file; SSH keys stay with the person's SSH
  agent.
- **One install task for Claude Code, Cursor and Codex**
  (`coding-loop/FR-405`). `mix lagrange_gen.install` composes the skills
  install for the harnesses it detects (or `--agents`), adds `codex` as a
  target, and registers one `lagrange-loop` MCP entry per host at the
  harness's user or local scope.
- **The skill starts from its hosts** (`coding-loop/FR-406`). It reads
  the hosts, asks the operator for an address only when there is none
  (one question, with the local-only option), connects to each, and
  falls back to SSH commands when an MCP entry fails, saying so.
- **One command gathers the opening picture** (`coding-loop/FR-407`).
  `mix lagrange.loop dashboard --json` returns, per host and in a fixed
  order, capabilities, loops and lanes, waiting items, metrics,
  observations, proposals and work in progress, each section naming its
  source command and time, within a byte cap.
- **The skill opens with that picture** (`coding-loop/FR-408`): who it
  is, what it can do here, the situation, the metrics, what it observes
  and proposes, and what is in work, before any other act.
- **Remote first** (`coding-loop/FR-409`). A change run, a heavy gate,
  a prepush and a deploy go to a loop host with room; the workstation
  runs reads, drafts, reviews and the lanes no host can take, side by
  side with the loop on changes it claims. Each placement is a ledger
  entry with its reason.
- **Watching without polling** (`coding-loop/FR-410`). The skill waits
  on a host through blocking commands run in the background (`inbox
  --wait`, prepush `--wait`) and acts on each verdict in the cycle that
  receives it; a red verdict never stands idle.
- **The practices ship with the skill** (`coding-loop/FR-411`).
  `references/practices.md` holds each working rule with its evidence (a
  decision, a lesson row or a `MEASURED` figure), and a check keeps every
  rule sourced.
- **The orchestrator asks, unprompted** (`coding-loop/FR-416`). Each
  report cycle ends with a numbered question batch when anything waits
  on the operator or a decision is open, each question with its
  context, a pick and the consequence of each option, as text while
  work goes on. An observation that needs a person's choice raises its
  own question; a matter a standing grant or an earlier answer settles
  is not asked; an unanswered important question returns once per
  session opening, not every turn.

## Non-Goals

- Several hosts running one project's loop. One loop runs on one host
  (`run-the-loop-the-same-on-every-host`); several hosts serve several
  products, or a platform and its products.
- Building the MCP server or the brief. Their changes own them; this
  change consumes them and orders them first.
- Installing Lagrange on a new server. `lagrange_host` roles and `mix
  lagrange.host.playbook` own that; the skill names the command when a
  host's check finds no loop.
- A web dashboard. The picture is a command's output rendered by the
  harness.
- Production deploys. They stay the person's, asked in the same message.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: nine requirements are added, `coding-loop/FR-404` to
  `coding-loop/FR-411` and `coding-loop/FR-416`.

## Consumers

- `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.install.ex` and the
  orchestrator skill, for RESHER (`.mcp.json` holds a hand-written entry
  today), Axonn and Reelsberry operators: one `mix lagrange_gen.install`
  run per clone and one `hosts add` per server.
  - Cost: the install's notice and one question at the first session per
    operator; a question batch at the end of a report cycle when a
    decision is open.
  - Escape hatch: `--agents` narrows the harnesses; with no host the
    skill runs local-only as today.
- The owner's current sessions: the hand-registered `lagrange-loop` MCP
  entry is replaced by the one `hosts add` writes.
  - Cost: one `hosts add` per server.
  - Escape hatch: `LAGRANGE_HOSTS` overrides the hosts for a session.

## Impact

- `lagrange_loop`: the `hosts` and `dashboard` commands of `mix
  lagrange.loop`, and their MCP tools once the server exists.
- `gatehouse_openspec`: `SkillsInstall` gains the `codex` target and
  per-host MCP registration; the orchestrator skill's `SKILL.md`,
  `references/tools.md` and the new `references/practices.md`.
- `lagrange_gen`: `mix lagrange_gen.install` composes the skills
  install.
- The name check of `coding-loop/FR-121` covers the new commands.

## Metric

- Time from the operator's first message to the opening picture: at
  most 120 s with one reachable host (`MEASURED` at task 4.3).
- Heavy gate minutes run on a loop host out of all heavy gate minutes in
  a week: at least 90% while a host is reachable.
- Questions a new operator asks to learn what the orchestrator can do,
  in the first session: zero in the live eval.

## Amendment 2026-11-22 (one opening read)

Task 0.1 of `keep-the-orchestrator-working-beside-its-operator`, approved
by the person on 2026-11-22.

Removed:

- `coding-loop/FR-407` and `coding-loop/FR-408` with their scenarios and
  contract entries. `coding-loop/FR-199` makes `brief --orchestrator` the
  only state read at a session's start, so a separate `dashboard` command
  contradicts it. The picture is now the `opening:` block of `brief
  --orchestrator --opening` (`coding-loop/FR-693`), and the opening
  message is `coding-loop/FR-694`. The `dashboard` command and its MCP
  tool are gone; task 2.1's module became that block.
- The FR-408 parts of tasks 3.1, 3.3 and 4.1; they stay as written and
  their notes name what they no longer cover. A task line is kept, since
  the task ledger keeps every task.

Added:

- `keep-the-orchestrator-working-beside-its-operator` to `depends_on`.
