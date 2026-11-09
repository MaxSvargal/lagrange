## Why

Loop `992c9dd5` on the dev server closed two tasks of
`converge-a-loop-host-in-one-command` (3.5, 3.6) and then parked seven runs
(6.1, 6.2, 7.1, 8.1, 9.1, 9.2, 10.1) with the ask "overflow: split the rest of
task N around what is done (the rest's estimate nil does not fit ~175000
tokens of a new session)". Nothing answers a split ask, so the seven runs
wait for good. `status` printed coder ramp-ups of 64144 to 670537 tokens
beside a budget of 220000, which reads as sessions that overflowed before
doing any work.

None of them overflowed. MEASURED 2026-11-09 from `mix lagrange.loop status`,
`mix lagrange.loop log 992c9dd5-cb8e-4089-98ff-49f8003dce85` and the eight
session transcripts under dev1's `~/.claude/projects/-home-dev1-loops--loop-worktrees-lagrange-992c9dd5/`:

| Task | Session | Calls | First call | Peak | Status "ramp-up" | Why the coder stopped (its note) |
|---|---|---|---|---|---|---|
| 6.1 | 0290dc02 | 7 | 29866 | 47520 | 294252 | waits for `keep-lanes-from-filling-the-disk` to land |
| 6.2 | 14955c09 | 4 | 29196 | 35350 | 133511 | waits for 6.1 and that change's 2.1 |
| 7.1 | 67484a2d | 5 | 29080 | 40428 | 181445 | waits for `drive-a-loop-from-a-chat-within-limits` to land |
| 8.1 | bd962542 | 13 | 29098 | 49735 | 577897 | its other half needs a VM with its own kernel; no `/dev/kvm` |
| 9.1 | aa4795b4 | 6 | 29617 | 34760 | 194341 | attended `{person: machine}` |
| 9.2 | f06f6a3f | 2 | 29559 | 34569 | 64144 | attended, after 9.1 |
| 10.1 | f18cc547 | 18 | 29231 | 45588 | 670537 | the final gate, with other tasks still open |

All figures are tokens. The soft share was 176000 and the budget 220000.

- **No session came near its budget.** The largest context any call held
  was 49735, 28% of the soft share. The stable-point message, which the
  runner writes only when a call reaches the soft share, never fired.
- **"Ramp-up" is a sum, not a size.** `Stream.before_first_edit/1` adds each
  call's whole context (input, cache-creation and cache-read) over the calls
  before the first `Edit` or `Write`. The transcripts give the same sums
  (294197 for 6.1, 64128 for 9.2). None of the seven edited through `Edit` or
  `Write`; 8.1 and 10.1 changed `tasks.md` from Bash. So each figure covers the
  whole turn: 2 to 18 re-reads of a context of 29000 to 50000, 84% to 95% of it
  from the cache. The budget is checked against each call's context
  (`coding-loop/FR-052`), never against this sum. Status prints the sum beside
  the budget, and the loop's own design compared a 98000-token "ramp-up" with
  the budget in the same way.
- **The coder stopped, then said `partial`.** Every note set `partial: true`
  and none set `blocked` or `rest_tokens`. Only the stable-point message asks
  for `rest_tokens`, and none of these coders got it. They marked the note
  partial because the role prompt's only stop line says "end the turn with a
  partial closing note" and the apply-change skill says to pause on a blocker.
  Then `Runner.overflow/3` read every partial note as a `soft` overflow, and
  `overflowed/7` turned the missing estimate into `split`.
- **What `main` fixes since.** The sessions ran on 2026-11-08 from 03:29 to
  04:24 UTC. `coding-loop/FR-234` (the `blocked` field) landed at 04:46 UTC and
  `coding-loop/FR-235` (skip tasks a loop cannot do) at 05:32 UTC. On today's
  `main`, `Tasks.pick/2` skips 6.1, 7.1, 9.1 and 9.2 and still runs 6.2, 8.1
  and 10.1. A coder there that stops short without setting `blocked` gets the
  same false overflow and the same split ask that waits forever.
- **Output tokens are under-counted.** The stream's per-call `assistant`
  events carry a partial output count. The loop recorded 55 output tokens for
  6.1, against 2516 in the transcript. The repository's recording
  `test/fixtures/loop/streams/usage_peak.jsonl` shows 51 per call against 316
  in its `result` event.

What a session starts with. The first call of session f06f6a3f (9.2) holds
29559 tokens. The parts below are character shares of that request, scaled
to the measured total (0.363 tokens per character):

| Part | Characters | Tokens (est.) |
|---|---|---|
| 14 tool schemas | 29949 | 10880 |
| of which tools no coder of the eight called (Agent, Workflow, ScheduleWakeup, ReportFindings, ListAgents, advisor) | 18796 | 6830 |
| `openspec-apply-change` skill body, inlined by the prompt's invocation | 13699 | 4970 |
| skill listing (23 skills) | 10334 | 3750 |
| CLI system prompt with the loop's appended one | 7883 | 2860 |
| loop prompt: role fields and handoff | 4967 | 1800 |
| project `CLAUDE.md` | 4456 | 1620 |
| deferred tool names and tool additions | 2685 | 980 |
| user context (email, git status) and attribution | 2190 | 800 |
| MCP server instructions (claude.ai Docs connector) | 2051 | 750 |
| agent listing | 1641 | 600 |
| environment block | 1548 | 560 |
| Total | 81403 | 29559 |

