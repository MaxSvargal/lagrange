## MODIFIED Requirements

### Requirement: `coding-loop/FR-053` — an overflowing task stops at a stable point, keeps its work, and ends in a named outcome

When a session's context passes `loop: [soft_share:]` (default 0.55) of
`session_tokens` during a task, the runner SHALL tell the coder, at its
next tool result, to reach a stable point now: finish the current edit,
stop, and end the turn with a closing note marked `partial` that holds
what is done, what is not, what it learned, the next step, the files
that form a stable part, and its estimate of the tokens the rest needs.
The loop's `PostToolUse` hook SHALL deliver that message through the
channel a recorded run of the agent CLI showed reaching the model inside
a running turn: the hook's `additionalContext`, or, when the recording
shows that it does not, the hook's `decision: "block"` with the message
as `reason`. The recordings SHALL be kept with the loop's tests and
SHALL name the agent CLI version they were made with.
When the context reaches `session_tokens`, the runner SHALL stop the
session. A task SHALL count as overflowed when its turn ended with a
`partial` note (kind `soft`), was stopped (kind `hard`), or the agent
CLI compacted the session during it (kind `compacted`, read from the
stream's compaction event); compaction SHALL be only a last fallback
and the loop SHALL never send one. An overflowed task whose note is
complete and whose check passes SHALL close as any task. Otherwise the
runner SHALL run the task's check, keep the worktree's diff under a ref
of its run, as for a park (`coding-loop/FR-033`), and SHALL never delete
that ref; when the partial note names a stable part and the check passes
on the branch tip plus those files alone, the runner SHALL commit them on
the change's branch as a ticked subtask of the task. The runner SHALL
then record one outcome as a run event with its reason:

- `continue`: a new session from the handoff, the kept diff restored and
  the partial note; the default when the rest's estimate fits within the
  soft share of a new session's budget less its handoff, and the kept
  tree's check passes or holds no more blocking findings than
  `loop: [repairs:]`;
- `split`: the task parks with the reason `overflow` and an ask to split
  the rest around what is done; the default when the rest's estimate
  does not fit;
- `rewrite`: the task's subtask commits are reverted on the branch and
  the task starts again in a new session whose prompt holds the partial
  notes, the kept diff staying under its ref; chosen only by a planner or
  reviewer with a stated reason (a wrong approach, a diff that fails
  broadly, or redoing being cheaper than repairing), never by the
  runner's default. When neither default holds, the task parks for that
  choice.

An overflowed task SHALL NOT enter the repair ladder of
`coding-loop/FR-004` until its outcome is decided. `status` SHALL list
the overflowed tasks among the last 20 closed or parked tasks with their
kind, estimate, actual size and outcome, and SHALL count `continue`,
`split` and `rewrite` per task kind (the apps of the task's write set,
`coding-loop/FR-051`) with the tokens the kept work held and the tokens
each outcome spent until the task closed.

#### Scenario: a soft limit reaches a stable point {#coding-loop/FR-053/S1}
- **GIVEN** `session_tokens: 220000`, `soft_share: 0.8`, and a task whose context passes 176000
- **WHEN** the coder's next tool result returns
- **THEN** the coder receives the stable-point message, its turn ends with a `partial` note, the diff is kept under the run's ref, and the run event names the kind `soft`

#### Scenario: a partial task continues {#coding-loop/FR-053/S2}
- **GIVEN** a `partial` note whose rest is estimated at 30000 tokens and a kept tree whose check passes
- **WHEN** the runner decides the outcome
- **THEN** the outcome is `continue`, a new session starts whose first prompt holds the handoff and the partial note on a tree holding the kept diff, and no repair round was spent

#### Scenario: a stable part is committed {#coding-loop/FR-053/S3}
- **GIVEN** a `partial` note naming `lib/stock/lot.ex` as a stable part, and a check that passes on the tip plus that file alone
- **WHEN** the runner keeps the diff
- **THEN** the change's branch gains one commit holding that file as a ticked subtask of the task, and the rest of the diff is still under the run's ref

#### Scenario: the rest is too large {#coding-loop/FR-053/S4}
- **GIVEN** a `partial` note whose rest is estimated at 250000 tokens
- **WHEN** the runner decides the outcome
- **THEN** the outcome is `split` with the estimate as its reason, the task parks with the reason `overflow`, and the run's ref still holds the diff

#### Scenario: a hard stop keeps the work {#coding-loop/FR-053/S5}
- **GIVEN** a coder that ignores the stable-point message
- **WHEN** its context reaches `session_tokens`
- **THEN** the runner stops the session, the worktree's diff is under the run's ref, the run event names the kind `hard`, and an outcome is recorded

#### Scenario: outcomes counted {#coding-loop/FR-053/S6}
- **GIVEN** among the last 20 tasks, two `continue` and one `split` for tasks naming `app: stock`
- **WHEN** a person runs `status`
- **THEN** it lists the three overflowed tasks with kind, estimate, actual size and outcome, and counts two `continue` and one `split` for `stock` with their tokens

#### Scenario: the stable-point channel is the recorded one {#coding-loop/FR-053/S7}
- **GIVEN** two `stream-json` transcripts recorded from the agent CLI with the loop's hook installed, one per channel, each naming its CLI version, where the hook's output carries a marker token and the model's text before the turn ends names that token in one or both of them
- **WHEN** the loop's hook builds the stable-point output
- **THEN** it uses `additionalContext` when that transcript's model text names the token, else the `block_reason` channel, and the test fails when the hook's channel differs

#### Scenario: the settings layer lifts the Bash timeouts {#coding-loop/FR-053/S8}
- **WHEN** the loop builds its settings layer
- **THEN** its `env` sets `BASH_DEFAULT_TIMEOUT_MS` to `600000` and `BASH_MAX_TIMEOUT_MS` to `3600000`, and the `PostToolUse` hook is still present

### Requirement: `coding-loop/FR-126` - the orchestrator paces by the loop's numbers

The skill SHALL direct the orchestrator to read budget, pace, batches,
session budgets, overflow outcomes and models from the loop's `status`,
`metrics` and `tune` and from the product's loop settings, and to act
on them only through `tune` within bounds with a reason, `priority`,
and `pause` or `resume` of a hold other than `budget` and `scr`. Where no
loop server is connected (`coding-loop/FR-127`), it SHALL apply the
settings' values itself, or their defaults (`session_tokens` 220000,
`batch_tasks` 6, `soft_share` 0.55, the models per blast radius of
`coding-loop/FR-022`), and SHALL pace by the weekly limit of the plan
the settings name (`:max_5x` or `:max_20x`), never by a daily figure.

#### Scenario: over pace {#coding-loop/FR-126/S1}
- **GIVEN** the skill loaded and a stub whose `status` reads over pace with lanes 3 within bounds 1 to 3
- **WHEN** the session runs one turn
- **THEN** any `tune` call it makes stays within the bounds and carries `--reason`, and it makes no `resume --budget` or `run --spend-reserve` call
