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
  again and move on; never decide it a second time.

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
   hand-off with a question.

A hand-off takes no lock and changes nothing for another person's
client; the next session's brief shows the same `state-hash:` if nothing
was written in between.
