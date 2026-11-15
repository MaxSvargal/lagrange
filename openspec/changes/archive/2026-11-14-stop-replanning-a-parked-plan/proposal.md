## Why

On the server loop, five approved changes produced about fifty parked
plan runs, each asking "overflow: choose continue, split or rewrite for
task plan (no estimate of the rest)". One loop's events show the chain:

- `start_check task=plan failing=["plan"] findings=1360`
- `turn: start_context=223872 budget=220000 tool_calls=0 halted=true new_session=true`
- `overflow kind=hard outcome=choose reason="no estimate of the rest"`
- `loop_ended exit=10 outcome=waiting`

Three causes compound:

- `Lagrange.Loop.Prompt.findings/2` inlines every start check finding,
  so 1360 findings put the first prompt over the session budget before
  the planner made a single tool call.
- The hard overflow that follows asks a person to choose continue,
  split or rewrite, though a continue starts the same prompt into the
  same wall.
- `Watch.planning/1` counts only live plan loops. A plan run parked on
  an answer is not live, so the next tick plans the change again, and
  each new run parks the same way.

## What Changes

- **A prompt inlines a bounded share of the findings**
  (`coding-loop/FR-279`). Every prompt that lists findings (handoff,
  next task, repair, restart) lists the first 20, each cut to one line,
  then the count of the rest and the gate log that holds them.
- **A prompt over the budget parks blocked** (`coding-loop/FR-279`). A
  turn halted at the hard limit with no tool call and a start context at
  or over the session budget parks `blocked` with an ask that names the
  prompt's size and the budget, instead of asking for continue, split
  or rewrite.
- **The watch plans a change once while its plan run waits**
  (`coding-loop/FR-280`). A change with a parked plan run is not
  planned again; it waits with a reason that names the run and the
  answer command.

## Non-Goals

- Changing what the plan run's start check runs, or which findings the
  product's gate reports.
- Code loops: `ran/3` already holds back every change with a code loop
  that was not orphaned, a parked one included, so the watch never
  starts a parked code change again.
- Withdrawing the parked plan runs already on the host: answering or
  withdrawing them stays a person's act.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-279` and `coding-loop/FR-280`.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Prompt.findings/2`,
  `Lagrange.Loop.Runner` (the overflow outcome),
  `Lagrange.Loop.Watch.decide/2` and `tick/2`.

## Consumers

- Axonn, Reelsberry, RESHER: their loops stop re-planning a parked
  change and their prompts stay inside the budget through their pin.
  Cost: one extra read of the repository's plan loops and parked task
  runs per watch tick.
  Escape hatch: the full findings stay in the gate log the prompt names.