No session loaded a `docs/agents/` file or a skill beyond the invoked one;
the only larger session (a27ecfa0, which closed 3.5 and 3.6) also invoked
`lagrange-lane-protocol`. Tool output and the model's own turns added 5000
to 20600 tokens before the note. In six of the seven, the largest single result was a `grep` or `awk`
over the change's 39459-byte `tasks.md` (up to 24985 characters). The session
that closed 3.5 held 51049 tokens at its first edit, against a status ramp-up
of 482819. The seven stopped turns cost $2.49 and 1594 s.

## What Changes

- **A partial note below the soft share is a stop, not an overflow
  (`coding-loop/FR-242`).** The runner counts a partial note as a `soft`
  overflow only when a call of the turn reached the soft share. Below it, the
  task parks through the blocked path of `coding-loop/FR-234`, and the ask
  gives the note's own reason: `blocked`, else `not_done`, else `next`. The
  runner records a `stopped` event and no overflow.
- **An overflow with no estimate parks for a choice
  (`coding-loop/FR-243`).** A missing `rest_tokens` is unknown, not "does not
  fit". The outcome is `choose`, as `coding-loop/FR-053` says when neither
  default holds, never `split`.
- **Status counts the start apart from the re-reads, and output from the
  result (`coding-loop/FR-244`).** Each turn records its first call's context.
  `status` shows it next to peak and budget, and prints the ramp-up as tokens
  re-read. A turn's output tokens come from the `result` event.
- **A recorded server turn replays on any machine
  (`coding-loop/FR-242/S3`).** `test/fixtures/loop/turns/stopped-short-6.2.jsonl`
  holds session 14955c09's four calls (usage and tool names only) and a
  neutral partial note. Through `Lagrange.Loop.ReplayCli` and the real
  `Agent.Cli` it gives the server's ask on `main` in about 3 s, so the
  defect is now red on the Mac.
- **One command records a turn (`coding-loop/FR-245`).**
  `ssh HOST cat TRANSCRIPT | mix lagrange.loop record_turn - NAME` writes
  the same reduced fixture from any transcript, refusing one that would
  hold a credential-shaped string or an address.
- **Accounting changes land after a real turn (`coding-loop/FR-246`).**
  `mix lagrange.loop rehearse CHANGE` runs one attended turn with the
  cheapest model on a scratch fixture change and writes its status lines to
  the change. A `precommit` step fails a diff to the runner, prompt, status
  or agent code without a rehearsal of the tree being committed.

## Non-Goals

- Cutting the start context. It is 13% of the budget and causes none of the
  waits. Dropping the six unused tool schemas, the skill listing, the MCP
  instructions and the agent listing would save about 11900 tokens per call,
  about 656000 cache-read tokens over the seven turns' 55 calls. That is a
  cost change and gets a change of its own.
- Resuming a parked run on its own once its blocker lands. The person or the
  orchestrator still answers the ask, or a new loop of the change starts.
- Skipping a task whose earlier task in the same change was skipped (6.2
  after 6.1). Under `coding-loop/FR-242` it parks with its real reason.
- Counting an edit made through Bash as the first edit. The ramp-up is now
  labelled as tokens re-read, so the label no longer misleads.

## Risks and decided questions

- Assumed (clarification budget): a stop parks rather than entering the
  repair ladder. The coder states that it cannot go on, and a repair prompt
  would ask it to fix findings that do not exist.
- Risk: a coder marks a note partial below the soft share while it is only
  tired of the task. It parks with its `not_done` as the ask. The cost is one
  answer, against a split ask that waits forever today.
- `keep-loop-agents-silent-until-the-handoff` (approved) reshapes the note
  into a handoff record with a `partial` status. These rules read its
  `partial` status the same way.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-242`, `coding-loop/FR-243`,
  `coding-loop/FR-244`, `coding-loop/FR-245` and `coding-loop/FR-246`.

## Impact

- `packages/lagrange_loop`: `Runner` (`judge/8`, `overflow/3`,
  `overflowed/7`, `record_turn`), `Agent.Stream` (`figures/1`), `Status`
  (session line), `Mix.Tasks.Lagrange.Loop` (`record_turn`, `rehearse`).
- `ops`: `Ops.Gates` gains the `loop.rehearsal` step.
- Every later change to `runner.ex`, `prompt.ex`, `status.ex` or `agent/`
  of `lagrange_loop` needs one rehearsal turn before it commits.
- The seven parked runs of loop `992c9dd5` keep their asks. Once this lands,
  the orchestrator answers them or starts a new loop of the change.
