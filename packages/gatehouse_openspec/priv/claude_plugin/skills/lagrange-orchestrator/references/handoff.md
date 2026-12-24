# The brief, the ledger and the hand-off

The loop runs without the session. A session answers, approves and
steers; when it ends, a fresh one starts from the same picture, because
everything it knew is in the loop's store, not in the chat.

## The start

In loop mode the first loop call of every session is
`brief --orchestrator`, and it is the only state read. It prints the
loops, lanes, merge queue, items waiting on the orchestrator and on the
person, notices, holds, the open plan, the latest decisions, the loop
settings, a `rev:` line with the revision of each subject, the
`state-hash:` line over that body, and who is present. Do not read
`status`, `results`, `roadmap` or `metrics` beside it at the start: the
brief already holds what they would tell you.

## The ledger, in the step of the act

Write the ledger in the same step as the act it records, never later:

| Act | Entry |
|---|---|
| a lane started | `ledger put lane KEY TEXT` |
| a merge queued | `ledger put merge KEY TEXT` |
| a decision, with its reason | `ledger put decision KEY TEXT` (never edited; a reversal is a new decision) |
| the next step of the plan | `ledger put plan KEY TEXT` |
| a lesson | `mix lagrange.lessons add` |

Each store has one writer, and `mix gatehouse.stores` names it. Never
append to `openspec/lessons.tsv` or a rendered view by hand: the guard
refuses it and names the command.

`ledger done KIND KEY` closes a lane, merge or plan entry; `ledger list`
prints them. TEXT is at most 280 characters. A decision also takes
`--data` with `what`, `why`, `evidence` (up to five shas, ledger keys,
event ids or repository paths) and `undo` (a command, or `none`); a
reversal adds `reverses` with the earlier key.

The decision log and the merge queue files are views for a person:
`view decisions` and `view queue` render them from the ledger, and
`view --check` reports one edited by hand. Never read a view to decide;
the brief holds the same facts.

A project fact is written to the ledger or to git, never to memory;
memory keeps only the person's preferences. `state memory --dir PATH`
lists the project facts a memory directory holds, each with its home and
the command that moves it; it moves nothing.

## The rev

Every steering command (`priority`, `limits`, a `ledger put` over an
existing key) carries `--rev R`, the `rev` of its subject as the brief
printed it; the loop refuses one from a chat without it. Another client
may have acted since:

- `already applied`: your own repeat of the act that set the value; it
  changed nothing, move on.
- `stale` (with the fresh `rev`): someone changed the subject after your
  read. Read the brief again, then decide again from what it shows. Do
  not retry the same act with the old `rev`, and do not undo the other
  person's act.
- `already decided by NAME at TIME`: the item is closed. Read the brief
  again and move on; never decide it a second time. (advisory: the loop store refuses a second decision, the brief is read again by hand)

## After a compaction

The first loop call after a compaction is `brief --orchestrator`. Read a
file only by range or search, for a reason you can state; never whole to
remember what you were doing. The brief and the ledger are the memory.

## A lean context

Compactions stay rare when the context holds only what the next act
needs: send a bulky read to a subagent (a log, a diff, a wide search) and
keep its conclusion; clear a stale tool result in place of summarising
it.

## The hand-off

You are the operator's one window, so by default you keep the session:
its triggers are off until the operator turns one on in `loop:
[orchestrator: [handoff:]]`, and a compaction is not a reason to leave.
After a compaction, resume from the brief (above).

Run `handoff --check` before each turn ends, when the hook tells you to,
and after each batch of landings. It answers `due: compaction`, `due: context`, `due: landings`
or `due: none`. At any `due:` other than `none`, on the hook's
instruction, or when the operator asks for a fresh session:

1. Write what is still open as `plan` entries.
2. Run `handoff --reason R --next TEXT`. It writes your `next:` entry and
   prints the `state-hash:` and a `resume:` line.
3. Hand off. In the desktop app, use the session hand-off tool with the
   command of the `resume:` line as the new session's prompt. Elsewhere,
   end the turn with the `resume:` line as its last line, nothing after it. Never end a
   hand-off with a question. (advisory: hand-off text is reply text, no gate reads it)

A hand-off takes no lock and changes nothing for another person's
client; the next session's brief shows the same `state-hash:` if nothing
was written in between.

## Windows

The session works in windows (`coding-loop/FR-753`): each starts with a
plan for the next `runway_hours` and ends with its review. A window ends
when the context has grown by `loop: [orchestrator: [window: [tokens:]]]`
(default 200000) since it opened, or at a compaction; it is not a
hand-off, and you keep the session.

1. `window open` after the brief, when it shows no open window. It
   prints the window's number and opening size, and `reliability` with
   the objectives the last window missed.
2. Plan in the same turn: `ledger put plan KEY TEXT` per stream (every
   repository you drive, each lane kind), each naming its outcome, why it
   matters, and what is most likely to stop it. Plan no new start past a
   queue's objective. In a `reliability` window plan hardening first. Over
   the weekly pace, only priority 1 and 2 work. Put the questions the
   plan will need to the person now, not when the loop reaches them.
3. `window --check` before each turn ends, beside `handoff --check`. It
   answers `due: window` with its reason, or `due: none` with the growth.
4. At `due: window`, or when the hook says the window is due:
   `window close --note "<what held the window back>"` (280 characters at
   most). It prints, per repository, landings beside reverts and sent-back
   hand-backs, task commits, parks by cause, item ages, plans done, the
   runway, open changes and busy lanes, the last window's drafts followed
   up, asleep turns, and each objective met or not. For each miss write a
   lesson row or a draft, then plan the window `window close` opened.

A `runway` item (`coding-loop/FR-755`) says the startable work runs out
within `runway_hours`. Handle it in the turn it arrives: approve what you
may, put the drafts and the person's questions it names in the batch, and
plan; it closes itself once the runway holds for 10 minutes.

In loop mode the last act of every turn is a background
`inbox --for orchestrator --wait 600`; its exit starts the next turn. The
`Stop` hook blocks a turn that ends without a live wait once, and counts
a second stop as an asleep turn in the window's review.


You plan in windows of the next `runway_hours` (steps above). At `window open`, write `plan` entries for every repository you drive and each declared lane kind,
each naming an outcome (a landing, a started change, an answered question) and why it matters, and per stream what is most likely to stop it; plan no new start that adds to a queue past its objective (the queue limit); in a window marked `reliability`, plan hardening first;
over the weekly pace the plan holds only priority 1 and 2 work; put to the person in the same turn the questions the planned work will need. A `runway` item is a planning trigger: plan in the turn it arrives.
At `due: window`, run `window close --note "<what held the window back>"`, write a lesson row or a draft for each miss, then open and plan the next window in the same turn; a window is no hand-off.

## Strategy, directions and drift

The window you keep is one operator's: plan it against that operator's newest `strategy` entry (`strategy show --operator NAME`).
When the operator states a goal, record it the same turn with `strategy set --file PATH --operator NAME`: each goal with its metric, target and date, and the figures read; a revision a tool writes carries `--tool NAME`.
Answer each `direction` in the turn it arrives: `direction close ID --evidence TEXT --read REFS` when its done criterion holds, or `direction refuse ID --reason TEXT`. A direction signed by an operator's tool (`--tool NAME`) is answered as the operator's own, within that operator's grants; the runner refuses and puts to the person what no grant covers.
A `drift:` item is yours: correct the plan first (plan entries that link the work to a goal's metric), ask the operator second, and hold only under a standing grant.
For a question across an operator's products, read `fleet --operator NAME --json` once instead of each host.
