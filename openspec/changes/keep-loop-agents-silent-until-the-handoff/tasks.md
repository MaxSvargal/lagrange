## 1. The quiet rule and the count

- [ ] 1.1 Write `coding-loop/FR-221/S1`, `S3` in `packages/lagrange_loop/test/lagrange/loop/quiet_test.exs` first over the built role prompts and CLI arguments; red on the base, where no rule exists. Then add the quiet rule to `Lagrange.Loop.Prompt` and use it in every role. Verify S1 and S3. Oracle: a rule added to the coder prompt only passes S1 for the coder and fails it for the reviewer; adding a thinking cap to the arguments passes S1 and fails S3. {tier: standard}
  Fault-injection: the reviewer role's prompt is built without the rule.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/quiet_test.exs`.
- [ ] 1.2 Write `coding-loop/FR-221/S2` first in `ops/test/quiet_rule_test.exs` and a plugin text test, then add the rule to the `lane-worker` definition and the lane protocol skill and the name-and-text check. Verify S2 and the `prompt_names` step of `mix precommit`. Oracle: a changed word in the skill passes the name check and fails the text check. {tier: standard}
  Fault-injection: one word of the rule differs in the lane protocol skill.
  Caught-by: `ops/test/quiet_rule_test.exs`.
- [ ] 1.3 Write `coding-loop/FR-221/S4` and `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/narration_test.exs` over recorded transcripts; red on the base. Then add `narration_bytes` and `narration_blocks` to the session ingest, the `narration` signal in `Gatehouse.OpenSpec.Practices`, `waste: [narration_bytes:]` in `.gatehouse.exs` and the row in `practices.tsv`. Verify S4 and S5 and that `coding-loop/FR-168` and `FR-204` tests still pass. Oracle: counting thinking blocks passes S5 and fails S4; storing the text passes S4's counts and fails its absence assertion. {tier: standard}
  Fault-injection: the ingest counts thinking blocks as narration.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/narration_test.exs`.

## 2. The digest

- [ ] 2.1 Write `testing/FR-1108/S1`, `S3` and `S4` first in `packages/gatehouse/test/gatehouse/digest_test.exs` over fixture hook output holding 20 identical warnings; red on the base. Then add `Gatehouse.Digest` (masking, counting, the top kinds, the log line, `--verbose`) and call it from the pre-push hook script, the Gatehouse tasks and the gate runner under the agent actor. Verify S1, S3 and S4. Oracle: counting without masking the line numbers prints 20 kinds and fails S1; ignoring `--verbose` passes S1 and fails S4.
  Fault-injection: the mask is removed so repeated warnings differ by line number.
  Caught-by: `packages/gatehouse/test/gatehouse/digest_test.exs`.
- [ ] 2.2 Write `testing/FR-1108/S2` and `S5` first in the same file and a formatter test, then add the ExUnit formatter that keeps the diff, the application's frames, the seed and the file and line, and keep the `environment:` line past `digest: [bytes:]`. Verify S2 and S5. Oracle: trimming every frame passes S1 and fails S2; letting `bytes:` shorten a failure fails S2. {tier: standard}
  Fault-injection: the formatter drops the application's frames with the framework's.
  Caught-by: `packages/gatehouse/test/gatehouse/digest_test.exs`.
- [ ] 2.3 Write `testing/FR-1108/S6` first in a report test over two fixture weeks, then count `full_log_opens` in the session ingest and `repair_rounds` per failure and add both and the `digest too terse` finding to the weekly report. Verify S6. Oracle: comparing totals instead of per-failure rounds passes the opens case and fails a case with more failures in week two. {tier: standard}
  Fault-injection: the finding compares week one with itself.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/digest_balance_test.exs`.
  Blocked: needs `report-cost-speed-and-quality-each-week` on the tree.

## 3. The handoff record

- [ ] 3.1 Write `coding-loop/FR-222/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/handoff_record_test.exs` over a fixture repository and a fixture failure report; red on the base. Then add `Lagrange.Loop.Handoff.Record`, narrow the final answer schema to `open`, `decisions`, `stable_files` and `rest_tokens`, store the record as a run event and handle a missing answer and a long string with no repair turn. Verify S1 to S4. Oracle: reading `head` from the answer passes S1 and fails S2; a repair turn for a long string passes S3's record and fails its no-turn assertion. {tier: standard}
  Fault-injection: the record copies the answer's `status` and `head`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/handoff_record_test.exs`.
- [ ] 3.2 Write `coding-loop/FR-222/S5` and `S6` first, then build `Handoff.build` and the lane report of `coding-loop/FR-153` from the record, add `Handoff.Render` and its callers in the person queue, the landing summary and `handoff-record --render`. Verify S5 and S6 and that `coding-loop/FR-033/S1` still passes. Oracle: a handoff that still quotes the last closing note's text passes S1 and fails S5; a fourth caller of `Render` fails S6. {tier: standard}
  Fault-injection: the next handoff quotes the earlier session's transcript.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/handoff_record_test.exs`.
  Blocked: needs `start-and-hand-back-a-lane-by-command` on the tree for `Gatehouse.LaneReport`.

