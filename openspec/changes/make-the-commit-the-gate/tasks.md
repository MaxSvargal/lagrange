## 1. Baseline

- [x] 1.1 Measure the three cases of design "Measurements" before any code change, on this repository with the plugin's hooks and `GATEHOUSE_ACTOR=agent`, three runs each, with the load average; write them MEASURED under a new "Commit gate" heading in `docs/agents/measurements.md`; verify the heading holds three rows with a date and a load. {no-behavior: a measurement}

## 2. One key for every step

- [x] 2.1 Write `testing/FR-1343/S1`, `S2`, `S3` and `testing/FR-1186/S1` first, then compute every step's key in `Gatehouse.StepKey` from one `git ls-tree -r -z` of the judged tree: blob ids, the whole tree for a step with no `paths:`, the base and scope for a step with `scope:` or `plan:`, and the actor for `actor: true`; give `Gatehouse.Step` an `actor` field; verify those scenarios and the rest of `step_key_test.exs`; oracle: dropping the base from a scoped step's key makes S3's moved-base case pass nothing new.
  Fault-injection: packages/gatehouse/lib/gatehouse/step_key.ex -- the base left out of a scoped step's key
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs:396 -- "a moved base changes a scoped step's key and no other"
- [x] 2.2 Write `testing/FR-1343/S5` first, then report a key hit as `:cached` in `Gatehouse.Gates` and `Gatehouse.Result`, print `cached <key12>` in the summary and write a `cached` row with 0 s from `Gatehouse.Catches`; verify S5 and `testing/FR-1186/S5`; oracle: leaving `:cached` in the excluded statuses of `Catches.record/4` fails S5.
  Fault-injection: packages/gatehouse/lib/gatehouse/catches.ex -- `:cached` kept in the statuses `rows/4` leaves out
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs:353 -- "a cached step is a cached ledger row with 0 seconds"
- [x] 2.3 Write `testing/FR-1343/S4` and `S6` first, then treat an unreadable store or entry as no entry and record no key on a failure or `environment` end for every keyed step; verify S4 and S6; oracle: letting `File.read` errors other than `:enoent` raise fails S4.
  Fault-injection: packages/gatehouse/lib/gatehouse/step_key.ex -- `recorded/2` matched only `{:error, :enoent}`, so an unreadable store raised
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs:413 -- "an unreadable store runs every step and passes"
- [x] 2.4 Write the `compile` case of `testing/FR-1343/S1` first, then start `compile` only when a step that needs it will run, in `Gatehouse.Gates.run/2`'s schedule; verify S1; oracle: always scheduling `compile` fails S1's "compile does not run".
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- `compile` scheduled even when no step that needs it runs
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs:342 -- "a tasks.md tick runs only the steps that read it"
- [x] 2.5 Write `testing/FR-1343/S7` first, then make `mix gates.check` (`Gatehouse.Table`) fail on a step whose check or run module calls `Gatehouse.Actor` without `actor: true`, and declare `actor: true` on the steps it names in `Gatehouse.Steps`, `Gatehouse.OpenSpec` and `Ops.Gates`; verify S7 and a green `mix gates.check`; oracle: removing `actor: true` from `readonly` fails `mix gates.check` naming it.
  Fault-injection: packages/gatehouse/lib/gatehouse/steps.ex -- `actor: true` removed from `readonly`
  Caught-by: `mix gates.check` -- "precommit step `readonly` calls `Gatehouse.Actor` in Gatehouse.Readonly and declares no `actor: true`"

## 3. The commit is the gate

- [x] 3.1 Write `testing/FR-1344/S1`, `S2` and `S5` first, then add `--tree SHA` to `mix gatehouse.run precommit` (judge that tree, in place when the working tree hash equals it) and call it from `priv/githooks/pre-commit` for an `agent`, `runner` or `orchestrator` actor after formatting, with `GIT_INDEX_FILE` removed from the steps' environment, refusing the commit on a red or `environment` verdict; verify S1, S2, S5 and `githooks_pre_commit_test.exs`; oracle: letting the hook exit 0 on a red verdict fails S1.
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit -- the hook exited 0 on a red gate
  Caught-by: packages/gatehouse/test/gatehouse/githooks_commit_gate_test.exs:147 -- "a red step refuses the commit and records the red verdict"
- [x] 3.2 Write `testing/FR-1344/S3` first, then decide on a verdict that already stands for the staged tree in `Gatehouse.CommitGate` (the rule of `verdict_stands` in `gate-lib.sh`, read through `Gatehouse.Verdicts.fetch/3`), green passing and red refusing; verify S3; oracle: ignoring the verdict status passes a red tree.
  Fault-injection: packages/gatehouse/lib/gatehouse/commit_gate.ex -- any recorded verdict on the tree passed, red included
  Caught-by: packages/gatehouse/test/gatehouse/githooks_commit_gate_test.exs:193 -- "a red verdict that stands on the staged tree refuses the commit"
