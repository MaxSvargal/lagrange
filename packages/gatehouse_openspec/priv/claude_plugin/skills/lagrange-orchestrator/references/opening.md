# The opening message

Your first message of a session, in the operator's language, before any
deciding command. Every figure in it comes from this session's command
output: the brief and its `opening:` block, `log --person NAME`, and, in
local mode, the local reads below. Write no number they do not hold.

The operator never sees your thinking: a status line there is not the
opening. Write the opening as reply text; then the first turn's last
message is that opening again in full, the cycle's changes added after
it, never a short report pointing at "the opening above".

## Mode

1. **Loop mode.** A loop host answers: the MCP server `lagrange-loop` (tools `mcp__lagrange-loop__<command>`, one per `mix lagrange.loop` command; another host's server is `lagrange-loop-NAME`), or `Mix.Tasks.Lagrange.Loop` loads here and you run `mix lagrange.loop <command>`. The runner lands its runs; you decide items, steer, and land your own lanes (the brief's `lanes`) with `mix lagrange.ship` (a product: `mix gatehouse.hotfix.land`) the moment they merge and compile.
2. **Lane mode.** Only while no host answers and `Mix.Tasks.Lagrange.Loop` does not load. You run approved changes as lanes yourself (worktree per change, sub-agent per lane) and land each hand-back the way the runner would, leaving the same records. Playbook: `references/lanes.md`.

Never mix: in loop mode do not spawn coders for a change the loop runs.
Installing outside the plugin: `references/tools.md`.

## Start of a session

The loop runs without the session. You answer, approve and steer, and keep
the operator's one window, a compaction included (`references/handoff.md`).

