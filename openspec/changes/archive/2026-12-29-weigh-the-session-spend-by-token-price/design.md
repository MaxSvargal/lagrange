## Context

See proposal.md - Why. Code as of `266418863`, with
`continue-a-halted-task-while-its-tree-advances` (lane
`lane/overflow-autonomy`, `a8cbe4427`) on top:

- `Runner.turn/2` builds `on_call`, called per stream event with
  `{key, context}` from `Stream.call/1`. It adds a call's context to a
  `:counters` slot the first time its key is seen (`coding-loop/FR-376`),
  halts with `:budget` when one context reaches `session_tokens`, and
  with `:total` when the slot reaches `session_total/1`,
  `session_spend` times `session_tokens`. The slot carries over a
  resumed session (`st.session.spent`).
- `Runner.overflowed/7` continues a note-less `hard` halt whose session
  moved the tree, up to `repairs` times (`coding-loop/FR-377`); a
  `total` halt is `blocked` by `over_total/2` before any other clause.
- `Spend.tail/2` (the change breaker, `coding-loop/FR-282`) sums
  `input + cache_creation + output` of the `turn` events since the last
  closed task: it already leaves cache reads out, and counts output at
  the price of an input token. The proposal's brief said the breaker
  reads the same sum as the session wall; it does not.
- `Progress.line("turn", d)` prints the sum of all four classes.
- `Config` validates `budget:` with `weekly_tokens:` and `reserve:`;
  `coding-loop/FR-060` (approved, not built) adds `budget: [weights:]`
  with the defaults this change uses.
- `Reviewer` halts a call at `session_tokens` and records a `turn` event
  with the four counts; it has no session wall.

## Measurements

MEASURED 2026-11-14 on the server loop store, last 48 h, 317 coder
turns:

- 79 turns (25%) halted with overflow kind `total`, none with `hard`.
- 59 `choose` overflow asks.
- Halted turns: average 2.23M cache-read tokens and 35 tool calls; the
  largest 4.4M cache read, 62 tool calls, output under 1000 tokens.
  Peaks: 95k average, 136k largest.

MEASURED 2026-11-14 by the orchestrator on the same store, 7 days:

- No coder turn exceeds 68 tool calls, no session 83. This is
  censored: the 4.4M wall halts every longer session, so the loop's own
  data cannot show how long a healthy session runs.
- Interactive agent sessions on the same work run 150 to 200 tool calls
  and close their tasks (the owner's observation; the orchestrator's
  own subagents show 183, 74 and 69 tool uses).
- Weighted cost per call (input + 1.25 cache creation + 0.1 cache read
  + 5 output) over sessions never halted: p50 about 8k, p90 about 10.5k
  (227k over 28 calls, 497k over 47 calls).