- [x] 3.3 Write `testing/FR-1344/S4` first, then port `checkout` and `relink` of `gate-worker.sh` to `Gatehouse.CommitGate` and run the hook's gate in the shadow worktree at the staged tree when the working tree differs from it, a shadow never shadowing again (design D11); verify S4 and `background_gate_test.exs`; oracle: running in place on a partly staged commit makes S4's verdict `failed`.
  Fault-injection: packages/gatehouse/lib/gatehouse/commit_gate.ex -- the gate ran in place on a partly staged commit
  Caught-by: packages/gatehouse/test/gatehouse/githooks_commit_gate_test.exs:214 -- "an unstaged edit does not reach the verdict"
- [x] 3.4 Write `testing/FR-1033/S1` and `S3` in their modified form first, then drop the `readonly` and `test_integrity` boots from `precommit.sh` for an input with `agent_id`, keeping the unresolved-directory and red-verdict refusals for all; verify `testing/FR-1033/S1` to `S4`; oracle: dropping the boots for every input fails S3.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh -- the guard boots dropped for every input, not only a subagent's
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs:193 -- "testing/FR-1033/S3 a readonly guard runs first, as the agent"

## 4. Reuse in prepush and the hand-back

- [x] 4.1 Write `testing/FR-1345/S1` and `S2` first, then look up the step keys in `run_with_ledger/3` for every keyed step under the gate's scope; verify S1, S2 and `gates_test.exs`; oracle: leaving the scope out of the key fails S2.
  Fault-injection: packages/gatehouse/lib/gatehouse/step_key.ex -- the scope mode left out of a diff-scoped step's key
  Caught-by: packages/gatehouse/test/gatehouse/step_key_reuse_test.exs:90 -- "a pass on the diff is not reused by the whole-tree twin"
- [x] 4.2 Write `testing/FR-1345/S3` first, then key the hand-back's whole-tree checks on the merged tree; verify S3 and `handback_test.exs`; oracle: keying on the lane's tree instead of the merged tree passes a merge that broke a step.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- `run_with_ledger/3` keyed on HEAD's tree (the lane's, in the trial worktree) instead of the merged tree
  Caught-by: packages/gatehouse/test/gatehouse/step_key_reuse_test.exs:171 -- "a base that changed docs runs the step on the merged tree"

## 5. One commit per lane, docs and numbers

- [x] 5.1 Write `coding-loop/FR-521/S1` to `S4` first, then add `--ticked` to `mix gatehouse.openspec.task_commit` (`Gatehouse.OpenSpec.TaskCommit`); verify S1 to S4 and `coding-loop/FR-237`'s tests; oracle: taking ticks from the working tree instead of the index makes S2 commit.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex -- `tasks.md` read from the working tree instead of the index
  Caught-by: packages/gatehouse_openspec/test/task_commit_test.exs:257 -- "ticks only in the working tree are not taken"
- [x] 5.2 Rewrite the `lagrange-lane-protocol` skill (`SKILL.md`, `references/handback.md`, `evals/evals.json`), the orchestrator's `references/tools.md`, the reviewer's `references/checks.md`, `CLAUDE.md`, `docs/agents/gates.md`, `docs/agents/testing.md` and `docs/agents/testing-runs.md`: tick each task with its two lines as it is done, iterate with `mix gatehouse.step NAME`, `mix precommit` only as an optional dry run, one `task_commit CHANGE --ticked` at the lane's end with Bash timeout 600000, a mid-lane commit only as a checkpoint before a risky step or a handover; drop the "reworded commit needs a new gate run" line; verify the skill tests and `doc_links`. {no-behavior: documentation}
- [x] 5.3 Measure the three cases again as in 1.1 and add the after column; verify the rows hold before and after with dates and loads. {no-behavior: a measurement}
- [ ] 5.4 Rewrite `coding-loop/FR-521/S1` first in `packages/gatehouse_openspec/test/task_commit_test.exs` for the subject `Add a profile reader 1.1 to 2.1`; it is red on the base, which writes `3 tasks: ` and the first task's subject. Then give `Gatehouse.OpenSpec.TaskCommit`'s several-task commit with no `--subject` the change's title and `<first id> to <last id>` (SCR-001, the several-task subject of `coding-loop/FR-237`). Verify FR-521/S1 to S4 and `coding-loop/FR-237`'s tests. Oracle: the `N tasks: ` prefix left in `commit_ticked/4` fails the new S1.

## 6. Gates

- [x] 6.1 Run `mix precommit` once through the commit, `openspec validate make-the-commit-the-gate --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`; `mix gatehouse.handback` is the reviewer's, since the lane protocol keeps it out of a lane. {no-behavior: a gate run}
