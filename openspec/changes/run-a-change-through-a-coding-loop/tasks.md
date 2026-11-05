## 1. Package

- [ ] 1.1 Create `packages/lagrange_loop` (`only: [:dev, :test]`) with its own repo and migration for the per-machine database, keyed by repository root and change, and the `loop:` section as `Lagrange.Loop.Config` under `extensions:`; verify `mix gatehouse.run precommit` with `MIX_ENV=test` loads the section, and `mix lagrange.loop status` in two fixture repositories lists only each one's runs.
- [ ] 1.2 Add the worktree and branch per change from `--base` or the resolved base, prepared as `testing/FR-1003`, committing each passing task; verify `coding-loop/FR-001/S1`, `S2` and `S3`.
- [ ] 1.3 Extract one public task parser in `gatehouse_openspec` from the private one in `status.ex` and the regexes in `mutation_recorder.ex` and `pending_graders.ex` (which also reads `[~]`), and add the task picker over it; verify `coding-loop/FR-002/S1`; oracle: the three callers' tests pass unchanged.
- [ ] 1.4 Write `coding-loop/FR-002/S2` and `S3` first with a scripted CLI that records its prompt, then build the coder's first prompt from the skill `loop: [skills: [code:]]` names (default `openspec-apply-change`) with the change and task number, followed by the handoff, and fall back to the built-in text with a run event when `.claude/skills/<name>/SKILL.md` is absent; verify S2 and S3, and that `coding-loop/FR-033/S4` still passes; oracle: putting the skill invocation in the system prompt instead of the first prompt fails `FR-033/S4`'s identical prefix, and checking the setting instead of the file fails S3.

## 2. Grading

- [ ] 2.1 Add the gate check running `mix gatehouse.run GATE --base BASE --json` with `GATEHOUSE_ACTOR=agent` and carrying only file, line, message and the step's fix; verify `coding-loop/FR-003/S1` and `S2`; oracle: a check that reads `fix` from each finding carries none in S1.
- [ ] 2.2 Resume the coder's session on repair up to `repairs` (default 2), then restart once on `models: [fallback:]` as a second coder step with the same prompt prefix and tools and a failure summary, chosen by the gate check's `send_back:`, and park when the restart fails; verify `coding-loop/FR-004/S1`, `S2` and `S3`; oracle: with `resumes_role_session` off, S1 sees two sessions, and resuming the coder's session for the restart puts the earlier turns in S3's prompt.
- [ ] 2.3 Start each task in a new session whose first prompt is the loop-built handoff (change files, branch log since the base, task list, the start check's findings, the previous closing note), run the task's check before its first turn, read the closing note from the session's final JSON (`:json_schema`), keep one system prompt and tool set per role, and keep a parked task's diff under `refs/loop/<run>/<task>` with the tree reset to the tip; verify `coding-loop/FR-033/S1` to `S4`; oracle: building the handoff from the previous transcript instead of git fails S1's log check, and moving on without the reset puts 2.1's diff in S3's 2.2 tree.

## 3. People

- [ ] 3.1 Park a task on a change request with an ask naming its file, and add `mix lagrange.loop answer`; verify `coding-loop/FR-005/S1` and `S2`.
- [ ] 3.2 Name each loop's outcome, map it to an exit code, and add `mix lagrange.loop log`; verify `coding-loop/FR-006/S1`.

## 4. Tier

- [ ] 4.1 Add `:setting_sources` to `:delegated_cli` (default `""`), run the coder through it in the worktree with `project`, and refuse any other tier at start; verify `coding-loop/FR-007/S1` and `S2`.

## 5. Start

- [ ] 5.1 Add the checks before the first turn, ported from `pawl`'s preflight, with the base graded by `finish_gate` in a scratch worktree; verify `coding-loop/FR-021/S1` and `S2`; oracle: printing the variable's value fails S1, and grading the base with the diff-scoped `gate` passes S2's red base.
- [ ] 5.2 Read the coder's and the fallback's model and effort from the product's settings, refuse an override, and record each turn's usage (input, cache-read and output tokens, `total_cost_usd`, wall time, tool calls) as a run event; verify `coding-loop/FR-022/S1` and `S2`.
- [ ] 5.3 Show per change tokens, cost and wall time per closed task in `status`, and over the last 20 closed tasks the first-pass rate, repair rounds and restarts run and converged, naming the "restart rarely pays" rule under 20%; verify `coding-loop/FR-034/S1` and `S2`; oracle: dividing by all tasks instead of closed ones changes S1's figure, and counting restarts that ran instead of those that converged never trips S2.

## 6. Gates

- [ ] 6.1 Run `mix precommit` and `openspec validate run-a-change-through-a-coding-loop --strict`.
