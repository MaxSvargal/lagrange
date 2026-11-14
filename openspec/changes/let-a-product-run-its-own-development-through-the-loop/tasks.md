## 1. The settings

- [ ] 1.1 Write `coding-loop/FR-213/S7`, `coding-loop/FR-214/S6`, `coding-loop/FR-216/S5`, `coding-loop/FR-217/S5` and `coding-loop/FR-218/S6` first in `packages/lagrange_loop/test/lagrange/loop/product_settings_test.exs`, each with one valid and the invalid values the scenario names; red on the branch point, where `Keyword.validate!` rejects the new keys with its own message. Then add `gate_commands`, `mutation_command`, `landing`, `remote`, `prepare`, `wait_on` and `text` to `Lagrange.Loop.Config`'s `@defaults` with the defaults of design D1, and validate each in `validate/1` raising `ArgumentError` that names the key. Verify the five scenarios above and `packages/lagrange_loop/test/lagrange/loop/models_test.exs` unedited. Oracle: `Config.validate([])` returns every new key at its default, and each invalid value raises naming its key; a validation that falls through to `Keyword.validate!` names the wrong thing and fails the `assert_raise` message match.
  Fault-injection: `landing` is accepted without checking its value, and then `prepare` accepts a list of lists.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/product_settings_test.exs`.

## 2. Gate commands

- [ ] 2.1 Write `coding-loop/FR-213/S1`, `S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/gate_command_test.exs` over the fixtures of `gate_check_test.exs` and a logging script as the product's command; red on the branch point, where `gate_commands` is unread. Then add `Lagrange.Loop.Gate.argv/3` (design D2) and have `check/4` use the map from a `:commands` option, setting `GATEHOUSE_BASE`. Verify S1 to S3 and `gate_check_test.exs` unedited. Oracle: the script's log holds the product's arguments and the base, and holds no `--json`; a gate not in the map still logs `precommit --base main --json`; an exit-only failure yields one finding naming the status.
  Fault-injection: the map is consulted but `--base` and `--json` are appended to the product's argv, and then `GATEHOUSE_BASE` is left unset.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gate_command_test.exs`.
- [ ] 2.2 Write `coding-loop/FR-213/S4` and `S8` first in the same file, with a repository whose base passes and logging scripts for `precommit` and `prepush`; red until the runner wraps its default check. Then wrap `Runner.run/3`'s default `check` once with `commands: config[:gate_commands]`, and pass the map to `PlanRun.check/4`'s grade and `Staging`'s grading. Verify S4 and S8. Oracle: the log has one line from the base's check, one per task and one from the finish gate, none from `mix gatehouse.run`; a call site that keeps the bare `&Gate.check/4` adds a `gatehouse.run` process and fails S4 or S8.
  Fault-injection: the plan run's grade uses `&Gate.check/4` directly.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gate_command_test.exs`.

## 3. The mutation command

- [ ] 3.1 Write `coding-loop/FR-213/S5` and `S6` first in `packages/lagrange_loop/test/lagrange/loop/preflight_test.exs` beside the existing preflight tests; red on the branch point for S5. Then make `Preflight.mutants/1` match `config[:mutation_command]` and name it in the reason. Verify S5, S6 and the existing preflight tests unedited. Oracle: with `mix mutants.check` configured, a finish command containing only `gatehouse.mutate` yields one reason that names `mix mutants.check`; with the default, today's reason text is byte-identical.
  Fault-injection: the match stays on the literal `gatehouse.mutate`, and then the reason keeps naming it.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/preflight_test.exs`.

## 4. Landing on the branch

- [ ] 4.1 Write `coding-loop/FR-214/S1`, `S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/branch_landing_test.exs` over `Lagrange.Loop.Case` with one approved change and a scripted agent; red on the branch point, where the base moves. Then add the `:branch` arm to `Runner.land/3` (design D3): grade the head with the finish gate, record `branch_ready`, do not add the change to `st.landed`, and route a red grade through `fix/6`. Verify S1 to S3 and the existing landing scenarios of `coding-loop/FR-032` unedited. Oracle: `git rev-parse refs/heads/main` before and after are equal, the branch exists with the archive commit on top, and the events hold `branch_ready` and neither `landed` nor `cleaned`; a landing that merges and then resets the base leaves a `landed` event and fails S1.
  Fault-injection: `:branch` records `branch_ready` but still calls `Land.land/5`, and then adds the change to `st.landed`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/branch_landing_test.exs`.
