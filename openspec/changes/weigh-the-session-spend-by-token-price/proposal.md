## Why

MEASURED 2026-11-14 on the server loop store (last 48 h, 317 coder
turns): 79 turns (25%) halted on the session spend wall and none on the
220000-token context wall. Each halt became a `choose` overflow ask (59
in 48 h) that holds its change for a person.

The wall is `session_spend` 20 times `session_tokens` 220000 = 4.4M
(`coding-loop/FR-285`). It sums each call's whole context (input,
cache creation and cache read), counted once per call
(`coding-loop/FR-376`). Every tool call re-reads the cached prefix, so
the sum grows with the square of the session's length while what the
calls cost grows with it almost linearly: a cache read is priced at a
tenth of an input token. A session of 35 to 62 tool calls at a 60k to
95k context reaches 4.4M: halted turns average 2.23M cache read and 35
tool calls, the largest 4.4M cache read, 62 tool calls and under 1000
output tokens. The same unpriced sum is the progress line "coder turn
ended: N tokens", so a person reads cache re-reads as fresh spend, and
the change breaker (`coding-loop/FR-282`) counts output at the price of
an input token.

The loop data is censored by the wall itself: no coder turn in 7 days
exceeds 68 tool calls (83 per session), while interactive sessions on
the same work run 150 to 200 tool calls and close their tasks.

The wall is the `session_spend` default at `packages/lagrange_loop/lib/lagrange/loop/config.ex:107`.

## What Changes

- A model call's weighted tokens are its input, cache-creation,
  cache-read and output tokens times per-class weights, by default the
  price shares 1, 1.25, 0.1 and 5. Each `turn` event records
  `weighted` beside the four counts, and each `closed` event the sum
  over the task's turns (`coding-loop/FR-453`).
- The session spend wall sums weighted tokens, not contexts. The
  default `session_spend` becomes 18: 3960000 weighted tokens at
  `session_tokens: 220000`, so a 200-call session at the measured p90
  rate (about 2.1M) passes and a runaway halts near 400 calls
  (`coding-loop/FR-285`). The per-call context wall at
  `session_tokens` is unchanged.
- A turn halted by the spend wall with no closing note continues in a
  fresh session while its session moved the tree, under the same
  `repairs` count as a halt at the context budget; it parks `blocked`
  only when the session moved no line or the continues are used up
  (`coding-loop/FR-377`). The count is a backstop; progress decides.
- The change breaker sums weighted tokens; the default `change_spend`
  becomes 72: four session walls, one task's autonomous allowance of
  three sessions plus one answered session (`coding-loop/FR-282`).
- The progress line of a turn shows its weighted tokens and its peak
  context: `coder turn ended: 2068400 weighted tokens, peak context
  160002` (`coding-loop/FR-236`).
- `coding-loop/FR-376` keeps the call identity and drops "context"
  from what it counts; its scenarios that expect a park set
  `repairs: 0`.

## Non-Goals

- The per-call context wall and the default `session_tokens`.
- Per-model weights. One set of class weights holds for every model;
  the newest models price a cache read at 0.05 of an input token, so
  the default over-weighs it and halts earlier, never later.
- `mix lagrange.loop status`: its lines already split the four classes.
- A reviewer turn's spend: it has a per-call wall and no session wall
  (`coding-loop/FR-284`).
- The weekly ledger, forecast and controller of
  `pace-the-loop-to-a-weekly-budget-and-tune-it-live`: this change
  reads the same `budget: [weights:]` setting and adds no ledger.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-453` (a call's weighted tokens);
  modifies `coding-loop/FR-285` (the spend wall sums weighted tokens,
  default 18), `coding-loop/FR-282` (the change breaker sums weighted
  tokens, default 72), `coding-loop/FR-376` (the call identity counts
  each call once), `coding-loop/FR-377` (a note-less halt at the spend
  wall continues while its session moves the tree) and
  `coding-loop/FR-236` (the turn line shows weighted tokens and the
  peak context). `coding-loop/FR-282` and `coding-loop/FR-285` come
  from `bound-every-loop-spend`; `coding-loop/FR-376` and
  `coding-loop/FR-377` from `count-each-call-once-against-the-session-spend`
  as `continue-a-halted-task-while-its-tree-advances` modifies them.
  This change depends on both.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Config` (defaults, `budget:
  [weights:]`), `Lagrange.Loop.Agent.Stream` (a call's four counts),
  `Lagrange.Loop.Agent.Cli` (passes them to `on_call`),
  `Lagrange.Loop.Agent` (the `on_call` type), `Lagrange.Loop.Runner`
  (the spend counter, the `turn` and `closed` events, the overflow
  outcome), `Lagrange.Loop.Spend` (the change breaker),
  `Lagrange.Loop.Progress` (the turn line), `Lagrange.Loop.Reviewer`
  (its `on_call` and its `turn` event).

## Consumers

- RESHER: through `packages/lagrange_loop/lib/lagrange/loop/runner.ex`,
  a coder session on its loop host runs to 200 tool calls and more
  without a spend halt, a halted session that moved the tree goes on
  in a fresh session instead of asking, and the progress line shows
  what a turn cost and how large its context grew.
- Reelsberry, Axonn: the same.

Cost: four integer counts per call in place of one, one `weighted`
field per `turn` and `closed` event.
Escape hatch: `loop: [budget: [weights: [...]]]` sets each class's
weight (all four at 1.0 sums raw tokens); `loop: [session_spend: nil]`
and `loop: [change_spend: nil]` turn either wall off; `loop: [repairs:
0]` turns the continue off.
