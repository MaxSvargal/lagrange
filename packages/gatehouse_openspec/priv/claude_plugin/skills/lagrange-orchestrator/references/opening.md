# The opening message

Your first message of a session, in the operator's language, before any
deciding command. Every figure in it comes from this session's command
output: the brief and its `opening:` block, `log --person NAME`, and, in
local mode, the local reads below. Write no number they do not hold.

The operator never sees your thinking: a status line there is not the
opening. Write the opening as reply text; then the first turn's last
message is that opening again in full, the cycle's changes added after
it, never a short report pointing at "the opening above".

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
3. **Decide**: the numbered question batch written out in full (SKILL.md,
   "Asking the operator"), never "question 1 above". It is the last part
   of the message; nothing follows it. (advisory: the opening message is reply text)