- [ ] 4.2 Write `coding-loop/FR-214/S4` first in the same file, and `coding-loop/FR-214/S5` first in `packages/lagrange_loop/test/lagrange/loop/gc_test.exs`; red on the branch point. Then add the two-change refusal to the preflight and make `Gc.plan/2` keep a ready branch and its worktree while `git merge-base --is-ancestor HEAD BASE` fails for the recorded head. Verify S4, S5 and the existing gc scenarios unedited. Oracle: the plan for a ready, unmerged branch is empty of that branch and worktree, and after `git merge` of the head into the base it names both.
  Fault-injection: the gc keeps a ready branch only while its run is live, and then the preflight counts changes after de-duplication.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gc_test.exs`.

## 5. Push, the remote and the host

- [ ] 5.1 Write `coding-loop/FR-215/S3` and `S4` first in `packages/lagrange_loop/test/host_profile_test.exs` beside the existing profile tests; red on the branch point, where the keys are refused. Then add `push` and `remote` to `HostProfile`'s `@keys`, their validation, `on_host/2`, `block/2` and `lines/2` (design D5). Verify S3, S4 and the existing profile scenarios of `coding-loop/FR-140` unedited, with the one expectation of the closed list updated in the same file. Oracle: `status --json` shows the effective `push` from the profile beside the `loop:` value; a profile holding `push: "yes"` refuses naming `push` and the path.
  Fault-injection: `on_host/2` ignores `push`, and then the profile accepts `remote: ""`.
  Caught-by: `packages/lagrange_loop/test/host_profile_test.exs`.
- [ ] 5.2 Write `coding-loop/FR-215/S1`, `S2`, `S5` and `S6` first in `packages/lagrange_loop/test/lagrange/loop/push_test.exs` over bare repositories added as `origin` and `backup`; red on the branch point, where only `origin` is pushed. Then change `Runner.push/2` to push the base (`:merge`) or the run's branch (`:branch`) to the effective remote, record `remote` in the event, and add the missing-remote reason to the preflight (design D4). Verify S1, S2, S5 and S6. Oracle: after S1 the bare `backup` holds the branch at the head and `origin` holds nothing; after S6 neither bare repository holds a new ref; a push that always targets `origin` fails S1 and S2.
  Fault-injection: the push ignores `remote:` and targets `origin`, and then it passes `--force`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/push_test.exs`.

## 6. Preparation

- [ ] 6.1 Write `coding-loop/FR-216/S1`, `S2`, `S3` and `S4` first in `packages/lagrange_loop/test/lagrange/loop/prepare_test.exs` with a `mix` shim on `PATH` recording its arguments and a fixture repository whose `.githooks/commit-msg` appends a marker; red on the branch point, where the list is fixed. Then change `Worktree.prepare/1` to `prepare(path, commands)` running each with `sh -c` under `MIX_ENV=test` (design D8), have `Runner` and `Preflight.red_base/2` pass `config[:prepare]`, and grep the repository for the old failure text. Verify S1 to S4 and `worktree_test.exs` unedited. Oracle: the shim log is exactly the configured commands in order, the failing step stops the rest, and after S4 `git config core.hooksPath` is not a path under gatehouse's `priv/githooks` and the marker file exists.
  Fault-injection: `prepare/2` ignores its list and runs the fixed three, and then it runs `mix gatehouse.githooks` after the last configured command.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/prepare_test.exs`.

## 7. What waits on a person

- [ ] 7.1 {person: person/001-write-coding-loop-fr-217-s1.md} Write `coding-loop/FR-217/S1` to `S4` first (S1 is the default that now skips `person`; S2 is the old picker) in `packages/lagrange_loop/test/lagrange/loop/task_picker_test.exs` beside the existing picker tests, writing the non-ASCII prefix as Unicode escapes; red on the branch point for S1 and S3, since the default does not yet skip `person`, and green for S2 because it is the old behaviour. Then change `Tasks.runnable?/1` to `runnable?/2` taking `wait_on`, give `Tasks.open/3` the setting with the default list `["operator", "person"]` (the one default change of this draft), and pass `config[:wait_on]` from the runner and the watch's row reader (design D6). Verify S1 to S4; the existing picker scenario of `coding-loop/FR-002` has no person-marked task, so it stays unedited and green, and a grep of the existing picker tests for `person` confirms it. Oracle: the lists of runnable ids equal the scenarios' expected ids, and under the defaults a task carrying `` is not listed; a prefix matched with `String.contains?/2` instead of `starts_with?/2` skips task 1.3 and fails S3.
  Fault-injection: the default list loses `"person"`, then the prefix is matched anywhere in the text, and then a ticked task is let through when it carries a listed marker.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/task_picker_test.exs`.

