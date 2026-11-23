## Context

The orchestrator is a chat session, the operator's only window onto the
loop (owner, 2026-11-23). It acts only when invoked: by the operator, or
by the harness when a background command it started exits. The loop's
store already holds what a plan and a review need: `plan` entries
(`coding-loop/FR-196`), run events, items with their addressee and age,
and the reported context size the hand-off hook reads
(`coding-loop/FR-198`).

## Goals / Non-Goals

Goals: a session that never sleeps while the loop has work, a plan per
window that covers every stream, a review per window built from figures,
and a warning while the queue still holds hours of work.

Non-Goals: see the proposal.

## Decisions

### D1. The window is measured in context tokens, set by the operator

The owner's words: the length does not matter much, it is what suits the
operator; orient on 200k; the harness may differ. A window closes when
the context the session reports has grown by `window: [tokens:]` since
the window opened (default 200000), or at a compaction, whichever comes
first. Growth, not the absolute size: after a compaction the context
restarts small, and a harness with a large model window would otherwise
hold one window for days. The context size comes from the same source as
`due: context`: the hook reads the last assistant line's input,
cache-read and cache-creation tokens. The window's opening size is the
size reported at `window open`.

Alternative: a clock (4 hours). Rejected: the owner moved the window to
tokens, and a clock fires on a quiet session that has nothing to review.

### D2. The 4 hours become the plan's horizon

The first message asked for a plan of the next 4 hours. The plan at a
window's open covers `runway_hours` (default 4) of the seats' work, and
the runway item (D4) fires when less than that is startable. The window
says when to plan again; the horizon says how far ahead.

### D3. The review's figures are code, the causes are the orchestrator's

`window close` is deterministic: it reads events, items and ledger rows
between the window's open and now, and prints the block in a fixed
order. Nothing in it is estimated. The orchestrator then writes the
causes of each miss through the paths that exist: a lesson row, a draft
or the `## Evidence` of a matching draft. This keeps the review cheap (one
command) and keeps judgment out of the numbers. The figures are one
`window_closed` event with a `data` map; the open is a `window_opened`
event with the opening context size and the person. A window belongs to
a person: two people driving one loop each have their own windows.

### D4. The runway counts startable work, not approved work

Runway hours of a repository = the open tasks of its startable changes
(approved, not held, not waiting on a person, every `depends_on` landed)
times the median minutes from `task_started` to the task's `closed`
event over the last 14 days, divided by the repository's lanes. With
fewer than 10 closed tasks in that period the median is 30 minutes.
Where `coding-loop/FR-211` declares lane kinds, the item shows the runway
per kind against `hardening_share`, so a feature queue cannot hide an
empty hardening queue. The item is one per repository, keyed so a
repeat updates it, and closes itself when the runway is at or above the
setting.

### D5. The session is re-invoked by its own wait, and a hook enforces it

