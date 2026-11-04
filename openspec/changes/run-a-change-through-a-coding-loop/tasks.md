## 1. Engine

- [ ] 1.1 Add `on_bound: :park` to flows: a spent bound opens a gate with the last verdict, and deciding it resumes the step with a fresh bound; verify `engine/FR-561/S1` and `S2`; oracle: removing the declaration fails S1's run with `:verification_exhausted`.

## 2. Package

- [ ] 2.1 Create `packages/lagrange_loop` (`only: [:dev, :test]`) with its own repo and migration for the per-machine database, keyed by repository root and change, and the `loop:` section as `Lagrange.Loop.Config` under `extensions:`; verify `mix gatehouse.run precommit` with `MIX_ENV=test` loads the section, and `mix lagrange.loop status` in two fixture repositories lists only each one's runs.
- [ ] 2.2 Add the worktree and branch per change from `--base` or the resolved base, prepared as `testing/FR-1003`, committing each passing task; verify `coding-loop/FR-001/S1`, `S2` and `S3`.
- [ ] 2.3 Extract one public task parser in `gatehouse_openspec` from the private one in `status.ex` and the regexes in `mutation_recorder.ex` and `pending_graders.ex` (which also reads `[~]`), and add the task picker over it; verify `coding-loop/FR-002/S1`; oracle: the three callers' tests pass unchanged.

## 3. Grading

- [ ] 3.1 Add `--json` to `mix gatehouse.run` over `Gates.run/2`'s `on_result:`, and the gate check running `mix gatehouse.run GATE --base BASE --json` with `GATEHOUSE_ACTOR=agent` and carrying only file, line, message and the step's fix; verify `coding-loop/FR-003/S1` and `S2`; oracle: a check that reads `fix` from each finding carries none in S1.
- [ ] 3.2 Resume the coder's session on repair and park on a spent bound; verify `coding-loop/FR-004/S1` and `S2`; oracle: with `resumes_role_session` off, S1 sees two sessions.

## 4. People

- [ ] 4.1 Park a task on a change request with an ask naming its file, and add `mix lagrange.loop answer`; verify `coding-loop/FR-005/S1` and `S2`.
- [ ] 4.2 Name each loop's outcome, map it to an exit code, and add `mix lagrange.loop log`; verify `coding-loop/FR-006/S1`.

## 5. Tier

- [ ] 5.1 Add `:setting_sources` to `:delegated_cli` (default `""`), run the coder through it in the worktree with `project`, and refuse any other tier at start; verify `coding-loop/FR-007/S1` and `S2`.
- [ ] 5.2 Record the harness's usage-limit and rate-limit `result` events from a real run as fixtures, and classify them in `Cli.Events` as refused for `:quota` and `:rate_limit` with the reset time; verify `model-access/FR-066/S1` and `S2`; check on the recording whether the harness retries a usage limit past `no_output_deadline_ms/0`, and if it does, read the limit from the stream before the deadline; oracle: matching only `API Error: NNN`, as `result_refusal/1` does now, classifies S1 as a success.

## 6. Remote

- [ ] 6.1 Add `run --detach` and `stop`, with the stop taking effect between steps; verify `coding-loop/FR-008/S1` and `S2`; oracle: a stop that kills the process mid-turn leaves the run unresumable and fails S2.
- [ ] 6.2 Add `mix lagrange.loop mcp` over `Lagrange.Engine.Mcp`, its tools calling the same functions as the commands; verify `coding-loop/FR-009/S1` and `S2`; oracle: naming the product's project MCP settings in the coder's `:mcp_config` lets the coder list the answer tool and fails S2.
- [ ] 6.3 Run `on_wait` with the waiting run as JSON on standard input, logging a failure as a run event; verify `coding-loop/FR-010/S1` and `S2`; oracle: raising on a non-zero exit stops the loop and fails S2.

## 7. Limits

- [ ] 7.1 Add holds (target, reason, setter, lift) listed in `status`, and `pause` and `resume` with `LOOP`, `--all`, `--rule` and `--stream`, taking effect between steps like `stop`, keeping the loop's process, and `resume` refusing an agent actor; verify `coding-loop/FR-011/S1` to `S4`; oracle: resuming without reading `GATEHOUSE_ACTOR` lifts S4's pause.
- [ ] 7.2 Add `limits` with the turns-at-once limit and the token window, counted from each coder turn's reported usage; counted by the loop itself, not by `concurrent_run_cap`; verify `coding-loop/FR-012/S1`, `S2` and `S3`; oracle: checking the limits inside a turn cuts it short and fails S3.
- [ ] 7.3 Turn a `:rate_limit` or `:quota` refusal into a machine-wide wait until the reset time or `limit_wait`, outside the repair bound, then resume the refused session; verify `coding-loop/FR-013/S1`, `S2` and `S3`; oracle: treating the refusal as a failed check spends a repair and fails S1.
- [ ] 7.4 Decide commands one at a time per run in the loop's database, refuse a late answer and a second start, and log each command's source; verify `coding-loop/FR-014/S1` and `S2`; oracle: deciding an answer without the row lock resumes the coder twice and fails S1.

## 8. Finish

- [ ] 8.1 Add the reviewer step after the last task: a fresh session with tools that cannot write, its prompt from the change and the diff, its findings to a repair run, bounded by `review_rounds`, and on another model for `critical`; verify `coding-loop/FR-019/S1`, `S2` and `S3`; oracle: resuming the coder's session as the reviewer passes S1 with the coder grading itself, and S2 must catch a reviewer with write tools.
- [ ] 8.2 Add the finish: the radius's `finish:` commands, archive and lock in one runner commit, then land the branch: under the repository merge lock rebase, run `finish_gate`, fast-forward the base and record the head with its tree hash; update `Gatehouse.Mutation`'s moduledoc; a conflict, a failing gate or a refused archive goes to a repair run bounded by `finish_repairs`; push only with `push: true`; verify `coding-loop/FR-020/S1`, `S2` and `S3` and `coding-loop/FR-032/S1` and `S2`; oracle: taking the lock after the rebase lets FR-032/S1 fast-forward a base its gate never saw.
- [ ] 8.3 Add the checks before the first turn, ported from `pawl`'s preflight, with the base green when its head is recorded and otherwise graded in a scratch worktree; verify `coding-loop/FR-021/S1`, `S2` and `S3`; oracle: printing the variable's value fails S1.
- [ ] 8.4 Read the coder's and reviewer's model and effort from the product's settings, refuse an override, and record each turn's usage as a run event; verify `coding-loop/FR-022/S1` and `S2`.
- [ ] 8.5 Remove the worktree and branch after the fast-forward, keep a parked run's, and add `mix lagrange.loop gc` with `--dry-run`; verify `coding-loop/FR-026/S1`, `S2` and `S3`; oracle: matching branches by the `loop/` prefix alone, without the run table, removes S3's interrupted run.

## 9. Reading

- [ ] 9.1 Record each turn's stream and add `mix lagrange.loop transcript` with `--task`, `--full` and `--search`, and its MCP tool; verify `coding-loop/FR-023/S1` and `S2`; oracle: a digest that prints each tool result in full grows with S1's output.
- [ ] 9.2 Add `mix lagrange.loop report`; verify `coding-loop/FR-024/S1`.

## 10. Gates

- [ ] 10.1 Run `mix precommit` and `openspec validate run-a-change-through-a-coding-loop --strict`.