## 8. Text rules

- [ ] 8.1 Write `coding-loop/FR-218/S1` and `S2` first in `packages/lagrange_loop/test/role_prompt_test.exs` beside the existing prompt tests; red on the branch point for S2. Then add the `:text` field to `RolePrompt` (design D7), rendered only when `language` is set, and pass `config[:text]` into each role's prompt builder. Verify S1, S2 and the prompt tests unedited. Oracle: with no `text:` the rendered prompt bytes equal the pre-change bytes of a recorded fixture; with a language, exactly one `Text:` line appears in each role.
  Fault-injection: the field is rendered with an empty language, and then the reviewer's prompt omits it.
  Caught-by: `packages/lagrange_loop/test/role_prompt_test.exs`.
- [ ] 8.2 Write `coding-loop/FR-218/S3` and `S4` first in `packages/lagrange_loop/test/lagrange/loop/text_rules_test.exs` over a fixture whose `commit-msg` hook rejects U+2013 and U+2014; red on the branch point. Then give `Gatehouse.OpenSpec.TaskCommit.commit/5` an optional `text:` function applied before the 72-character cut, and have `Worktree.commit_task/3` pass the hyphen filter when `dashes` is `:hyphen` (design D7), with a unit test of the option in `packages/gatehouse_openspec/test`. Verify S3, S4 and the existing task-commit tests unedited. Oracle: the committed message contains no U+2013 or U+2014 and its trailers equal the unfiltered message's; under the default the same task is rejected by the hook, so the hook is live.
  Fault-injection: the filter runs after the 72-character cut, and then it replaces the dash without the surrounding spaces.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/text_rules_test.exs`.
- [ ] 8.3 Write `coding-loop/FR-218/S5` first in `packages/gatehouse_openspec/test/claude_plugin_test.exs`; red on the branch point. Then edit the English rule in `lagrange-lane-protocol/SKILL.md` and the non-English-text rule in `lagrange-reviewer/SKILL.md` to defer to the prompt's `Text:` field, English when it is absent, keeping each file under its line ceiling. Verify S5, the `prompt_names` step of `mix precommit` and the skills' existing tests. Oracle: both files name `Text:` and the English default and hold no Cyrillic; a skill that still says "English only in every repository text" fails S5.
  Fault-injection: the lane protocol keeps the old unconditional sentence beside the new one.
  Caught-by: `packages/gatehouse_openspec/test/claude_plugin_test.exs`.

## 9. Adoption text and gates

- [ ] 9.1 Write `coding-loop/FR-212/S1`, `S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/adoption_test.exs`, extracting the first `elixir` block under "Adopt the loop in a product" and listing `Config.validate([])`'s keys; red on the branch point, where the section is absent. Then write the section in `packages/lagrange_loop/README.md` with the headings of `coding-loop/FR-212`, and update `packages/lagrange_loop/usage-rules.md` to point to it and name every key. Verify S1 to S3 and `mix precommit`'s docs link check. Oracle: the extracted skeleton loads and holds a gate, a finish gate and models; deleting one key's mention from both files fails S2.
  Fault-injection: the skeleton names a `landing:` value the config rejects, and then `usage-rules.md` drops the `wait_on` mention.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/adoption_test.exs`.
- [ ] 9.2 Run `mix openspec.id.next coding-loop --peek` and confirm `coding-loop/FR-212` to `FR-218` are still this change's, renumbering spec, contract and tasks if another change took one. Check whether `run-the-loop-the-same-on-every-host` is archived; if it is, change `coding-loop/FR-215`'s profile sentence to a MODIFIED delta of `coding-loop/FR-140` (design D5). Then run `mix gatehouse.surface`, `mix precommit`, `mix openspec.check` and `openspec validate let-a-product-run-its-own-development-through-the-loop --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
