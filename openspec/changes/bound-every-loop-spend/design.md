## Context

`Watch.tick/2` plans a change while `plan?/2` holds and no live plan
loop has it; `Watch.parked/1` (`coding-loop/FR-280`) sets aside changes
whose plan run waits on an answer. `PlanRun.run/3` returns `:waiting`
on `plan_not_landed` with no inbox item. `Runner.record/5` writes every
event; `record_turn/6` writes a `turn` event per coder turn.
`StreamCost` reads `closed` and parked `verdict` events per stream.
`Reviewer.ask/4` runs a turn through `Accounts.turn/3` with
`machine: nil`. `Runner.turn/2` builds `on_call` from one call's
context. `Runner.answer/4` resumes `run.session_id`. `Runner.graded/4`
rehearses whenever the finish gate asks for it.

## Decisions

### D0. The fork point, not the base name

The worktree is cut from `Git.start_point/3` (`origin/green` when it
holds the change), while `st.base` names the base branch, whose local
ref on a host can lag by hundreds of commits. Every diff the loop makes
itself (`PlanCheck`, the plan's squash in `PlanRun`, `Handoff.build/5`,
`Finish.prompt/3`, the stable-part revert) reads `Git.fork_point/2`: `git merge-base HEAD
START` in the worktree, falling back to the start point. After
`bring_base` merges the start point, the fork point moves with it. The
base name stays for landing, which targets the branch, and for the
product gate's `--base`, which `coding-loop` scenarios name.

### D1. One rule for plan loops that did not land

`Watch.unlanded/2` replaces `parked/1`. It reads the plan loops of the
repository with an outcome, takes the newest per change, and holds the
change when that loop has no `plan_landed` event, its `commit`'s
`openspec/changes/<id>` tree is the current commit's, and it was not
answered and left running again. A loop still waiting keeps the
`coding-loop/FR-280` reason; any other names the run, its outcome and
the directory whose change releases it. `Runner.start/7` records the
start commit on loops it creates, so a plan run started by hand is held
too. The tree is read with `git rev-parse COMMIT:PATH`, one call per
held candidate.

Rejected: a hold placed by the plan run. It needs a lift, and the
change's own text changing is the event that makes a new plan worth
its tokens.

### D2. A faulted planner resume falls back once

The agent CLI keeps a transcript per working directory, and each plan
loop has its own worktree, so resuming the last `plan_closed` session
from another loop faults before any call. `attempt/4` retries a first
turn that resumed a session and faulted without an answer, once, in a
new session with the prompt the task would have had fresh (the handoff
carrying the prior note). The resume is still tried first, so
`coding-loop/FR-017/S7` holds where the transcript is reachable.

### D3. The stream window and the change breaker

`StreamCost.tasks/3` keeps the newest event per task run (the event's
own `seq` when it has none), reads `closed`, every `verdict` and
`harness_fault`, and matches a change's events without `stream` when
the stream is the change itself. Every non-`closed` entry counts in the
share.

`Lagrange.Loop.Spend` sums a change's `turn` events (`input`,
`cache_creation`, `output`) since its newest `closed`, `landed` or
`plan_landed` event and the last lift of its hold. Cache reads are left
out: they re-read context a session already paid for and grow with
every call of a healthy session. Over `change_spend` (default 3) ×
`session_tokens` it places `change:<id>` (lifted by `mix lagrange.loop
resume --change NAME`) and calls `Inbox.alert/3` with key
`spend:<id>`. `Watch.tick/2` passes `Spend.held/3` of the base's open
changes, which places the holds a change's spend calls for, to
`decide/2` as `:changes`. The runner checks before each task (a held
change records `held` and waits, with no task run) and before each turn
but an answer's (it parks the run with the hold's reason). An answer is
a person's word to go on, so it skips the check; the next turn checks
again until the hold is lifted.

### D4. An overflow answer is a continue

`answer_prompt/7` for an ask starting `overflow:` and an answer that is
not `rewrite:` builds `Prompt.continue/2` from the handoff and the last
overflow note, adds the answer, and resumes nothing.

### D5. The reviewer's turn

`Reviewer.ask/4` halts a call at `session_tokens`, passes
`ctx.machine` (the runner and plan run give the profile's turns
directory and `lanes`), returns each turn's figures as `:turns`, and
does not ask again when the turn returned `{:error, _}`. The runner and
the plan run record each as a `turn` event with role `reviewer`; a
failed turn parks the finish naming the error. The status metrics read
coder sessions only, so they skip reviewer turns.

### D6. The session's running total

`on_call` adds each call's context to a counter that starts at the
session's `spent`; at `session_spend` (default 20) × `session_tokens`
it halts. After the turn the session keeps `spent`. `overflowed/7`
treats a halt over that total as `blocked`, naming the total and the
cap.

### D7. The same ask

`Watch.tick/2` groups waiting task runs by change and ask with hex ids
and numbers replaced. A group of 3 or more opens one alert keyed
`same-ask:<change>:<hash>` and, when that alert is new, places
`change:<id>`, so a lift stands while the alert stays open. The usage-limit
fault item's key is `limit-fault:<change>`.

### D8. The session across a restart

After each turn the runner writes the turn's session on the running
`TaskRun` (`:note_session`). `start_task/3`, in a loop that already has
a running run of the same task with a session, resumes that session.

### D9. One rehearsal per tree

`Rehearsal.current?/2` reads `tree:` and `outcome: converged` from the
change's `rehearsal.txt` and compares the tree with the current
`packages/lagrange_loop/lib` tree. `graded/4` then commits the file if
needed and grades again without a rehearsal turn.

### Findings cap

`Prompt.findings/2` already bounds repair, restart and the handoff,
which carries the continue and first prompts; nothing else lists
findings.

### D10. A passing start check

A coder handed a task whose check already passes, with no findings, read
the codebase for three turns and stalled on "the turn moved no line".
`Runner.context/5` carries the start check's `passed`, and
`Prompt.first/1` and `Prompt.next/1` then say the check already passes
and ask for the proof or the missing part before any edit. The ladder's
stall on an unmoved turn stays as it is: it already stops at the first
such turn.
