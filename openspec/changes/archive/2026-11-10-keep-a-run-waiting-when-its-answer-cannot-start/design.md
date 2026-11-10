## Context

`Agent.Cli.turn/2` starts `sh -c 'exec "$0" "$@"'` with the bare name
`claude` (or `--agent-cli`). The shell resolves it from the caller's
`PATH`; when it is missing the shell exits 127 with no stream, and the
turn returns `{:agent_exit, 127, "[]"}`. `Rehearsal` checks the CLI
with `--version` first; the runner and `answer` do not.

`Runner.answer/4` switches to the run's branch, finds the run's task
(`let-a-person-answer-a-blocked-finish-task`; a miss leaves the run
waiting), restores the kept diff
(and for a rewrite commits the revert of the stable parts), moves the
run to running, records `answered`, then calls `attempt/4`. On
`{:error, _}` `attempt/4` records `harness_fault` and moves the run to
failed. Only a waiting run takes an answer.

## Decisions

### D1. Resolve the program in `Agent.Cli`, before the prompt file

`Agent.Cli.turn/2` resolves the first program of its command (the CLI,
or `sudo` for a turn run as another user) with
`System.find_executable/1`, starts the resolved path, and returns
`{:error, Agent.Cli.missing(name)}` when it finds none: a text, like
`not_signed_in/0`, so the log, `status` and `answer` show it as it is.
Every caller (runner, plan run, reviewer, accounts, rehearsal) gets
the check through the one adapter. A port start that fails is not used
as the signal: the shell turns it into 127, which an agent can also
return.

Alternative: a configured absolute path in the package's Config. Not
taken; `--agent-cli` already names one per command, and the error tells
the person to use it.

### D2. Park the answer's first turn back on a harness fault

`answer/4` records the branch head before it restores anything and
hands it to `attempt/4` as `answer_head`. When the first turn of that
attempt faults, the runner resets the worktree hard to that head,
cleans it, moves the run back to waiting (`:park`, a transition from
running) with its old ask, ref and session, records `harness_fault`
with the answer and `delivered: false`, and `answer/4` returns `{:error,
text}`. After a turn returns, the key is dropped, so a later fault ends
the run as before.

Alternative: check the agent before `answer/4` touches anything. Not
taken: it catches only a missing CLI, not a sign-in or another fault of
the first turn.

## Reuse record

- `System.find_executable/1`, as `Preflight` and `Rehearsal` use it.
- `TaskRun`'s `:park` action, already used by the runner's `park/5`.
- `Git.run!/2` for the reset, as `Worktree.keep/2` resets and cleans.
- `Lagrange.Loop.Test.ScriptedAgent` and `Lagrange.Loop.Case.run_loop`
  for the parked run; `cli_tier_test.exs` for the adapter.

## Risks / Trade-offs

- [The reset drops worktree files the answer path did not write] ->
  a waiting run's worktree is clean after `Worktree.keep/2`, and the
  kept diff stays under its ref.
- [A turn as another user still resolves the CLI in that user's
  environment] -> named in the proposal's Non-Goals.

## Enforcement

`coding-loop/FR-250` in
`packages/lagrange_loop/test/lagrange/loop/cli_tier_test.exs` and
`packages/lagrange_loop/test/lagrange/loop/answer_fault_test.exs`.
