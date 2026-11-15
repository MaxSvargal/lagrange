## Why

The RESHER loop stalls on asks nobody answers. MEASURED 2026-11-14 on
the loop host: in 3 days 58 coder turns halted at the context budget
(overflow kind `hard`, outcome `choose`, "no estimate of the rest");
each parks its run on an ask for the orchestrator, three such runs hold
the whole change, and the parks trip the stream breakers. Two causes:

- The agent CLI (Claude Code 2.1.317) reuses one message id across the
  successive model calls of a turn. `Lagrange.Loop.Agent.Stream` and the
  runner's spend counter identify a call by its message id alone, so
  they fold distinct calls into one: a turn's call sum and the session
  and change spend are undercounted, and its figures read the wrong
  calls.
- `coding-loop/FR-377` continues a note-less halt at the budget once,
  and only while the kept tree holds no more blocking findings than
  `repairs`. A task that is half done at the budget almost always has
  failing checks, so it asks on its first halt.

## What Changes

- A model call is identified by its message id together with its input,
  cache-creation and cache-read tokens. The content-block events of one
  call share all four; a later call that reuses the id carries other
  figures and counts as its own call. The turn figures, the peak and
  the spend counter read calls by this one identity
  (`coding-loop/FR-376`).
- A turn halted at the context budget with no closing note continues in
  a fresh session from the kept tree while the task has continued fewer
  than `repairs` times in the run and the halted session moved the tree.
  The kept tree's blocking findings no longer decide it. It asks
  `choose` only when the session moved no line or the continues are
  used up (`coding-loop/FR-377`).
- Lagrange's own `.gatehouse.exs` sets `loop: [session_tokens: 400_000]`.

## Non-Goals

- Raising `session_spend`, `change_spend` or the default
  `session_tokens` of `Lagrange.Loop.Config`.
- The repeated-ask hold across runs: `answer-the-loops-repeated-asks-by-rule`
  owns it.
- The stream breakers' thresholds: fewer parks reach them.
- A halt by the spend cap or a prompt that starts over the budget: both
  still park blocked.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: modifies `coding-loop/FR-376` (a call's identity is its
  message id with its usage figures) and `coding-loop/FR-377` (a
  note-less halt continues while its session moves the tree, up to
  `repairs` times). Both requirements come from
  `count-each-call-once-against-the-session-spend`, which this change
  depends on.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Agent.Stream` (`call/1`, `calls/1`),
  `Lagrange.Loop.Agent.Cli` (passes the call key to `on_call`),
  `Lagrange.Loop.Agent` (the `on_call` type), `Lagrange.Loop.Runner`
  (the spend counter, the overflow outcome).
- `.gatehouse.exs`: the `loop:` section.

## Consumers

- RESHER: through `packages/lagrange_loop/lib/lagrange/loop/runner.ex`,
  a coder turn on its loop host counts every call it makes against its
  spend, and a task halted at the budget goes on in a fresh session
  while it makes progress instead of parking for a person.
- Reelsberry, Axonn: the same.

Cost: one call key per stream event, one tree id per attempt.
Escape hatch: `loop: [repairs: 0]` turns the continue off;
`loop: [session_spend: nil]` turns the spend cap off.
