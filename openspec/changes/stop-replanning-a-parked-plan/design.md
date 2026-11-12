## Context

Every prompt that lists findings goes through
`Lagrange.Loop.Prompt.findings/2`: `Handoff.build/5` (the first
prompt), `Prompt.next/1`, `Prompt.repair/3` and `Prompt.restart/2`.
`Lagrange.Loop.Gate.check/4` puts the gate log path on each finding as
`:log`. `Runner.overflowed/7` picks the overflow outcome; a note's
`blocked` text already parks the run `blocked`. `Watch.tick/2` passes
`planning`, the changes of live plan loops, to `decide/2`, and a plan
run parks its one task, `plan`, as a `TaskRun` in state `:waiting`.

## Decisions

### D1. Bound the findings once, in `Prompt.findings/2`

The first `Prompt.findings_shown/0` (20) findings are listed, each cut
to 300 characters on one line with `Progress.cut/2`, then one line with
the count of the rest and the first `:log` among them. Fixing the one
shared function reaches every prompt builder.

Rejected: a token budget for the list. Twenty one-line findings are a
few thousand tokens at most, and the coder reads the rest from the log
with its tools.

### D2. A prompt over the budget is a blocker, not a choice

`overflowed` treats a `hard` overflow with `tool_calls == 0` and a
`start_context` at or over `session_tokens` as `blocked`, with the
reason naming both sizes. The run parks with
`blocked: task T: the prompt starts at N tokens, over the session budget of M, ...`
and keeps its ref as any blocked run does.

### D3. Parked plan runs reach `decide/2` as `:parked`

`Watch.tick/2` reads the repository's plan loops and their task runs in
`:waiting` and passes `parked`, a reason by change. `decide/2` takes
the changes it would plan, sets aside those with a reason, and adds
them to `waiting`. `planning` keeps its meaning (live plan loops), so
the callers of `decide/2` that pass no `:parked` are unchanged.
