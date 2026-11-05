## 1. Package

- [x] 1.1 Create `packages/lagrange_loop` (`only: [:dev, :test]`) with its own repo and migration for the per-machine database, keyed by repository root and change, and the `loop:` section as `Lagrange.Loop.Config` under `extensions:`; verify `mix gatehouse.run precommit` with `MIX_ENV=test` loads the section, and `mix lagrange.loop status` in two fixture repositories lists only each one's runs.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/status.ex -- read every loop instead of the `:in_repo` read
  Caught-by: packages/lagrange_loop/test/lagrange/loop/status_test.exs:19 -- "status in each of two repositories lists only its own runs"
- [x] 1.2 Add the worktree and branch per change from `--base` or the resolved base, prepared as `testing/FR-1003`, committing each passing task; verify `coding-loop/FR-001/S1`, `S2` and `S3`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/worktree.ex -- cut the worktree branch from `HEAD` instead of `from`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/worktree_test.exs:51 -- "with no --base the branch is cut from and graded against the configured base"
- [x] 1.3 Extract one public task parser in `gatehouse_openspec` from the private one in `status.ex` and the regexes in `mutation_recorder.ex` and `pending_graders.ex` (which also reads `[~]`), and add the task picker over it; verify `coding-loop/FR-002/S1`; oracle: the three callers' tests pass unchanged.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/tasks.ex -- give every task an empty marker map
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_picker_test.exs:9 -- "a waiting task is skipped and the next open task runs"
- [x] 1.4 Write `coding-loop/FR-002/S2` and `S3` first with a scripted CLI that records its prompt, then build the coder's first prompt from the skill `loop: [skills: [code:]]` names (default `openspec-apply-change`) with the change and task number, followed by the handoff, and fall back to the built-in text with a run event when `.claude/skills/<name>/SKILL.md` is absent; state in the fixed text that the runner commits each task and that a git command names the worktree with one `-C` and its absolute path; verify S2, S3 and S4, and that `coding-loop/FR-033/S4` still passes; oracle: putting the skill invocation in the system prompt instead of the first prompt fails `FR-033/S4`'s identical prefix, and checking the setting instead of the file fails S3.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- check the `skills: [code:]` setting instead of `SKILL.md` on disk
  Caught-by: packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs:40 -- "with no skill the prompt holds the built-in task text and log shows the fallback"

## 2. Grading

- [x] 2.1 Add the gate check running `mix gatehouse.run GATE --base BASE --json` with `GATEHOUSE_ACTOR=agent` and carrying only file, line, message and the step's fix; verify `coding-loop/FR-003/S1` and `S2`; oracle: a check that reads `fix` from each finding carries none in S1.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- carry no `fix` from the failing step
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_check_test.exs:36 -- "a failing step reaches the repair as file, line, message and fix, never as the gate's command"
- [x] 2.2 Resume the coder's session on repair up to `repairs` (default 2), then restart once on `models: [fallback:]` as a second coder step with the same prompt prefix and tools and a failure summary, chosen by the gate check's `send_back:`, and park when the restart fails; verify `coding-loop/FR-004/S1`, `S2` and `S3`; oracle: with `resumes_role_session` off, S1 sees two sessions, and resuming the coder's session for the restart puts the earlier turns in S3's prompt.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- resume no session on a repair
  Caught-by: packages/lagrange_loop/test/lagrange/loop/repair_test.exs:10 -- "a repair runs in the coder's session"
