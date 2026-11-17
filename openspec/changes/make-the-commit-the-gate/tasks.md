## 1. Baseline

- [ ] 1.1 Measure the three cases of design "Measurements" before any code change, on this repository with the plugin's hooks and `GATEHOUSE_ACTOR=agent`, three runs each, with the load average; write them MEASURED under a new "Commit gate" heading in `docs/agents/measurements.md`; verify the heading holds three rows with a date and a load. {no-behavior: a measurement}

## 2. One key for every step

- [ ] 2.1 Write `testing/FR-1343/S1`, `S2`, `S3` and `testing/FR-1186/S1` first, then compute every step's key in `Gatehouse.StepKey` from one `git ls-tree -r -z` of the judged tree: blob ids, the whole tree for a step with no `paths:`, the base and scope for a step with `scope:` or `plan:`, and the actor for `actor: true`; give `Gatehouse.Step` an `actor` field; verify those scenarios and the rest of `step_key_test.exs`; oracle: dropping the base from a scoped step's key makes S3's moved-base case pass nothing new.
- [ ] 2.2 Write `testing/FR-1343/S5` first, then report a key hit as `:cached` in `Gatehouse.Gates` and `Gatehouse.Result`, print `cached <key12>` in the summary and write a `cached` row with 0 s from `Gatehouse.Catches`; verify S5 and `testing/FR-1186/S5`; oracle: leaving `:cached` in the excluded statuses of `Catches.record/4` fails S5.
- [ ] 2.3 Write `testing/FR-1343/S4` and `S6` first, then treat an unreadable store or entry as no entry and record no key on a failure or `environment` end for every keyed step; verify S4 and S6; oracle: letting `File.read` errors other than `:enoent` raise fails S4.
- [ ] 2.4 Write the `compile` case of `testing/FR-1343/S1` first, then start `compile` only when a step that needs it will run, in `Gatehouse.Gates.run/2`'s schedule; verify S1; oracle: always scheduling `compile` fails S1's "compile does not run".
- [ ] 2.5 Write `testing/FR-1343/S7` first, then make `mix gates.check` (`Gatehouse.Table`) fail on a step whose check or run module calls `Gatehouse.Actor` without `actor: true`, and declare `actor: true` on the steps it names in `Gatehouse.Steps`, `Gatehouse.OpenSpec` and `Ops.Gates`; verify S7 and a green `mix gates.check`; oracle: removing `actor: true` from `readonly` fails `mix gates.check` naming it.

## 3. The commit is the gate

- [ ] 3.1 Write `testing/FR-1344/S1`, `S2` and `S5` first, then add `--tree SHA` to `mix gatehouse.run precommit` (judge that tree, in place when the working tree hash equals it) and call it from `priv/githooks/pre-commit` for an `agent`, `runner` or `orchestrator` actor after formatting, with `GIT_INDEX_FILE` removed from the steps' environment, refusing the commit on a red or `environment` verdict; verify S1, S2, S5 and `githooks_pre_commit_test.exs`; oracle: letting the hook exit 0 on a red verdict fails S1.
- [ ] 3.2 Write `testing/FR-1344/S3` first, then return from the hook on a verdict that already stands for the staged tree (`verdict_stands` in `gate-lib.sh`), green passing and red refusing; verify S3; oracle: ignoring the verdict status passes a red tree.
- [ ] 3.3 Write `testing/FR-1344/S4` first, then move `checkout` and `relink` from `gate-worker.sh` to `gate-lib.sh` and run the hook's gate in the shadow worktree at the staged tree when the working tree differs from it; verify S4 and `background_gate_test.exs`; oracle: running in place on a partly staged commit makes S4's verdict `failed`.
- [ ] 3.4 Write `testing/FR-1033/S1` and `S3` in their modified form first, then drop the `readonly` and `test_integrity` boots from `precommit.sh` for an input with `agent_id`, keeping the unresolved-directory and red-verdict refusals for all; verify `testing/FR-1033/S1` to `S4`; oracle: dropping the boots for every input fails S3.

## 4. Reuse in prepush and the hand-back

- [ ] 4.1 Write `testing/FR-1345/S1` and `S2` first, then look up the step keys in `run_with_ledger/3` for every keyed step under the gate's scope; verify S1, S2 and `gates_test.exs`; oracle: leaving the scope out of the key fails S2.
- [ ] 4.2 Write `testing/FR-1345/S3` first, then key the hand-back's whole-tree checks on the merged tree; verify S3 and `handback_test.exs`; oracle: keying on the lane's tree instead of the merged tree passes a merge that broke a step.

## 5. One commit per lane, docs and numbers

- [ ] 5.1 Write `coding-loop/FR-521/S1` to `S4` first, then add `--ticked` to `mix gatehouse.openspec.task_commit` (`Gatehouse.OpenSpec.TaskCommit`); verify S1 to S4 and `coding-loop/FR-237`'s tests; oracle: taking ticks from the working tree instead of the index makes S2 commit.
- [ ] 5.2 Rewrite the `lagrange-lane-protocol` skill (`SKILL.md`, `references/handback.md`, `evals/evals.json`), the orchestrator's `references/tools.md`, the reviewer's `references/checks.md`, `CLAUDE.md`, `docs/agents/gates.md`, `docs/agents/testing.md` and `docs/agents/testing-runs.md`: tick each task with its two lines as it is done, iterate with `mix gatehouse.step NAME`, `mix precommit` only as an optional dry run, one `task_commit CHANGE --ticked` at the lane's end with Bash timeout 600000, a mid-lane commit only as a checkpoint before a risky step or a handover; drop the "reworded commit needs a new gate run" line; verify the skill tests and `doc_links`. {no-behavior: documentation}
- [ ] 5.3 Measure the three cases again as in 1.1 and add the after column; verify the rows hold before and after with dates and loads. {no-behavior: a measurement}

## 6. Gates

- [ ] 6.1 Run `mix precommit` once through the commit, `openspec validate make-the-commit-the-gate --strict`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `mix gatehouse.handback`.
