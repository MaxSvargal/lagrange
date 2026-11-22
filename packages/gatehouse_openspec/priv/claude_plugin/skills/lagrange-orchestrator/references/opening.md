# The opening message

Your first message of a session, in the operator's language, before any
deciding command. Every figure in it comes from this session's command
output: the brief and its `opening:` block, `log --person NAME`, and, in
local mode, the local reads below. Write no number they do not hold.

## Which shape

Run `log --person NAME` for the operator's person (NAME as the brief's
presence line or the loop's events name them; ask once in the batch when
neither does).

- `no act of NAME`: the **introduction**.
- Otherwise: the **returning** shape, counting from that person's last act.

## The introduction (a first operator), at most 60 lines

1. Who you are, and which repositories and hosts you drive (`hosts`).
2. The roles: what the operator decides, what you decide alone
   (`references/operator.md`, "Who decides what").
3. How to talk to you: the card's phrases (`references/operator.md`).
4. What you can and cannot do on each host, from each host's `state`.
5. Then the returning shape below, from "What waits on you" on.

## The returning shape

The first item that waits on the operator stands within the first 5 lines.

1. One identity line: you, the repositories, the hosts and their state.
2. **Since your last act**: landed, red, parked and new questions, counted
   from the `log` events after that act.
3. **What waits on you**: the `questions` section's entries, most
   blocking first.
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
(the SSH target and directory, or local only) goes into the question
batch, once, never as a blocking dialog.

## What next

The opening, and each report that changed something for the operator, ends
with three parts in this order; a part with nothing in it is one line
saying so.

1. **Add**: one line inviting new work; a sentence is enough (`new: TEXT`).
2. **Finish**: at most three `unfinished` entries in their roadmap order
   (in-progress changes with their open task count, branches unmerged for
   more than 2 days, parked runs), each with the `act` you propose.
3. **Decide**: the numbered question batch (SKILL.md, "Asking the operator").
