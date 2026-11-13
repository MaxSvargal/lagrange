## Context

See proposal.md - Why. Code as of `ada9cea07`:

- `Runner.turn/2` (`runner.ex:1159-1179`) builds an `on_call` callback
  that adds each event's context to a counter and returns `:halt` when
  the counter reaches `session_spend * session_tokens`
  (`runner.ex:1169`) or one context reaches the budget.
- `Agent.Cli.collect/5` (`agent/cli.ex:148-172`) calls `on_call` for
  every stream line for which `Stream.call_context/1` answers, that is
  every `assistant` event (`agent/stream.ex:49-52`). The CLI emits one
  `assistant` event per content block, so one call with thinking, text
  and a tool use is counted three times.
- After the turn, `Stream.calls/1` (`agent/stream.ex:16-45`) folds the
  events by message id, and `runner.ex:1120-1122` stores that deduped
  sum as `session.spent`.
- `overflow/4` (`runner.ex:1379-1386`) names any halted turn `hard`.
  `overflowed/7` (`runner.ex:1557-1650`) checks `over_total/2`
  (`runner.ex:1730-1738`) against `session.spent`, which is below the
  cap, so the halt is not `blocked`. A halted turn writes no closing
  note, so `rest` is nil and the outcome is `choose` with "no estimate
  of the rest" (`runner.ex:1579-1580`).

## Measurements

MEASURED 2026-11-13 on the loop host, read-only, RESHER loop store rows
(lagrange pinned at `eebbcd6da`, whose counter is the same code):

- Last halted turn, change 08 task 1.3, session `a6a6d459`: 41 tool
  calls, peak 80902, cache read 1983128, cache creation 69972, input 70:
  a deduped sum of 2053170 tokens against a cap of 20 x 220000 =
  4400000. The context budget was never reached, so the halt was the
  cap's, counted more than twice per call.
- The three latest overflow events (tasks 1.2, 1.3, 2.4) read kind
  `hard`, size 80196 to 91132, outcome `choose`, reason "no estimate of
  the rest", note null.
- `openspec/changes/08-add-notifications-and-integration-framework/tasks.md`
  has 52 tasks and no `{tokens: N}` estimate. The `estimate none` that
  `status` prints is that task estimate (`status.ex:582`); the outcome
  never reads it.

## Decisions

### D1. Count by message id while the stream runs

The counter keeps the set of message ids it has counted and adds a
call's context only for a new id, the rule `Stream.calls/1` applies
after the turn. Alternative: count only the last event of a message.
Rejected: the stream does not mark a message's last event, and the
halt must fire at the first event of the call that crosses the cap.

### D2. The halt says which wall it hit

`on_call` writes which condition halted (`:budget` or `:total`) where
`judge` reads it, and `overflow/4` names the kind `total` for the cap.
`over_total/2` then decides from that kind, not from a second sum, so
the two can no longer disagree.

### D3. One continue for a note-less halt at the budget

For kind `hard` with no note, the outcome is `continue` when the kept
tree's blocking findings are at most `repairs` and the task has not
continued in this run, else `choose`. It reuses the existing `continue`
branch: restore the kept ref, a fresh session, the handoff. Alternative:
`split` by default. Rejected: a split needs a planner turn and an
approval, while a fresh session from the kept tree costs one prompt.
Alternative: require a `{tokens: N}` estimate at approval. Not adopted
here: the outcome reads the note's rest estimate, and a task estimate
says nothing about the rest of a half-done task.

### Reuse record

- `Lagrange.Loop.Agent.Stream.calls/1`: the dedup rule by message id;
  adopted as the rule, the streaming counter applies it per event.
- `Runner.overflowed/7`'s `continue` branch: adopted unchanged for D3.
- `Runner.over_total/2`: kept, reads the halt kind of D2.

### Enforcement

The scenarios of `coding-loop/FR-376` and `FR-377` in the contract, run
by `mix precommit`; `session_spend_test.exs` gains a fake agent that
emits several events per call, which the current fixture does not.

## Risks / Trade-offs

- [Turns run up to twice as long before the cap] → that is the cap as
  `coding-loop/FR-285` states it; `change_spend` of `coding-loop/FR-282`
  still holds a change that spends without closing.
- [One continue may repeat a halt] → the second halt parks `choose`,
  so a task costs at most two sessions before a person sees it.
