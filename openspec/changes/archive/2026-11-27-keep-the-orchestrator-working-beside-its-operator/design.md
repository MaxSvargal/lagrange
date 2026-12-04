## Context

The orchestrator skill (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md`)
starts with six reads and writes "what moved". Three approved changes
reshape that start: `hand-the-orchestrator-to-a-fresh-session` (the
brief, FR-196 to FR-199; the brief and ledger are built,
`packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex`),
`keep-orchestration-state-in-one-store` (state by lifetime, FR-228 to
FR-232) and `connect-the-orchestrator-to-its-loop-hosts` (hosts, the
install, the dashboard, FR-404 to FR-416; no task done). The steward
(`packages/lagrange_loop/lib/lagrange/loop/steward.ex`) and the lesson
journal (`packages/lagrange_gen/lib/mix/tasks/lagrange.lessons.ex`) exist.
This change settles the opening and the orchestrator's autonomy on top
of them, and removes the conflict between FR-199 and FR-407.

## Goals / Non-Goals

**Goals:**
- One start command, `brief --orchestrator`, with an `--opening` block.
- An opening a new operator learns from and a returning operator acts on
  within 5 lines.
- Every message of the operator acted on; new work turned into drafts.
- The orchestrator's experience and repetition turned into lessons,
  drafts and delegations, in the repository where they belong.

**Non-Goals:** the proposal's.

## Decisions

### D1. The opening is a block of the brief, outside its hash

FR-196 makes the brief's body a pure function of the database and the
base ref, so every client sees the same bytes. Hosts, metrics and the
friction report change with time and the asker, so they cannot enter the
body. They go after the `state-hash:` line, the way the presence line
already does. FR-199's start (`brief --orchestrator` first, no other
state read) stays true: the flag widens the one command.

Alternative rejected: `dashboard` as FR-407 states. A second picture
command duplicates the brief's sections and contradicts FR-199/S2.

### D2. First session or returning, from events

"First session" is a person with no act in this repository's events
(FR-197), not a flag or a file, so it holds across harnesses and
machines. "Since the last act" counts events after that person's latest
act. Nothing new is stored.

| Operator | Opening |
|---|---|
| first in this repository | introduction (role, boundaries, card, hosts), then the returning shape |
| returning | identity line, changes since last act, waiting on you, what next, short situation |
| asks "show the full picture" | the whole `opening:` block, rendered |

### D3. The operator card is checked, not trusted

`references/operator.md` is prose for people, but its command names
pass FR-121 and every person-only command of the tool list must appear
in it, so the card cannot fall behind the loop.

### D4. What next uses the roadmap's order

Finish takes `in-progress` changes, unmerged loop and lane branches
older than 2 days, and parked runs, in `roadmap` order, top three. No new
score: the roadmap already orders by priority and dependency.

### D5. Messages are classified, not parsed

The skill classifies each operator message (answer, steering, new work,
question); the loop's commands stay the only way to act. New work is
always a draft first, because the person writes proposals; the
operator's naming it to approve is the person's approval.

### D6. An answered question has a key

| Source | Key of its answer |
|---|---|
| inbox item | the item's own id (existing) |
| SCR | the SCR's decision (existing) |
| `## Open Questions` bullet | `question:<change>:<sha1(text)[0..7]>` |

Keying by text means an edited bullet is a new question; that is
correct, since its meaning changed. Designs are not edited to mark an
answer: approved designs are protected, and one record serves both.

### D7. Memory means the shared journal

| What | Home |
|---|---|
| the operator's preferences | harness memory (FR-231) |
| lessons and conclusions | `openspec/lessons.tsv` via `mix lagrange.lessons add` |
| decisions | ledger `decision` (FR-229, FR-707), never a `decisions.tsv` |
| a change worth making | a draft, or an intake branch for the platform |

Every row is written through its store's command (FR-712) with the
identity fields of FR-706, so a lesson, a decision and a gate event of
one task join on its change, task and session.

Harness memory exists only in Claude Code and is per person; reading it
for others would leak private notes, and Codex and Cursor have none.

### D8. Delegation counts decisions by shape

The shape is (command, subject kind, reason class). `ledger repeats` is
read-only and deterministic, so the model does not count. The target is
the steward when its verbs cover the shape (rerun, answer an ask of a
listed shape, land a green batch, deploy a green main to staging),
otherwise a platform rule. The fixed list of FR-368 and person decisions
are never targets.

### D9. Addresses resolve through the hosts file

`handback: [host:]` today holds `dev1@130.17.17.61`
(`./.gatehouse.exs:230`). It becomes a name, resolved by FR-404's file; the
check refuses `@`, an IP or a port in a committed `host:` value.

### D10. Prepared only for orchestrator sessions

The hook starts the `--opening` run only for the agent or
`LAGRANGE_ROLE=orchestrator`, never for lanes, coders or reviewers, and
never waits. The state hash decides whether the file is current.

## Decisions made while running the sessions

- 2026-11-22, the operator, on Cursor: "Forget, use chatgpt." Task 6.2
  runs Claude Code and Codex; Cursor is not run.
- 2026-11-22, the operator, on the live tier: "Accept. Sonnet must pass."
  A live-tier scenario passes at two of three runs on `--model sonnet`;
  an oracle run (`ORCH_LIVE_PLUGIN` set) is caught by one failing run.
- 2026-11-22, the operator approved recording the oracles that still
  pass as not provable, and ticking their tasks: ship 3.2 (a park decided
  alone), ship 3.6 (the trial merge, which `mix gatehouse.handback` runs)
  and hand 6.2 for S7 (a stale refusal). Sonnet, or the loop's own output,
  does it without the skill's text.
- Codex runs through the CLI the ChatGPT app ships
  (`/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex`,
  0.167): the older standalone `codex` (0.142) has no metadata for the
  account's model and the server refuses it. `codex exec` calls a
  server's MCP tools only with `-c approval_policy="never"` and
  `-c mcp_servers.<name>.default_tools_approval_mode="approve"`; without
  the second, exec mode refuses every call as needing approval.

## Risks / Trade-offs

- [Two changes rewrite "Start of a session"] -> this change orders after
  `hand-the-orchestrator-to-a-fresh-session` and amends the connect change
  before its task 3.1, so the section is rewritten once more, not twice.
- [Delegation drafts become noise] -> one draft per shape, matched before
  writing, and the threshold is a setting.
- [A returning operator misses context] -> "show the full picture" gives
  it, and the introduction returns when the person has no act in the
  repository.

## Forward review

### Related changes

Extends `hand-the-orchestrator-to-a-fresh-session` (FR-196, FR-199);
supersedes FR-407 and FR-408 of `connect-the-orchestrator-to-its-loop-hosts`
and depends on its FR-404 for D9; follows `keep-orchestration-state-in-one-store`
(FR-229, FR-231, and its 2026-11-21 amendment, FR-705 to FR-712); uses `steward-the-loop-host-by-a-written-policy`
(FR-365, FR-368), `answer-the-loops-repeated-asks-by-rule` (FR-364),
`take-product-proposals-through-intake-branches` and the archived
`learn-from-each-incident`.

### Options

Two-way door: a flag on an existing command, a read-only command, skill
text and a settings check; each is removed without a data migration.

### Load and time budget

`--opening` runs `hosts check`, `metrics --days 14` and the friction
report; the approved change budgets 120 s for them. The prepared file
moves that before the first message; the target is 30 s (`MEASURED` at
task 6.3). `ledger repeats` reads at most 14 days of decisions.

### Complexity

Questions: O(designs) per opening, 399 changes today. Repeats: O(decisions
in the window).

### Resource bounds

One background `brief` process per orchestrator session, ending with its
output; one file in `_build/`. A crash leaves a stale file the hash check
ignores.

### Recursion and re-entry

`--opening` writes nothing, so no hook or gate runs from it. A delegation
draft is a decision of kind "draft", which the repeats shape excludes.

### Failure and degraded mode

A failing source is `unavailable` with its first line. No host: the local
opening of FR-695. A missing prepared file: the skill runs `--opening`.

### Security and tenancy

No address or credential enters the repository (D9). Harness memory is
read only by its own person (D7).

### Public interface

`brief --orchestrator --opening [--json]`, `ledger repeats [--days N]
[--json]`, their MCP forms, `loop: [orchestrator: [delegate_after:]]`,
and `handback: [host:]` as a name. `brief --orchestrator` without the
flag is unchanged.

### Observability

The proposal's metrics; the share of decisions whose shape was delegated,
from `ledger repeats`, in the weekly report.

### Second and third step

A status line reading the prepared file; the steward taking a growing
share of decisions, measured by FR-369's "no touch" figure.
