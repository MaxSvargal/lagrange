## Context

The orchestrator skill (`ship-the-orchestrator-skill`) ships and is half
built: its name check and plugin wiring exist, its live tier does not.
It reaches the loop through an MCP server that is specified
(`drive-a-loop-from-a-chat-within-limits`, task 1.2) and not built, and
`references/tools.md` already documents it. The shared brief
(`coding-loop/FR-196`) is specified and not built. The owner has run the
orchestrator role by hand since 2026-11-05 against one server, with the
loop host reached over SSH and the rules kept in memory files. This
change writes that operating mode down as product behaviour.

## Goals / Non-Goals

Goals: an operator who has never seen Lagrange installs it with one
task, opens any of three harnesses, says "orchestrate the loop", gives a
host address when asked, and gets the same opening picture and the same
working rules the owner gets.

Non-goals: see the proposal.

## Decisions

### D1. Hosts live in a user-scope file, keyed by product

`~/.config/lagrange/hosts.json` (or `$XDG_CONFIG_HOME/lagrange/`), one
entry per host:

```json
{"products": {"<product root realpath or git remote url>": [
  {"name": "main", "ssh": "dev1@host", "dir": "/srv/product", "default": true}
]}}
```

- Keyed by the product's origin URL when it has one, else its root
  path, so two clones of one product share their hosts.
- `ssh` is whatever `ssh` accepts: a `user@host`, or an alias of the
  person's `~/.ssh/config`. The file holds no key, password or token.
- `LAGRANGE_HOSTS=name=ssh:dir,...` overrides the file for one session
  (CI, a scratch run).
- The repository never holds an address: a product is cloned by people
  who use different servers, and the address is personal data.

Alternative rejected: a `loop: [hosts: ...]` key in `.gatehouse.exs`.
It puts addresses into git and makes every clone share one server.

### D2. `hosts check` answers what a host can do