## 4. The stable prefix

- [ ] 4.1 Read the order of the prompt fields that landed from `run-the-loop-the-same-on-every-host` and write `coding-loop/FR-223/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/prefix_test.exs`; red on the base. Then split every prompt into the stable and variable parts, render the stable part once per run to its keyed file, record the prefix hash and the first call's `cache_read_share`, and record `prefix_drift`. Verify S1 to S4. Oracle: a stable part that holds the budget left passes S1's order check and fails S2; reading the rules file on each session passes S1 and fails S2. {tier: standard}
  Fault-injection: the stable part is rendered again on each session.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/prefix_test.exs`.
  Blocked: needs `run-the-loop-the-same-on-every-host` on the tree, which owns the amended order.

## 5. The environment

- [ ] 5.1 Write `coding-loop/FR-224/S1` and `S2` first in `packages/gatehouse/test/gatehouse/environment_test.exs` over shim probes; red on the base. Then add `services:` to `Gatehouse.Step` and the gate runner's probe, with the kinds `tool` and `service`, exit 75 and the install hint. Verify S1 and S2 and that `testing/FR-1059` tests still pass. Oracle: running the test commands before the probe passes S1 and fails S2. {tier: standard}
  Fault-injection: the probe runs after the step's commands.
  Caught-by: `packages/gatehouse/test/gatehouse/environment_test.exs`.
  Blocked: needs `converge-a-loop-host-in-one-command` on the tree for `tools:`.
- [ ] 5.2 Write `coding-loop/FR-224/S3` first in `packages/gatehouse_openspec/test/claude_plugin_environment_test.exs` over fixture hook input, then add `environment-hint.sh` and its entry in `hooks/hooks.json`. Verify S3. Oracle: a hook that hints on every non-zero exit passes the `jq` case and fails the ordinary-failure case. {tier: standard}
  Fault-injection: the hook matches any non-zero exit status.
  Caught-by: `packages/gatehouse_openspec/test/claude_plugin_environment_test.exs`.
- [ ] 5.3 Write `coding-loop/FR-224/S4` and `S5` first in `packages/lagrange_loop/test/lagrange/loop/environment_test.exs`, then make the runner end the task `waiting` on a record of status `environment` or a gate exit 75, send the event to the orchestrator, count no coder turn, repair or restart, and resume from the record when the probe passes. Verify S4 and S5. Oracle: counting the wait as a restart passes S5 and fails S4. {tier: standard}
  Fault-injection: the runner counts the environment stop as a repair.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/environment_test.exs`.

## 6. The budget and the comparison

- [ ] 6.1 Write `coding-loop/FR-225/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/task_budget_test.exs` over a recorded stream; red on the base. Then add `task_budget:` and `task_budget_factor:` to the loop settings, the per-call spend, kind `spend`, the record of status `over_budget`, the park with reason `budget` and `continue --budget`. Verify S1 to S3. Oracle: checking the spend only at the task's end passes S2 and fails S1; discarding the diff fails S1. {tier: standard}
  Fault-injection: the spend is checked once, when the task ends.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/task_budget_test.exs`.
- [ ] 6.2 Write `coding-loop/FR-225/S4` and `S5` first in `packages/lagrange_loop/test/lagrange/loop/metrics_compare_test.exs` over fixture events, then add the per-class figures to `status` and `metrics` and `metrics --compare`. Verify S4 and S5 and that `coding-loop/FR-174` tests still pass. Oracle: including a class present in one window passes S4 and fails S5. {tier: standard}
  Fault-injection: the comparison includes classes present in only one window.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/metrics_compare_test.exs`.

## 7. The early hand-off and the compaction valve

- [ ] 7.1 Read the installed agent CLI version's own documentation and record one headless run long enough to approach its window, keep the stream with the CLI version beside the loop's other recordings, and write into this design's Open Questions the exact name of the setting or environment variable that moves its auto-compact point, its unit and the version, or that the version offers none. Do not guess a name. Verify the recording is kept and the design names the version. Oracle: the recording shows the compaction event, or its absence, at a size that matches the named setting's value. {tier: standard}
  {no-behavior: a recording and a design note; no logic}