In the desktop app and in Claude Code a background command re-invokes
the session when it exits. The skill's cycle already waits with `inbox
--for orchestrator --wait 600`, a blocking command in the harness's
background mode as `coding-loop/FR-410` requires; this change makes the
wait the last act of every loop-mode turn. An item ends it at once; the
timeout ends it after 600 s and runs the holds check, which the skill
already requires every cycle because a stalled loop sends no item.

A line of the skill is a request, not a mechanism. The plugin adds a
`Stop` hook: while `inbox --wait` runs it keeps a marker with its process
id under the git common directory, and when an orchestrator session's
turn ends with no live marker the hook blocks the stop once, with the
instruction to start the wait. The harness's `stop_hook_active` flag
makes it a single nudge, never a loop; a turn that still ends without a
wait is a `session_asleep` event. This is the reminder the owner asked
for.

Decided by the owner on 2026-11-23 ("Ok" to the recommendation): the
timeout stays 600 s for the first week of `session_asleep` and empty-wake
counts; lengthening it is decided on those figures.

### D6. A window closes in place

At `due: window` the orchestrator closes the window, plans the next one
and keeps the session. The ledger and the brief hold the plan and the
review, so a compaction that follows loses nothing the next turn needs:
the first loop call after it is `brief --orchestrator`, as today.

### D7. The hand-off becomes the operator's choice

Decided by the owner on 2026-11-23, answering design Open Question 1 of
the first draft with "Yes" to option (a): the orchestrator closes a
window in place, hands off only on the operator's request, and the
hand-off triggers are off by default. Two change requests apply it to the
running changes, accepted and applied the same day:
`hand-the-orchestrator-to-a-fresh-session` SCR-004 (`coding-loop/FR-198`
defaults `on_compaction: false`, `context_tokens: nil`, `landings: nil`;
`coding-loop/FR-199` hands off at a trigger the operator turned on or on
their request, else keeps the session; it supersedes that change's
SCR-001), and `keep-loop-agents-silent-until-the-handoff` SCR-001 (the
orchestrator sentence of `coding-loop/FR-226` keeps only the subagent and
clearing rules). This change therefore depends on the first and does not
repeat their tasks.

### D8. The fuel gauge is checked against what happened

The runway's median task time (D4) is a guess about the future. Each
window's review prints the runway the open window started with beside the
task-hours the loop actually closed in it, so a gauge that misleads shows
in the first windows rather than in a stall. The runway item closes only
after 10 minutes at or above the setting, the same calm period the seat
target uses (`coding-loop/FR-561`), so a runway around the threshold does
not open and close an item each tick.

### D9. A dead orchestrator is still seen

When the harness is closed, nothing re-invokes the session and the
`Stop` hook never runs. The person is still told:
`raise-an-unseen-item-past-its-age` (`coding-loop/FR-573`, approved) sends
an orchestrator item older than 60 minutes through `on_wait`, and the
`runway` item is such an item. This change adds no second alarm.

### D10. Practices from flow and reliability work, made into figures

The owner asked on 2026-11-23 to apply the practices proposed with the
risk review ("Yes, apply all of it", translated from Russian).

- Queues grow steeply as a resource nears full use (Kingman). The dense
  load goes on the lanes; the person, the reviewer and the gate seat keep
  slack: the skill starts nothing new that adds to a queue past its
  objective.
- Cycle time is work in progress over throughput (Little). The review
  prints the open changes, the busy lanes and the median change hours
  together.
- A measured target is gamed alone (Goodhart). Landings are printed beside
  reverts and send-backs.
- A review counts only when its actions close. The review prints how many
  of the previous window's drafts are approved, landed or withdrawn.
- An objective with a budget (SRE). A missed objective gives the next
  window to reliability, marked so the brief and the plan both show it.
- Intent with each order (mission command). Each plan entry says why it
  matters, so a lane or the next window can adapt it without losing the
  aim.
- Skill evaluation. Three cases in the skill's `evals/evals.json` check the
  cycle by a run, not by reading.

Not added: a separate Definition of Ready. The runway's "startable" (D4)
is that rule: approved, not held, nothing waiting on the person, every
dependency landed.

## Risks / Trade-offs

Each risk with what covers it.

- **Busy is not output.** A dense load on the orchestrator can become
  acts and drafts nobody needs. Covered: the review counts landings and
  task commits, not acts; the open-change ceiling of
  `limit-open-changes-and-reserve-a-hardening-share` (`coding-loop/FR-210`)
  still holds new feature starts; a plan entry names an outcome (a
  landing, a started change, an answered question), not an activity.
- **A dense load spends the week.** Covered: over the weekly pace the
  plan holds only priority 1 and 2 work (the skill's pacing rule, stated
  in `coding-loop/FR-756`), and the wait stays, so the session reacts
  without starting more.
- **Empty wakes cost tokens.** One every 600 s at most, each a short turn
  over a cached context. Covered: counted by task 4.2 and decided on a
  week of figures (D5).
- **The median task time is a rough fuel gauge.** Covered: D8 prints the
  forecast beside the result every window, and the item has a calm period.
- **The skill's rule is ignored.** Covered: the `Stop` hook (D5) nudges
  once and counts what it could not prevent.
- **The harness is closed or cannot re-invoke a session.** Covered: the
  item ages into `coding-loop/FR-573`'s alert (D9). In a harness without
  background re-invocation the hook still counts the asleep turns, so the
  gap shows in the metric.
- **Two people, one loop.** A window belongs to a person (D3); the
  `runway` item is one item, and the first act on it wins
  (`coding-loop/FR-206`).
- **The brief grows.** One window line and one line of figures, inside
  `brief_bytes`; open `plan` entries are already never dropped
  (`coding-loop/FR-196`).
- **The approved changes this one leans on are not built yet.** Lane
  kinds (`coding-loop/FR-211`), the seat target (`coding-loop/FR-561`) and
  the aging alert (`coding-loop/FR-573`) are approved, not on the tree.
  Covered: every use is conditional (per kind only where kinds are
  declared; D8's calm period is fixed here, not read from `FR-561`), so
  each task here passes without them.

## Open Questions

None. The two questions of the first draft were answered on 2026-11-23
(D5, D7).