`mix lagrange.loop hosts check [NAME] [--json]` runs one SSH command per
host (`cd DIR && mix lagrange.loop status --json`, plus the versions of
Lagrange and the harness CLIs, the loop service state, the gate seats,
the staging target and free disk) with a connect timeout of 10 s. Each
host is `ready`, `no_loop` (reachable, no loop: the answer names `mix
lagrange.host.playbook`), `unreachable` (the SSH error's first line) or
`denied`. The check is read-only and is the source of the dashboard's
capabilities section.

### D3. One install task, three harnesses

`mix lagrange_gen.install` composes `gatehouse.openspec.skills` with the
detected agents: `claude` when `.claude/` exists or `claude` is on the
path, `cursor` when `.cursor/` exists, `codex` when `.codex/` or
`.agents/` exists or `codex` is on the path; `--agents` overrides. The
Codex target writes the skills under `.agents/skills/` and the MCP
entries into the user's `~/.codex/config.toml` (`[mcp_servers.NAME]`),
the locations the Codex documentation names on 2026-11-14; task 1.2
measures them against the installed Codex and corrects this decision if
they differ.

MCP entries are registered at the harness's user or local scope, never
in a committed file: Claude Code `claude mcp add --scope local`, Cursor
`~/.cursor/mcp.json`, Codex `~/.codex/config.toml`. The default host's
entry is `lagrange-loop`; another host's is `lagrange-loop-NAME`. Each
runs `ssh -o BatchMode=yes SSH 'cd DIR && mix lagrange.loop mcp'`.
`hosts add` and `hosts remove` rewrite the entries, so the install and
the hosts stay one fact.

### D4. One command for the opening picture

The skill could gather the picture from six commands, as it does now.
Over SSH that is six round trips and six outputs in the context. One
read-only command, `mix lagrange.loop dashboard --json`, returns:

| Section | Source |
|---|---|
| `host` | `hosts check` of this host: versions, services, seats, staging |
| `situation` | `brief --orchestrator` (FR-196): loops, lanes, holds, budget |
| `waiting` | `inbox` with each item's addressee and recommended answer |
| `metrics` | `metrics --days 7 --json` and the previous 7 days |
| `observations` | `react --dry-run`, idle reds, `gatehouse.report --friction` top five |
| `proposals` | open drafts by stream, oldest first, with their evidence line |
| `in_work` | runs, lanes, claims and the landing queue |

Each section carries `source` (the command) and `as_of`. A source that
fails gives `{"unavailable": "<first line>"}`, never older data. The
whole is capped at 24 KB; a section over its share is cut to its newest
entries and says how many it cut. Until `brief --orchestrator` exists,
`situation` comes from `status --json` and says so in `source`.

### D5. The opening message

The skill renders the picture in the operator's language, in this order
and within 60 lines:

1. Who: one line on the role and the hosts it drives.
2. What it can do here: per host, from `host` (start and watch loops,
   run prepush, deploy staging, which harness CLIs and models the host
   has), and what it cannot (no host reachable, no staging target).
3. Situation: loops and lanes, holds, budget and pace.
4. Metrics: the week against the previous, with the targets missed.
5. Observations: what the figures show, each with its source.
6. Proposals: the drafts it recommends, and new ones it will write.
7. In work: what runs now and on which host.
8. Waiting on the operator: the question batch of D9, numbered, each
   with its context, a pick and the consequence of each option, and the
   important questions left unanswered in an earlier session, once.

Every figure in the message comes from the picture. A figure the
picture does not hold is not written.

### D6. Remote first, with a placement record

| Work | Placement |
|---|---|
| A change run, a plan run | the loop host (`run`, `watch`) |
| `prepush`, a full test run, a release build | the loop host's prepush command |
| A staging deploy | the loop host (`resume --staging`, the deploy step) |
| Reads, reviews, drafts, a short fix | the workstation, a harness sub-agent |
| A lane on a change no loop claims | the workstation, when the host has no room or the work needs the operator's checkout |
| A person-gated command after a yes | the workstation, as a reviewed script |

A local lane first takes `claim CHANGE`, so the loop keeps off it. Each
placement off the default writes a `lane` ledger entry (FR-196) with its
reason ("host full", "needs the operator's checkout"). The workstation
runs at most one heavy gate; before starting a local lane the skill
reads the workstation's load and places on the host when the load
exceeds the core count.

### D7. Waiting is a background command

A wait is a blocking command run in the harness's background mode, never
a sleep loop: `inbox --wait 600` per host, `lagrange-prepush --wait SHA`
on the host for a prepush. Each verdict that arrives is acted on in that
cycle: green lands the next item of the queue, red gets a lane or a
draft at once. A harness without background commands runs the waits in
the foreground between turns and says so.

### D8. The practices file

`references/practices.md` holds the operating practices below, each as a
rule, a reason and its evidence. A check (FR-411) fails a rule with no
evidence line. `SKILL.md` keeps the rules a session needs every turn and
points at the file for the rest, so it stays under its 300 lines.

### D9. Every report cycle can end with questions

Proposing moves is not enough; the owner asked on 2026-11-14 for the
orchestrator to ask and to act first (`coding-loop/FR-416`). A report
cycle ends with a question batch when the inbox holds an item for the
operator or the cycle found an open decision: an unanswered SCR, a draft
only a person can approve, a missing fact (a download consent, a
licence, a target). An observation that needs a person's choice (a red
verdict's cause, a metric missing its target, a stalled lane) raises its
own question in the cycle that sees it. Before asking, the skill checks
the standing grants and the ledger's earlier answers; a settled matter
is acted on and logged, not asked. An important question left unanswered
is carried in the ledger and repeated once at the next session opening,
so the batch does not grow by repetition every turn.

Alternative rejected: a blocking dialog per question. It stops every
lane the answer does not touch, and an operator away for an hour finds
nothing done.

## Practices from operation, 2026-11-05 to 2026-11-14

Each rule below is a correction the owner made or a failure measured in
this period. They go into `references/practices.md` with their evidence.

**Talking to the operator**

1. Ask as text, never as a dialog that stops the session. Number the
   questions, give your pick and the consequence of each option, keep
   working on everything the answers do not block. Ask unprompted: end
   each report cycle with the open decisions, and raise a question when
   an observation needs a person's choice (D9).
2. Do not ask what a standing grant, a user rule or an earlier answer
   already settles. Act on it and log the source. Repeat an unanswered
   important question once per session opening, not every turn.
3. When work runs longer than a few minutes, say in one line what runs
   and on which host.
4. Report only changes for the operator: a decision needed, a landing, a
   deploy, a hold.

**Person items**

5. Never `--by orchestrator` on a person's item. After the operator's
   yes in chat, run the person-gated command yourself as a short script
   that quotes their words and the date; never hand them a script.
6. An agent's edit to a read-only path is restored from its base; the
   change it wanted goes under `proposed/` and through the person's
   approval.
7. Downloads and network access for a lane need the person's yes;
   a lane's own approval does not count.

**Lanes**

8. Every brief names the exact base commit, not a branch name: a local
   branch can lag its remote by hundreds of commits (659 on
   2026-11-14).
9. Every lane writes its logs into its own directory. Shared names in a
   temporary directory let lanes read each other's results.
10. Match the model to the work: inventories, gate reruns and ticking
    records on the cheaper tier; design, drafts and reviews on the coder
    tier. Short briefs, a reply cap, grep before reading whole files.
11. Each hand-back's base findings are triaged in the same turn: a fix
    lane, an existing draft's evidence, or a new draft.

**Gates and landing**

12. Heavy gates run on the loop host. The workstation holds one gate
    seat; on 2026-11-14 one local precommit waited 2.5 hours for it.
13. A gate that waits too long: find the holder (the seat's listener and
    its record), compare its CPU time with its age, stop duplicate and
    orphaned waiters. Never raise the seat count without the person.
14. Land in batches: queue ready branches, merge them on one integration
    branch, run one prepush there, fast-forward `main` only after green
    on that exact tree.
15. React to every verdict as it arrives; a red never stands idle.

**Records**

16. Every decision is a ledger row with its source and its undo
    (`keep-orchestration-state-in-one-store`), not a chat line.
17. A lesson that recurs becomes a draft change with a `MEASURED`
    figure as evidence, not a memory note.
18. Close what you open: worktrees, background jobs, terminal tabs.
19. After a compaction or a long session, hand off to a fresh session
    from the brief (`coding-loop/FR-198`).

## Risks / Trade-offs

- **Codex locations may drift.** D3 names them as documented on the
  design date; task 1.2 measures and the name check covers them.
- **A per-product host file can go stale** when a server moves. `hosts
  check` at every session start reports `unreachable` at once, and the
  skill asks for a new address instead of retrying.
- **The dashboard duplicates the brief.** It wraps the brief and adds
  the host and metrics sections; when FR-196 is built, `situation` is
  the brief's bytes unchanged, so there is one source for that part.
- **SSH per command is slow.** The MCP server keeps one SSH session per
  host; the SSH fallback exists for a failed MCP entry only.