- [ ] 7.2 Write `coding-loop/FR-226/S1`, `S2`, `S4` and `S7` first in `packages/lagrange_loop/test/lagrange/loop/compaction_test.exs` over recorded streams; red on the base. Then add `stop_share:`, the stop with a record of status `context_stop`, the next session from the record, the log and the ledger, the `compaction` incident event, `compactions` in the record and `metrics`, and the peak bands in `status` and `metrics`. Verify S1, S2, S4 and S7. Oracle: stopping at the soft limit alone passes S2's second case only; counting compaction nowhere passes S1 and fails S4.
  Fault-injection: the stop reads the soft limit and ignores `stop_share`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/compaction_test.exs`.
- [ ] 7.3 Write `coding-loop/FR-226/S3` first in the same file over the setting recorded in 7.1, then set the CLI's compaction point from `compact_margin:` where the version offers it, and leave compaction on. Verify S3. Oracle: passing a switch that turns compaction off fails S3's "not switched off" assertion. {tier: standard}
  Fault-injection: the runner turns automatic compaction off.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/compaction_test.exs`.
  Blocked: needs 7.1.
- [ ] 7.4 Write `coding-loop/FR-226/S5` and `S6` first in `packages/lagrange_loop/test/lagrange/loop/repair_fresh_test.exs`; red on the base, where every repair resumes. Then add `repair_resume_rounds:` and the fresh repair from the record, the findings and the last `open`, counting it as a repair round and not as the restart. Verify S5 and S6 and that `coding-loop/FR-004/S1` and `S2` still pass. Oracle: resuming on every round passes `FR-004/S1` and fails S5; counting the fresh repair as the restart fails S5's restart assertion. {tier: standard}
  Fault-injection: the repair path always resumes the session.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/repair_fresh_test.exs`.
  Blocked: the sentence of `coding-loop/FR-004` that says a repair resumes the coder's session is amended by this change; approval of this draft accepts it.
- [x] 7.5 Write `coding-loop/FR-226/S8` first as a plugin text test, then add the subagent and clearing rules to the orchestrator skill. Verify S8 and `coding-loop/FR-199/S1`. Oracle: skill text without the subagent rule, or saying to hand off before a compaction, fails the text check.
  Fault-injection: the skill says to hand off before a compaction.
  Caught-by: `packages/gatehouse_openspec/test/claude_plugin_compaction_test.exs`.
  Blocked: needs `hand-the-orchestrator-to-a-fresh-session` on the tree with its SCR `004-a-hand-off-replaces-the-operators-only-window` applied (this change's SCR-001).

## 8. The subagent policy

- [ ] 8.1 Read the installed agent CLI version's documentation and record one run in which an agent spawns one subagent, keep the stream with the version beside the other recordings, and write into this design's Open Questions the spawning tool's name, how a subagent's model is set, and whether `--max-budget-usd` includes a subagent's cost. Do not guess any of them. Verify the recording is kept and the design names the version. Oracle: the recording holds the spawn tool use with the name written in the design. {tier: standard}
  {no-behavior: a recording and a design note; no logic}
- [ ] 8.2 Write `coding-loop/FR-227/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/subagent_policy_test.exs`; red on the base, where the default tool set is used. Then add `roles: [ROLE: [subagents:]]` to the settings schema with its validation and build the CLI tool list from it. Verify S1 and S2. Oracle: leaving the default tool set passes S2 and fails S1. {tier: standard}
  Fault-injection: the tool list is built from the default set for every role.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/subagent_policy_test.exs`.
  Blocked: needs 8.1.
- [ ] 8.3 Write `coding-loop/FR-227/S3` to `S5` first in `packages/gatehouse_openspec/test/claude_plugin_subagent_test.exs` over fixture hook input, then add the `PreToolUse` hook `subagent-policy.sh` and its entry in `hooks/hooks.json`, with its per-session count. Verify S3 to S5. Oracle: a hook that checks the count only passes S3 and fails S4; one that never reads the model passes S3 and fails S5.
  Fault-injection: the hook does not look at a spawn made from inside a subagent.
  Caught-by: `packages/gatehouse_openspec/test/claude_plugin_subagent_test.exs`.
  Blocked: needs 8.1.
- [ ] 8.4 Write `coding-loop/FR-227/S6` and `S7` first in `packages/lagrange_loop/test/lagrange/loop/subagent_budget_test.exs` over a recorded stream, then add subagent tokens to the task's spend and to `metrics` as spawns and subagent tokens per task. Verify S6 and S7 and that `coding-loop/FR-225/S1` still passes. Oracle: charging the parent alone passes `FR-225/S1` and fails S6. {tier: standard}
  Fault-injection: the spend ignores a subagent's calls.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/subagent_budget_test.exs`.
  Blocked: needs 6.1 and 8.1.

## 9. Gates

- [ ] 9.1 Run `mix gatehouse.openspec.id_next coding-loop --peek` and `testing --peek` and confirm `coding-loop/FR-221` to `FR-227` and `testing/FR-1108` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-loop-agents-silent-until-the-handoff --strict`. Verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
