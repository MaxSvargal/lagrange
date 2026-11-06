## Why

The owner is moving to several people and several projects on one Linux
server, each project in an endless loop, with a pool of providers of
any kind (`claude_cli`, `codex_cli`, `cursor_cli`, `api`) granted per
project. The sibling draft `schedule-coder-turns-across-credentials` (on
`lane/team-loop`) places each coder turn on a provider the pool allows
for the role. It does not say which of several allowed providers is the
better buy for a given kind of work, and nothing else does:

- `coding-loop/FR-034` shows cost per closed task, first-pass share,
  repairs and reviewer findings per tier (role, blast radius, model) over
  the last 20 tasks. It has no provider kind and no task class, and it
  counts closed tasks, so a cheap provider whose work the reviewer sends
  back looks cheap.
- `coding-loop/FR-065` steps one model per blast radius along a person's
  `tune: [tiers:]` list, one position at a time after a dwell of hours.
  It moves a single knob for the whole radius and never compares two
  providers side by side.

So with a pool, the first allowed provider takes every turn, and the
person learns which one pays only by reading `status` and editing the
placement by hand.

## What Changes

- **Each arm is measured per cell** (`coding-loop/FR-172`). An arm is a
  provider kind and a model; a cell is a role, a blast radius and a task
  class. From run events the loop computes, per cell and arm over a
  window: first-pass check rate, repairs per task, reviewer rejections
  per task, tokens and turns per ticked task, and cost per accepted task,
  where an accepted task is a ticked task whose change landed and the
  cost counts every turn the arm spent, parked and repaired work
  included. The cost is in weighted tokens for every kind; an `api` arm
  also shows dollars beside it.
- **The scheduler prefers the cheapest measured arm** (`coding-loop/FR-173`).
  Within what the placement rules allow, a deterministic rule picks the
  arm with the lowest cost per accepted task among arms with at least a
  minimum sample, keeps the current arm unless another is cheaper by a
  margin, and sends a fixed share of starts to the least-sampled arm so
  every arm keeps a current measurement. No model decides, a `critical`
  change never explores, and each choice is a run event the same events
  reproduce.
- **`status` shows the table** (`coding-loop/FR-174`), and `metrics --json`
  and its MCP tool carry it from the same computation.

## Non-Goals

- Choosing which providers exist, their placement rules, or a
  provider's quota: `schedule-coder-turns-across-credentials` and
  `share-one-capacity-ledger-across-a-hosts-loops` on `lane/team-loop`.
- A model, a bandit with random draws, or any learned policy in the
  choice. The rule is code with fixed thresholds a person sets.
- Routing the reviewer. The reviewer's model stays the product's pin
  (`coding-loop/FR-022`), so a coder arm is never judged by itself.
- Comparing arms across projects. Each tenant's loop measures its own
  work; a shared table would mix products whose tasks differ.
- Changing the weekly pacing (`coding-loop/FR-060` to `FR-064`). The
  router reads the pace and does not compute it.

## Assumptions

- `schedule-coder-turns-across-credentials` gives every coder and planner
  session a provider kind (`claude_cli`, `codex_cli`, `cursor_cli` or
  `api`) and a provider, records both on the turn's run event, and exposes the arms its
  placement allows for a role and radius as an ordered list. This draft
  names that change in prose only: its `depends_on` lists changes on this
  tree, and the sibling is added when it reaches the base.
- `share-one-capacity-ledger-across-a-hosts-loops` keeps the weekly
  ledger of `coding-loop/FR-060` per provider, with weighted tokens per
  turn and the pace the router reads as eligibility.
- A task class is read from the task's line before the session starts.
  The three default classes are enough to start; a product adds its own
  through a module.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-172` to `coding-loop/FR-174`.

## Impact

- `packages/lagrange_loop`: a new `Lagrange.Loop.Route` (the table and
  the choice) and `Lagrange.Loop.Route.Classes` (the default task
  classes, behind a behaviour), the scheduler's session start calls it,
  `Lagrange.Loop.Tune` skips the model knob for a routed role, `status`
  and `metrics` gain the routing block; `loop:` key `route: [enabled:,
  window:, min_sample:, explore_share:, margin:, classes:]`.

## Consumers

- RESHER: its loop runs on a pool of `claude_cli` and `codex_cli`
  providers; contained
  test-first tasks go to whichever arm lands them for less, with the
  numbers in `status`. Cost: none beyond the pool. Escape hatch:
  `route: [enabled: false]` keeps placement order.
- axonn, Reelsberry. Cost: none until they adopt the loop and a pool of
  more than one arm.