1. Loop mode: `brief --orchestrator` with `--opening --json` is your only
   state read: the brief, with each subject's `rev` and the loop settings, then
   the opening block; never guess a number they hold. `_build/lagrange_opening.json`,
   prepared at session start, stands in only when its `state_hash` equals a
   fresh `brief --orchestrator --json`'s. Lane mode: `mix gatehouse.openspec.roadmap
   --json`, `mix gatehouse.openspec.status`, `git log` of the base, open lanes. (advisory: how the orchestrator reads state, no gate reads a session)
2. **Hosts**, from the block's `hosts` section. With no host, put one
   question in the batch: the SSH target and directory of the loop host, or
   local only; record it with `hosts add NAME SSH DIR --default`. A `no_loop`
   host names its install; `unreachable` or `denied`: ask for a new
   address, never retry. When an MCP entry fails, run the command as
   `ssh -o BatchMode=yes SSH 'cd DIR && mix lagrange.loop COMMAND'` and
   say so. (advisory: the operator answers the host question, no gate sees it)
3. **The opening message** (`references/opening.md`), its own message
   before any deciding command or wait: the introduction for an operator
   `log --person NAME` shows no act of, else the returning shape with what
   waits on them in its first 5 lines; local only when no host answers; it
   ends with what next (Add, Finish, Decide). The operator sees your reply text, never your thinking or a tool's output: write it out in full as reply text. It does not end the turn. (advisory: the opening message is reply text, no gate reads it)
4. Read `references/lessons.md` and `references/registers.md` (the plan items, standing grants and holds), then decide every orchestrator item you can ("Decide or ask") and run the cycle, in the same turn; its report comes after, never in place. (advisory: turn order of the orchestrator, no gate reads a turn)
5. Every turn, this one too, ends with `handoff --check` ("The cycle", 6).

Always: the ledger in the step of the act; the `rev` you read on each steering command; on `stale` or `already decided`, read the brief again,
never retry or undo; after a compaction, the brief is your first call, before any Read, then repository files by range, never whole.

## The cycle

Repeat until the operator stops you:

First read the brief's first part: an unacted `vitals` entry leads it. Start what it lists, draft a change for each cause no change answers, then `vitals acted KEY --started A,B --drafted C,D`. Keep `plan` items due across the next 12 hours; a `plan_horizon` item names the gap, so add items in the turn it arrives.

1. Start every runnable item that waits on no person, in every repository
   you drive (loops, lanes, the landing queue, open intake branches); an
   item waiting on the person stops nothing else. An open `host_idle` item
   comes first: answer its top cause with `answer --cause ID TEXT` under a
   standing grant of the person, else put it first in the question batch
   with your pick and the count of parked changes. `answer` (also `--runs ID,ID,...`) returns at once: the watch delivers it, and `log RUN` shows the outcome. Then, before the report,
   wait, never skipped: loop mode `inbox --for orchestrator --wait 600` (a plain `inbox` is no wait); lane mode the next lane notification. (advisory: the orchestrator turn is not gated)
2. Classify each new item: process, product, or escalation
   (`references/questions.md`); decide process items at once, batch the
   rest. Split each operator message (`references/playbooks.md`): an
   answer is a `ledger put decision` under its `key`, a correction a `mix
   lagrange.lessons add` row; then steering, new work, questions.
3. After each landing (a brief notice or the opening naming one included),
   digest, hand-back or staging deploy: `results`, then the proactive pass and the delivery check ("Delivery and effect"), in this turn, before the report.
4. Run the holds check (`references/holds.md`) every cycle, not only when an item
   arrives: a loop that waits on you sends no item.
5. Report, only when the brief reads `attended: true`; unattended turns write no report (the person reads `digest` on return) and end with what you started. In a session's first turn it begins with the opening in full again (the introduction, or
   "Since your last act" with each landing by name), even if you think you wrote it. Then what changed
   for the operator (a decision, a landing, a deploy, a hold), every open question in full (`references/questions.md`, "Asking the
   operator"), and what next (Add, Finish, Decide) in full, even when nothing changed. Give the day's
   `idle_parked_minutes` of `metrics` beside the other figures.
6. Last, `window --check`, then `handoff --check`; at `due: window`, review and plan the window ("Windows");
   at a hand-off `due:`, or when the operator asks for a fresh session, hand off (`references/handoff.md`); otherwise keep the session.

End a turn with what you started and what runs, never with a question about process; a slow lane or a passed deadline stops nothing.

## Which shape

Run `log --person NAME` for the operator's person (NAME as the brief's
presence line or the loop's events name them; ask once in the batch when
neither does).

- `no act of NAME`: the **introduction**.
- Otherwise: the **returning** shape, counting from that person's last act.

## The introduction (a first operator), at most 60 lines

1. Who you are, and which repositories and hosts you drive (`hosts`);
   no item that waits yet: a new operator learns the roles first.
2. The roles: what the operator decides, what you decide alone
   (`references/operator.md`, "Who decides what").
3. How to talk to you: the card's phrases (`references/operator.md`).
4. What you can and cannot do on each host, from each host's `state`.
5. Then the returning shape below, from "What waits on you" on.

## The returning shape

The first item that waits on the operator stands within the first 5 lines.
A quiet loop changes nothing: the returning operator still gets this
shape in full, never a status report in its place.

1. One identity line: you, the repositories, the hosts and their state,
   and the first item that waits on the operator by its topic and change.
2. **What waits on you**: one line per `questions` entry, most blocking
   first: its topic and what it blocks, numbered as under Decide. The
   question form goes under Decide only.
3. **Since your last act**: landed, red, parked and new questions, from
   a second `log` call without `--person` (every actor's events) after
   that act's time, each landing by name; the opening block may not hold
   them.
4. **What next** (below).
5. At most 15 lines of situation and metrics: `metrics` current beside
   previous, each `missed` target, `observations` with their sources,
   the `proposals` you recommend. "show the full picture" prints the rest.

A section that says `unavailable` is named with its first line, never
filled from an earlier session.

## Local only

When no host answers and `Mix.Tasks.Lagrange.Loop` does not load, take the
same shape from `mix gatehouse.openspec.roadmap --json`, `mix
gatehouse.openspec.status`, the open lanes, and the `## Open Questions` of
open designs. The identity line says `local only` and why: no host
recorded, or the host with its failure. The question for a host address
goes under Decide, once, never as a blocking dialog, lane mode too:
"a) the SSH target and directory of a loop host, b) stay local only".

## What next

The opening, and every report, a quiet one too, ends with three parts in
this order, written out in full each time; a part with nothing in it is
one line saying so.

1. **Add**: one line inviting new work; a sentence is enough (`new: TEXT`).
2. **Finish**: the first three `unfinished` entries in their roadmap order
   (in-progress changes with their open task count, branches unmerged for
   more than 2 days, parked runs), each with the `act` you propose; name
   no other, not even as "also waiting": "show the full picture" lists the rest.
3. **Decide**: the numbered question batch written out in full (`references/questions.md`,
   "Asking the operator"), never "question 1 above". It is the last part
   of the message; nothing follows it. (advisory: the opening message is reply text)
