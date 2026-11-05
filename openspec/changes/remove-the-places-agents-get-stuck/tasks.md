## 1. Commit message repair

- [ ] 1.1 Write `verification/FR-1100/S1` to `S3` first in `packages/gatehouse/test/gatehouse/commit_msg_repair_test.exs` over a fixture repository whose `core.hooksPath` holds Lagrange's `.githooks/commit-msg`; S1 is red on `main`, where the hook refuses. Then add `packages/gatehouse/priv/githooks/commit-msg-repair` by design D1 and call it from `.githooks/commit-msg` before the checks (the approval of this change is the person's leave to edit `.githooks/**`). Verify S1 to S3 and the existing `commit_msg_text_test.exs`. Oracle: `fmt -w 72` over the whole body passes S1 and fails S2, which joins the trailer and the indented line; a repair that also cuts a long subject passes S1 and fails S3.
  Deferred: SCR-001. The repair, `fix-line`, `priv/refusal_fixes.tsv` and S1 to S3 are built; S1 to S3 pass 3 of 3 against the hook with `scr/001-commit-msg-hook.patch` applied, fail S1 and S3 against the hook as it is, and both oracles fail as stated. The lane cannot write `.githooks/commit-msg` (the session's protected-path hook refuses it), so the test skips until the main session applies the patch; the box stays open until then.

## 2. Formatting at the commit

- [ ] 2.1 Write `verification/FR-1101/S1` to `S3` first in `packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs` over a fixture Mix project and a `mix` wrapper on the PATH that records its calls; S1 is red on `main`, which has no `pre-commit` hook. Then add `packages/gatehouse/priv/githooks/pre-commit` by design D2 and `.githooks/pre-commit` that calls it. Verify S1 to S3. Oracle: `mix format` over every staged file followed by `git add` passes S1 and fails S2, which stages the unstaged edit; a hook that always runs `mix format --check-formatted` passes S1 and S2 and fails S3.
  Deferred: SCR-001. Gatehouse's hook is built and S1 to S3 pass 3 of 3 over a fixture project with the shipped hooks; with no hook S1 and S2 fail. Oracle one (format and add every staged file) fails only S2 at :96; oracle two (a hook that always starts `mix format --check-formatted`) fails S3 at :114 and S1 at :85, which also asserts one `mix` call. Lagrange's own `.githooks/pre-commit` is a protected path the lane cannot write; `scr/001-pre-commit-hook.patch` holds it, and the box stays open until the main session applies it.
- [x] 2.2 Name the hook in `docs/agents/gates.md` beside `commit-msg`, with its rule that a partly staged file is refused, not formatted. Verify `mix docs.rules` passes.
  {no-behavior: documentation}
  Verify: `docs/agents/gates.md` names the `pre-commit` hook beside `commit-msg` under Commit, with `verification/FR-1101` as its check; `mix docs.rules` exits 0 (53 rules, 38 unenforced, ceiling 38). The page was over its byte row on the base and stays a `reported:` line.
- [x] 2.3 Measure the hook's added commit time on a warm build, 3 runs with one staged `.ex` file and 3 with none, and write the medians into the design's Risks as `MEASURED <date>`. Target: under 3 s with one file, under 0.1 s with none.
  {no-behavior: measurement only}
  Verify: 3 runs each on a warm build, load average 4 to 6, the hook run from the top level with a comment line added to `packages/gatehouse/lib/gatehouse/githooks.ex` and staged, then restored: one file 2.12, 1.65, 1.78 s (median 1.78 s, under 3 s); none 0.02, 0.03, 0.02 s (median 0.02 s, under 0.1 s). Written into the design's Risks and `docs/agents/measurements.md` as MEASURED 2026-11-06.

## 3. Fix lines and re-approval

- [x] 3.1 Write `verification/FR-1102/S1` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/refusal_fix_test.exs`, triggering each refusal key of `approve`, `status` and `ids` over fixture trees; red on `main`, where no refusal has a `fix:` line. Then add `priv/refusal_fixes.tsv` and `Gatehouse.Refusal` by design D3 and end each refusal with its line. Verify S1 and the existing `approve`, `status` and `ids` tests. Oracle: a generic `fix: see docs` line for every key passes a test that only checks the prefix, so S1 also asserts the `status` refusal names `mix gatehouse.openspec.status --fix` and the in-progress refusal names `--reapprove`.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/refusal_fix_test.exs` 6 of 6; 0 of 6 with the three commands and `Approve` as on the base. The package suite passes 449 of 450; the one failure, `claude_plugin_session_start_test.exs:140` (a wall-clock wait), passes alone 7 of 7 and touches no refusal. Oracle: one generic `fix: see docs` line for every key passes the four prefix-only tests and fails the approve and status ones.
  Fault-injection: packages/gatehouse/lib/gatehouse/refusal.ex -- every key's row printed as "fix: see docs"
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/refusal_fix_test.exs:146 -- "verification/FR-1102/S1 the status refusal ends with the fix line of each finding"
- [ ] 3.2 Write `verification/FR-1102/S2` first in `commit_msg_repair_test.exs`, refusing one commit per `commit-msg` and `pre-commit` refusal; red until both hooks end with a `fix:` line. Then add the lines. Verify S2 and task 1.1's scenarios. Oracle: a `fix:` line printed before the findings instead of after passes a grep for `fix:` and fails S2's last-line assertion.
- [x] 3.3 Write `verification/FR-1103/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs`; S1 is red on `main`, which refuses an in-progress change. Then add `--reapprove` to `mix gatehouse.openspec.approve` and the `reapprove:` option to `Gatehouse.OpenSpec.Approve.approve/3` by design D4. Verify S1 to S3 and the existing approve tests. Oracle: setting the status to `approved` on re-approval passes S1's contract assertion and fails its status assertion; skipping the actor check for `--reapprove` passes S1 and fails S3.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/approve_test.exs test/gatehouse/open_spec/refusal_fix_test.exs` 27 of 27. Before the change S1 and S3 failed on `--reapprove : Unknown option`; S2 held already through task 3.1's `approve.in_progress` row. Oracle 1: writing `approved` on re-approval fails S1 at its status assertion (:498), 3 of 4. Oracle 2: skipping the actor check for `--reapprove` in the task and the library fails S3, 3 of 4.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex -- `write/3` sets `approved` for an `in-progress` change too
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs:498 -- "verification/FR-1103/S1 re-approval moves the amended contract and keeps the status in-progress"

## 4. Lanes that finish

- [x] 4.1 Write `verification/FR-1104/S1` to `S3` first in `packages/gatehouse_openspec/test/claude_plugin_stop_test.exs` over fixture transcript files built in the test, never copied from a real session; red on `main`, which has no `SubagentStop` hook. Then add `priv/claude_plugin/scripts/stop-on-running-job.sh` by design D5 and register it in `priv/claude_plugin/hooks/hooks.json`. Verify S1 to S3 and `claude_plugin_test.exs`. Oracle: a hook that blocks whenever any background start appears passes S1 and fails S2; one that ignores `stop_hook_active` passes S1 and S2 and fails S3.
  Verify: `cd packages/gatehouse_openspec && mix test test/claude_plugin_stop_test.exs test/claude_plugin_test.exs` 13 of 13 and 23 of 23; 0 of 12 before the hook existed. Second oracle: deleting the `stop_hook_active` line fails only S3 at :182.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/stop-on-running-job.sh -- dropped the reduce that removes finished and stopped jobs, so any background start blocks
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_stop_test.exs:149 -- "verification/FR-1104/S2 a job whose completed notification follows lets the stop through"
- [x] 4.2 Add the harness rules of design D6 to the `lagrange-lane-protocol` skill and raise its version as `coding-loop/FR-147` requires. Verify the skill's existing tests and `mix docs.rules`.
  {no-behavior: skill text}
  Verify: `lagrange-lane-protocol/SKILL.md` gains a "Harness" section with D6's seven rules (134 lines); the plugin's version, which versions its skills, goes from 0.1.0 to 0.2.0. `mix test test/claude_plugin_test.exs test/skills_install_test.exs` 37 of 37, `ops/test/orchestrator_skill_names_test.exs` 8 of 8, `mix docs.rules` exits 0.

## 5. Lagrange's agent environment

- [ ] 5.1 After `hand-back-a-lane-after-a-trial-merge` task 1.2 adds `.claude/settings.json`, set `enabledPlugins` there to turn off the third-party `elixir` plugin, and add to `lagrange-orchestrator` that a Lagrange orchestration starts in a Lagrange checkout. Only when the owner chose A in the design's Open Question 1. Verify `mix gatehouse.hooks.check` in a Lagrange session lists no third-party `Bash` hook that runs `mix precommit`.
  {no-behavior: configuration and skill text}

## 6. Gates

- [ ] 6.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate remove-the-places-agents-get-stuck --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
