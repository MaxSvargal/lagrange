## Why

The plan check diffed a plan worktree against the base branch's name.
On the host the local `main` lagged the start point the worktree was
cut from, so 1350 files of other commits each became a finding, and the
planner's first prompt carried 1360 of them. The same name fed the
check, the handoff and the finish review.

`stop-replanning-a-parked-plan` closed one storm: a parked plan run was
planned again on every tick. An audit of `lagrange_loop` found more
paths that spend model tokens again and again without progress:

- A plan run that ends any other way (stalled, failed, crashed,
  orphaned, refused, or converged but `plan_not_landed`) leaves
  `plan: ready` or no plan on the base, so the next tick (60 s) starts a
  planner and one or two reviewer sessions again. A replan resumes the
  last planner session even when it ran in another worktree, where the
  agent CLI has no transcript of it.
- The stream breaker (`coding-loop/FR-031`) dedupes its window by change
  and task, so fifty parks of task `plan` count once; it counts only
  `closed` and parked verdicts; and a change without `stream:` never
  matches its own events.
- Answering an overflow park resumes the session that hit the budget,
  so every answer but `rewrite` spends a full context for nothing.
- A reviewer session has no budget, takes no machine slot, records no
  tokens, and a harness error is asked again as `unknown`.
- A session's running total is not bounded: the hard limit reads one
  call's context.
- Runs parked on the same ask open no alert, and each usage-limit fault
  opens a new item.
- An exit 75 after a turn drops the session; the unit's restart starts
  the task in a new one.
- The finish rehearses on every `graded` call, even when `rehearsal.txt`
  already records the tree.
- A task whose start check already passes gets no word of it, and the
  coder reads for turns until the run stalls on an unmoved turn.

## What Changes

- **A loop diffs against the commit its worktree was cut from**
  (`coding-loop/FR-290`): the fork point of the branch and the start
  point, never the base branch's possibly stale local name.
- **A plan run that did not land runs once per change text**
  (`coding-loop/FR-281`). The watch does not plan a change whose newest
  ended plan loop has no `plan_landed` event while
  `openspec/changes/<id>/` on the base is the tree that loop started
  from; an answered run releases it, a parked one keeps its answer
  reason (`coding-loop/FR-280`). A replan whose resumed planner session
  faults before its first call starts a new session from the last note.
- **Every end counts, and a change has its own spend breaker**
  (`coding-loop/FR-282`). The stream window keeps one entry per task
  run and counts every verdict and harness fault; a change without
  `stream:` matches its own events. A change whose turns spent more
  than `change_spend` × `session_tokens` fresh tokens since its last
  closed task, landing or lift gets the hold `change:<id>` and an alert;
  the watch does not start it and the runner parks before its next turn.
- **An answer to an overflow starts a new session**
  (`coding-loop/FR-283`) with the continue prompt, the handoff and the
  answer.
- **A reviewer turn runs under the coder's guards**
  (`coding-loop/FR-284`): the session budget, the machine slot, a `turn`
  event with role `reviewer`, and no second ask after a harness error.
- **A session's total is bounded** (`coding-loop/FR-285`): a turn halts
  once its session's calls sum past `session_spend` × `session_tokens`
  and the task parks `blocked` naming both.
- **The same ask alerts once** (`coding-loop/FR-286`): three or more runs
  of a change waiting on one ask open one alert and place the change's
  hold; the usage-limit fault item has one key per change.
- **A restarted unit resumes the session** (`coding-loop/FR-287`) the
  last turn of the task ran in.
- **The finish rehearses once per tree** (`coding-loop/FR-288`): when
  `rehearsal.txt` records the current `packages/lagrange_loop/lib` tree,
  no rehearsal turn runs.
- **A task whose check already passes is told so** (`coding-loop/FR-289`):
  the first prompt says the check passes and asks for the proof or the
  missing part, so the coder does not read for turns without a target.

## Non-Goals

- New gate steps: these are runtime guards in `lagrange_loop`.
- Withdrawing runs already parked on a host, or lifting holds by
  itself: both stay a person's or the orchestrator's act.
- Changing what a plan run checks or how a coder session rotates.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-281` to `coding-loop/FR-290`.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Watch`, `Lagrange.Loop.StreamCost`,
  `Lagrange.Loop.Spend` (new), `Lagrange.Loop.Runner`,
  `Lagrange.Loop.Reviewer`, `Lagrange.Loop.PlanRun`,
  `Lagrange.Loop.Rehearsal`, `Lagrange.Loop.Config` (keys
  `change_spend`, `session_spend`), `Lagrange.Loop.Store.TaskRun` (an
  update that records a run's session), and `mix lagrange.loop resume
  --change NAME`.

## Consumers

- Axonn, Reelsberry, RESHER: their loops stop re-running failed plans,
  stop counting a parked task once, and hold a change that spends
  without closing a task, through their pin.
  Cost: a few more reads per watch tick and per turn.
  Escape hatch: `change_spend: nil` and `session_spend: nil` turn the
  two spend bounds off; `mix lagrange.loop resume --change NAME` lifts
  a change's hold.