Price shares (Anthropic's price list, read 2026-11-15): output costs 5
times an input token on every current model; a 5-minute cache write
1.25 times, a 1-hour write 2 times; a cache read 0.1 times on most
models and 0.05 times on Claude Opus 5.5 and Claude Sonnet 5.5.

## Goals / Non-Goals

**Goals:** a wall that reads what a session costs; a halt only for a
session that is running away; progress, not a count, decides whether a
halted task goes on.

**Non-Goals:** see proposal.md. Re-deriving the per-call context wall.

## Decisions

### D1. Weigh each class by its price share, not count uncached tokens

A call's weighted tokens are `input x 1.0 + cache_creation x 1.25 +
cache_read x 0.1 + output x 5.0`, the defaults of `coding-loop/FR-060`,
read from the same `loop: [budget: [weights:]]` setting.

Alternative: count uncached tokens only (input, cache creation,
output). Rejected: a runaway that loops over a cached prefix spends no
uncached tokens and would never halt; reads are a tenth of the price,
not free. It also prices output at an input token's, a fifth of its
price, and the output of a session is what grows the context of every
later call.

Alternative: dollars from the `result` event's `total_cost_usd`.
Rejected: it arrives at the end of a turn, so it cannot halt a call in
flight, and it is absent on some turns and some accounts.

The defaults over-weigh a cache read twice on Claude Opus 5.5 and
Claude Sonnet 5.5: the wall halts earlier there, never later. Per-model
weights are left to `coding-loop/FR-060`'s ledger.

### D2. The wall stays a multiple of `session_tokens`, default 18

The session wall is `session_spend x session_tokens` weighted tokens;
the default `session_spend` goes from 20 to 18, 3960000 at 220000.

- A 200-call session at the p90 rate (10.5k per call) weighs about
  2.1M: margin 1.9. The scenario `coding-loop/FR-285/S2` (200 calls
  growing from 20k to 160k context, 2068400 weighted) passes while its
  contexts sum to 18.07M, four times the old wall.
- A runaway halts at about 377 calls at the p90 rate and 495 at the
  p50 rate; at a context near the soft share (176k, about 20k per call)
  after about 200. `coding-loop/FR-285/S3` halts at its 360th call of
  11002 each.
- The measured healthy worst case (62 calls, 4.4M cache read) weighs
  about 0.6M, a sixth of the wall.

The wall scales with `session_tokens` because a call's cost does: 0.1
of its context dominates, and the context a session reaches is set by
its budget and soft share. Lagrange's `session_tokens: 400_000`
(design D4 of `continue-a-halted-task-while-its-tree-advances`) puts
its wall at 7.2M, about the same number of calls at its larger
contexts.

Alternative: an absolute figure (`session_spend_tokens: 4_000_000`).
Rejected: every product that raises `session_tokens` would need to
raise it too, or its sessions would halt sooner as the budget grew.
Alternative: keep 20 (4.4M, about 420 calls at p90). Rejected by a
hair: the orchestrator's target is "near 400 calls, about 4M"; 18 is
nearer, and the continue of D3 makes an early halt cheap.

### D3. Progress decides: a spend halt that moved the tree continues

A note-less `total` halt whose session moved the tree continues in a
fresh session, under the `repairs` count it shares with a `hard` halt
(`coding-loop/FR-377`); a session that moved no line, or a task whose
continues are used up, parks `blocked` with the ask of
`coding-loop/FR-285`. In `Runner.overflowed/7`, `over_total/2` moves
below the two FR-377 clauses, which match `kind in ["hard", "total"]`;
the no-line and used-up clauses park `blocked` for `total` and `choose`
for `hard`. The fresh session starts its spend slot at 0.

The count alone cannot tell a long healthy session from a runaway: the
loop's data is censored at 68 calls and a 200-call session is normal.
The tree can: a runaway that loops edits nothing. So the count becomes
a checkpoint that hands a moving task a fresh, smaller context (its
calls cost less there), and the stop belongs to the no-progress test.
A task costs at most `repairs + 1` session walls before a person sees
it.

Alternative: keep every `total` halt `blocked`. Rejected: it keeps the
ask a person must answer for a session that was making progress, the
defect this change removes.

### D4. The change breaker sums weighted tokens, default 72

`Spend.tail/2` sums each `turn` event's `weighted` (or its four counts
at the default weights for an event recorded before this change). The
default `change_spend` goes from 3 to 72: 15.84M at 220000, four
session walls, one task's autonomous allowance (`repairs + 1` = 3
walls at the default `repairs: 2`) plus one session after a person's
answer. At the p90 rate that is about 1500 calls without a closed
task.

Alternative: keep 3 (660k weighted). Rejected: one 200-call session
(2.1M) would hold its change before the session wall or the continue
ever acted, and `coding-loop/FR-377/S2` already needs a `change_spend`
"that does not hold the change".
Alternative: tie it to `session_spend` (`change_spend` as a count of
session walls). Rejected: it changes the meaning of a key products
already set; the arithmetic is recorded here instead, and the config
doc names it.

### D5. A call's four counts reach `on_call`; output is counted as it grows

`Stream.call/1` returns `{key, usage}` with `usage` the call's input,
cache-creation, cache-read and output tokens; `on_call` receives it,
and the context is the first three. The key stays the message id with
the three input figures (`coding-loop/FR-376`). The CLI streams one
event per content block, and an event's `output_tokens` may grow from
one block to the next, so the counter keeps the output it counted per
key and adds the increase: a call weighs its input classes once and its
output at the largest figure its events reported. The `turn` event's
`weighted` comes from `Stream.figures/1`, whose output is the `result`
event's; the in-flight slot is the wall and may differ from it by the
output the CLI reports only at the end.

### D6. The progress line shows weighted tokens and the peak context

`coder turn ended: 2068400 weighted tokens, peak context 160002`: the
weighted figure says what the turn cost, the peak how near it came to
the context wall. The peak is the turn's `turn_peak`, not the
session's `peak`. A `turn` event without `weighted` (recorded before
this change) is weighed at the default weights: `Progress` has no
config, and the defaults are the price shares.

### Reuse record

- `coding-loop/FR-060` (`pace-the-loop-to-a-weekly-budget-and-tune-it-live`,
  approved, not built): its `budget: [weights:]` setting and defaults
  are adopted as they are, so the ledger and the walls read one set of
  weights. Its ledger is not built here.
- `Lagrange.Loop.Agent.Stream.calls/1` and `figures/1` already carry the
  four counts per call; adopted, `call/1` widened to them.
- `Lagrange.Loop.Spend` (the change breaker): adopted, its sum
  replaced.
- `Lagrange.Loop.Status` `per_session/2`: computes `tokens` and the
  cache-read share from the same events; not changed (proposal
  Non-Goals).
- `Lagrange.Loop.Agent.Transcript`: rebuilds stream events from usage
  for fixtures; adopted by the tests for the 200- and 400-call scripts.
- `Lagrange.Loop.Test.ScriptedAgent`: its `calls:` list takes integers
  (input tokens); widened to take a usage map per call.

Enforcement: the scenarios of the spec delta, graded by the tests
`contract.yaml` names; the defaults are read by `FR-285/S2`, `S3` and
`FR-282/S3`, `S4`, which run with no `session_spend` or `change_spend`
set.

## Risks / Trade-offs

- [The per-call rate is measured on short sessions only (censored)] →
  task 4.1 re-measures it on the server store once the wall no longer
  halts at 4.4M, and re-derives both defaults if p90 moves by more than
  a quarter.
- [A runaway that edits one line per call keeps continuing] → it is
  bounded by `repairs + 1` session walls per task run and by the change
  breaker across runs.
- [A spend halt that continues spends a fresh prompt and handoff] → the
  fresh session's context is smaller, so its calls cost less than the
  halted session's last ones.
- [Products that set `session_spend` or `change_spend` as raw-token
  multiples] → none does today (RESHER and Lagrange set neither); the
  config doc states the unit.

## Migration Plan

Events recorded before the change have no `weighted`; readers weigh
their four counts at the default weights, so no backfill. Rollback:
revert the change; the old readers ignore `weighted`.

## Open Questions

- Should `mix lagrange.loop status` show weighted tokens per closed task
  beside the raw sum? Deferred: it changes no wall, and its lines
  already split the four classes.
