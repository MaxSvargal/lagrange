## Context

See proposal.md - Why. Code as of `cdc231d82`:

- `Stream.calls/1` folds `assistant` events by message id and keeps the
  last usage per id; `Stream.call/1` gives `on_call` the message id,
  and the runner's `on_call` adds a context only for an id it has not
  seen (`runner.ex`, `turn/2`).
- `Runner.overflowed/7` continues a `hard` halt with no note only when
  `kept_ok` (passing check, or findings at most `repairs`) and
  `continues == 0`; else it parks `choose`.
- Lagrange's `.gatehouse.exs` `loop:` section holds only `finish:`, so
  its loop runs at the default `session_tokens: 220_000`.

## Measurements

MEASURED 2026-11-14 on the loop host (RESHER loop store, Claude Code
2.1.317):

- 58 coder turns in 3 days halted at the context budget with outcome
  `choose` and reason "no estimate of the rest".
- A probe turn streamed message id `msg_011Ch2u8` with usage input 2,
  cache creation 12545, cache read 11382 (two `tool_use` blocks), then
  user tool results, then the same id with input 2, cache creation 234,
  cache read 23927. The second call's cache read is the first call's
  read plus its creation: two calls, one id.
- Halted turns' recorded sizes read 70k to 136k while `on_call` halted
  at a context of at least 220000. Not verified here: the overflow
  event's `size` is the session's peak less the task's start peak, so
  a resumed session also reads low.

## Goals / Non-Goals

**Goals:** count every model call once and only once; let a task that
progresses go on without a person.

**Non-Goals:** see proposal.md.

## Decisions

### D1. A call's key is its message id with its three input figures

`Stream.call/1` returns `{{id, input, cache_creation, cache_read},
context}`, and `Stream.calls/1` folds by the same key. The content-block
events of one call carry one usage (the recorded `usage_peak` stream
shows it), and a later call of the same turn re-reads the earlier one,
so its figures differ. `on_call` keeps its set of seen keys unchanged.
Alternative: a call is a run of consecutive `assistant` events of one
id, and a new call starts after any other event. Rejected: the CLI
streams `system` events (`task_summary`, `thinking_tokens`) and may
start a tool between the blocks of one call, which would split it and
double its spend; `Transcript.fixture/2` rebuilds consecutive events of
one id for distinct calls, which a run rule would merge; and the rule
needs state the CLI adapter would carry per event.

### D2. Progress is measured from the halted session's start

The attempt carries `from_tree`: the tree when the task started (or an
answer resumed it), replaced by the kept tree each continue restores.
A note-less `hard` halt continues when the kept tree differs from it
and `continues < repairs`. Alternative: compare with the task's start
tree. Rejected: a second session that moved no line would still read as
progress and spend one more full session before the ask.

### D3. Blocking findings do not decide the continue

A task halted half done fails its check almost always; the findings
are handed to the fresh session in the handoff. `repairs` bounds the
continues, so a task costs at most `repairs + 1` sessions before a
person sees it.

### D4. `session_tokens: 400_000` for Lagrange's own loop

With the default model window 1_000_000 and `max_output` 64_000 the
config check allows up to 936_000; 400_000 with `soft_share: 0.8` puts
the stable point at 320_000, room for a task's reads and edits that
220_000 halted short of.

### Reuse record

- `Lagrange.Loop.Agent.Stream.call/1` and `calls/1`: kept, keyed anew.
- The runner's `on_call` seen set (`coding-loop/FR-376`): kept as is,
  it stores the new key.
- `Runner.overflowed/7`'s `continue` branch: kept unchanged; only its
  condition changes.
- `Lagrange.Loop.Worktree.snapshot_tree/1` and the check's `:tree`:
  the tree ids D2 compares.
- `Lagrange.Loop.Test.ScriptedAgent`: gains `id:` and passes
  `Stream.call/1`'s key, as `Agent.Cli` does.

### Enforcement

The scenarios of `coding-loop/FR-376` and `FR-377` in the contract, run
by `mix precommit`; the stream fixture `reused_message_id.jsonl`
reproduces the probe.

## Risks / Trade-offs

- [Two calls with one id and identical figures fold into one] → only a
  retry of the very same request does that; it is counted once.
- [More sessions per task before an ask] → bounded by `repairs` and by
  `change_spend` of `coding-loop/FR-282`.
- [A larger `session_tokens` raises the spend caps that scale with it]
  → the caps grow in proportion; that is the budget the owner set.