- [x] 2.3 Start each session with the loop-built handoff (change files, branch log since the base, task list, the start check's findings, the last closing note), reuse the previous task's passing check when the tree hash is unchanged, read each task's closing note from the turn's final JSON (`:json_schema`), commit and tick at each task boundary before the next prompt, keep one system prompt and tool set per role with fixed prompt text first, never summarise or compact, and keep a parked task's diff under `refs/loop/<run>/<task>` with the tree reset to the tip; verify `coding-loop/FR-033/S1` to `S6`; oracle: building the handoff from the previous transcript instead of git fails S1's log check, moving on without the reset puts 2.1's diff in S3's 2.2 tree, and sending 1.2's prompt before the commit fails S5.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/handoff.ex -- replace the branch log with `(no commit yet)`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/handoff_test.exs:15 -- "the next session starts in the same worktree from the branch log and the last note"
- [x] 2.4 Write `coding-loop/FR-051/S1` to `S5` first with a scripted CLI that records its session ids, then form batches in run order from the write sets (backticked paths, the contract's test files and apps for the task's scenario ids), the model entry, the line and `batch_tasks` (default 6), pass the batch's session as `resume_session_id:` to each task run's coder step, and switch a line's worktree branch at a task boundary with a prompt naming the change, branch and differing files; verify S1 to S5; oracle: grouping by change instead of write set puts S2's 1.2 in 1.1's session, and reordering tasks to grow a batch moves a later task ahead of an earlier one.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/batch.ex -- let a task whose write set does not overlap join the batch
  Caught-by: packages/lagrange_loop/test/lagrange/loop/batch_test.exs:33 -- "a task on another app and path starts a new session"
- [ ] 2.5 Write `coding-loop/FR-052/S1` to `S3` first, then read each model call's usage from the stream, keep the session's peak context, refuse at config load a `session_tokens` (default 220000) above the model's window less its output reserve, rotate at a task boundary by the peak plus the next task's `{tokens: N}` estimate, and state the budget and what is left in every prompt; verify S1 to S3; oracle: summing billed tokens over the session instead of the peak per call rotates `FR-051/S1`'s batch after its first task, and reading the estimate from the task text instead of the `{tokens: N}` marker misses S1's 50000.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- rotate by the session's mean task size instead of the `{tokens: N}` estimate
  Caught-by: packages/lagrange_loop/test/lagrange/loop/session_budget_test.exs:8 -- "a task whose estimate does not fit under the peak starts a new session"
  Blocked: closes with 2.7, which needs an attended, signed-in `claude -p` recording.
- [ ] 2.6 Write `coding-loop/FR-053/S1` to `S6` first with a scripted CLI that reports rising usage and a compaction event, then add `soft_share` (default 0.8) and the loop's `PostToolUse` hook delivering the stable-point message, the `partial` closing note in the schema, the hard stop at `session_tokens`, the kept diff under the run's ref, the stable-part subtask commit, the `continue`, `split` and `rewrite` outcomes with their defaults and reasons, and the outcome counts per task kind in `status`; verify S1 to S6; oracle: deleting the ref after a `continue` loses S5's diff on a later `rewrite`, and choosing `rewrite` by default when the kept check fails broadly fails S4's reason check.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- never choose `continue` when the rest fits
  Caught-by: packages/lagrange_loop/test/lagrange/loop/soft_limit_test.exs:52 -- "a rest that fits continues in a new session on the kept diff"
  Blocked: closes with 2.7, which needs an attended, signed-in `claude -p` recording; `rewrite` is an answer `rewrite: REASON` to an overflow's park.
- [ ] 2.7 Before 2.5 and 2.6 close, record with the real agent CLI (`claude -p --output-format stream-json`, attended, on the pinned coder model) two short sessions in a fixture product: one of three model calls whose per-call usage peaks at the second, and one per hook channel where the loop's `PostToolUse` hook returns a marker token through `additionalContext` or through `decision: "block"` with `reason` and the prompt asks the model to name any token it was given; save them under `test/fixtures/loop/streams/` with the CLI version; write `coding-loop/FR-052/S4` and `coding-loop/FR-053/S7` over them, set the hook's channel to the one whose recording shows the token, and record the outcome as a decision in `design.md`; verify S4 and S7, and that `coding-loop/FR-052/S1` and `coding-loop/FR-053/S1` still pass; oracle: reading the peak from the `result` event's usage fails S4, and keeping `additionalContext` when only the `block_reason` recording names the token fails S7.
  Blocked: needs an attended, signed-in `claude -p` session on the pinned coder model.
- [ ] 2.8 Re-measure the fresh-session ramp-up the design cites (rules bytes read, tokens before the first edit tool call, minutes before the first edit) over the 21-lane run's transcripts of 2026-11-05, or over the first ten sessions of 2.7's fixture product when those transcripts are gone, and add an entry under a "From the coding loop design" heading in `docs/agents/measurements.md` marked `MEASURED <date>`, naming the transcripts, the counting rule and the figures; change the design's figures to the measured ones when they differ; verify the entry exists and that `mix gatehouse.run precommit` passes; oracle: counting up to the first tool call instead of the first edit tool call shows a ramp-up of under a minute, which the entry must not report.
  Blocked: not measured in this lane (time); the 21-lane transcripts were not opened and 2.7's fixture does not exist yet.

## 3. People

- [x] 3.1 Park a task on a change request with an ask naming its file, and add `mix lagrange.loop answer`; verify `coding-loop/FR-005/S1` and `S2`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- never park on a new change request
  Caught-by: packages/lagrange_loop/test/lagrange/loop/change_request_test.exs:23 -- "a change request parks its task and the next task runs"
- [x] 3.2 Name each loop's outcome, map it to an exit code, and add `mix lagrange.loop log`; verify `coding-loop/FR-006/S1`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- rank `converged` above `waiting` in the loop's outcome
  Caught-by: packages/lagrange_loop/test/lagrange/loop/outcome_test.exs:9 -- "one converged and one waiting task end the loop waiting on a person"

## 4. Tier

- [ ] 4.1 Add `:setting_sources` to `:delegated_cli` (default `""`), run the coder through it in the worktree with `project`, set `GATEHOUSE_ACTOR=agent` and `GATEHOUSE_LOOP` in every agent session and `GATEHOUSE_LOOP` on every runner commit, and refuse any other tier at start; write `coding-loop/FR-007/S3` first against a product fixture whose commits start the background gate; verify S1, S2 and S3; oracle: setting `GATEHOUSE_LOOP` only on the runner's commits starts a background gate for S3's coder commit.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/git.ex -- drop `GATEHOUSE_LOOP` from the runner's commit environment
  Caught-by: packages/lagrange_loop/test/lagrange/loop/cli_tier_test.exs:85 -- "neither the coder's nor the runner's commit starts the background gate"
  Blocked: `coding-loop/FR-007/S1` needs a signed-in agent CLI; its test is tagged `:integration_cli`.

## 5. Start

- [x] 5.1 Add the checks before the first turn, ported from `pawl`'s preflight, with the base graded by `finish_gate` in a scratch worktree; verify `coding-loop/FR-021/S1` and `S2`; oracle: printing the variable's value fails S1, and grading the base with the diff-scoped `gate` passes S2's red base.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/preflight.ex -- name the forbidden variable with its value
  Caught-by: packages/lagrange_loop/test/lagrange/loop/preflight_test.exs:14 -- "a forbidden variable is named, never its value, and no coder turn runs"
- [x] 5.2 Read each role's model and effort from the product's settings, one entry or one per blast radius (`coder:`, `planner:` defaulting to `coder:`, `reviewer:` defaulting to `fallback:`, `fallback:`), refuse an override and a reviewer or fallback on the coder's model, or a reviewer on the planner's, for any radius, and record each turn's role, radius and usage (input, cache-creation, cache-read and output tokens, peak context, `total_cost_usd`, wall time, tool calls) as a run event; verify `coding-loop/FR-022/S1` to `S4`; oracle: checking the independence rule on the default entries only passes S4's per-radius clash.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/config.ex -- check model independence for the `contained` radius only
  Caught-by: packages/lagrange_loop/test/lagrange/loop/models_test.exs:66 -- "a reviewer on the coder's model for one radius refuses the start"
- [x] 5.3 Show per change tokens, cost and wall time per closed task in `status`, per session the ramp-up before the first edit tool call, the cache-read share, tokens per closed task, peak and budget, and over the last 20 closed tasks the first-pass rate, repair rounds, restarts run and converged, one-task against multi-task sessions and the figures per tier, naming the "restart rarely pays" and "batching does not pay" rules; verify `coding-loop/FR-034/S1` to `S5`; oracle: dividing by all tasks instead of closed ones changes S1's figure, counting restarts that ran instead of those that converged never trips S2, and counting ramp-up up to the first tool call instead of the first edit shows S3's two runs equal.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/status.ex -- count every recent closed task as a converged restart
  Caught-by: packages/lagrange_loop/test/lagrange/loop/status_metrics_test.exs:31 -- "one of ten restarts converged names the restart rule"

## 6. Gates

- [x] 6.1 Run `mix precommit` and `openspec validate run-a-change-through-a-coding-loop --strict`.
