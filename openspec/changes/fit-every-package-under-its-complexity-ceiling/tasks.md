## 1. Tools: first rows, scoped writes, and no new debt at the hand-back

- [ ] 1.1 Write `verification/FR-1145/S1` to `S3` and `verification/FR-1146/S1` to `S4` first in `packages/gatehouse/test/gatehouse/complexity_test.exs` over a fixture project with two packages and a `.gatehouse.exs`; S3 and S4 pass on `main`, the rest are red because `--package` does not exist. Then add `--package DIR` to `Mix.Tasks.Gatehouse.Complexity` and a `Complexity.write/2` that takes the directory, by design D2, leaving `write/1` as the every-package form. Verify S1 to S3 and S1 to S4. Oracle: after S1 of `FR-1146` the second package's file does not exist, and after S2 its bytes equal the bytes before; a scope that is read but then ignored writes the second file and fails S1.
  Fault-injection: `write/2` ignores its directory and writes every package, and then it exits 0 for a directory outside the glob.
  Caught-by: `packages/gatehouse/test/gatehouse/complexity_test.exs`.
- [ ] 1.2 Write `verification/FR-1149/S1` to `S6` first in `packages/gatehouse/test/gatehouse/limits_diff_test.exs` over a fixture git repository with a base commit and a head commit per scenario; red on `main`, where `--diff` does not exist. Then add `Gatehouse.Limits.worsened/2` and `--diff [--base REF]` to `mix gatehouse.limits` by design D5 (base measured from `git archive` of the touched packages' `lib` trees). Verify S1 to S6 and `verification/FR-1092/S5` and `S6` still pass. Record the command's wall time on the land-2 diff in design.md's Measurements as `MEASURED <date>`. Oracle: S3 and S4 list nothing and exit 0 while S1 lists the second module's path and exits 1; a comparison against the row alone lists the untouched package in S2 and fails it.
  Fault-injection: the base count is replaced by 0, and then the touched-file filter is dropped.
  Caught-by: `packages/gatehouse/test/gatehouse/limits_diff_test.exs`.
- [ ] 1.3 Write `coding-loop/FR-208/S1` to `S5` first in `packages/gatehouse/test/gatehouse/handback_limits_test.exs` over the fixture of 1.2 and the existing `command:` and `renumber:` options of `Gatehouse.Handback.run/2`, with a recording shim for the limits command; red on `main`. Then add the limits run after a passing whole-tree command to `Gatehouse.Handback.check/4` by design D6, as a failed step `limits` in the recorded verdict, with the message naming the two ways out. Verify S1 to S5 and `packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs`. Oracle: the verdict read back for the merged tree's hash has status `failed` and a step `limits`, and S5's shim file is empty; a limits run placed before the whole-tree command fills it and fails S5.
  Fault-injection: the limits command runs even when the whole-tree command failed, and then its exit status is ignored.
  Caught-by: `packages/gatehouse/test/gatehouse/handback_limits_test.exs`.
- [ ] 1.4 Write `coding-loop/FR-209/S1` and `S2` first in `packages/gatehouse_openspec/test/claude_plugin/limits_in_the_lane_skill_test.exs`, beside the lane skill test of `coding-loop/FR-147`; red on `main`. Then add the rule to `lagrange-lane-protocol/SKILL.md` (before "Hand-back": run `mix gatehouse.limits --diff`, clear each line by lowering the measure or by deciding the raise in the lane's change design, a raise is never the way to pass) and the line to `lagrange-reviewer/references/landing.md`. Verify S1 and S2, the `prompt_names` step of `mix precommit` and the skill's under-200-lines and no-Cyrillic checks. Oracle: removing either phrase fails its scenario; the skill stays under 200 lines.
  Fault-injection: the landing line is moved into a fenced example block, and then the skill's `mix gatehouse.limits --diff` is renamed.
  Caught-by: `packages/gatehouse_openspec/test/claude_plugin/limits_in_the_lane_skill_test.exs`.

## 2. `gatehouse`

- [ ] 2.1 Write `verification/FR-1147/S1` to `S3` first in `packages/gatehouse/test/gatehouse/claude_dir_test.exs`; red until the module exists. Then add `Gatehouse.ClaudeDir.path/1` by design D4 and make `lib/mix/tasks/gatehouse.docs_reads.ex` ask it for the directory, with a characterization of that task's output for a set and an unset variable written first. Verify S1 to S3 and the docs_reads tests. Oracle: the set case returns the variable's value untouched; a reader that expands `~` in a set value changes it and fails S2.
  Fault-injection: an empty value is returned as the directory, and then a set value is expanded.
  Caught-by: `packages/gatehouse/test/gatehouse/claude_dir_test.exs`.
- [ ] 2.2 Write `verification/FR-1148/S1` to `S3` first in `packages/gatehouse/test/gatehouse/env_surface_test.exs`; red until `Gatehouse.EnvSurface.check/1` and the README section exist. Then add the module (names from `Gatehouse.Complexity.measure/1`, table names from the README's `## Environment` section) and the table of the twelve names of design D3, with who sets each and its effect. Verify S1 to S3. Oracle: S1 runs over the real package at head and returns `:ok`; deleting any table row makes it return an error naming that variable.
  Fault-injection: the check compares counts instead of names, and then it ignores a listed name that is not read.
  Caught-by: `packages/gatehouse/test/gatehouse/env_surface_test.exs`.
- [ ] 2.3 Raise `env_vars` in `packages/gatehouse/complexity.ceiling` from 2 to 12 with the tail `# change: fit-every-package-under-its-complexity-ceiling`, as design D3 decides, and run `mix gatehouse.limits`, `mix openspec.check` and `mix precommit`. Verify the raise check passes with the tail and fails without it, and that `mix gatehouse.limits` lists no complexity row of `gatehouse`.
  {no-behavior: a decided raise of a ceiling row; `verification/FR-1093/S2` is the evidence}

## 3. `gatehouse_openspec`

- [ ] 3.1 Write a golden test first in `packages/gatehouse_openspec/test/gatehouse/open_spec/ash_sync_render_test.exs`: the rendered region for a fixture domain with two resources (attributes with function and tuple defaults, an identity, a relationship, a policy, an action with steps), asserted equal to a committed text, green on `main`. Then move the `render_*` functions of `ash_sync.ex` (the rendering half, from `render_domain/1` to the end) into `Gatehouse.OpenSpec.AshSync.Render` (`@moduledoc false`), leaving the file handling in `AshSync`, by design D1. Verify the golden, `ash_sync_test.exs` and `mix gatehouse.openspec.ash_sync --check` over the repository print no change. Oracle: `ash_sync.ex` is at most 400 lines and the regenerated `contract.md` files are byte for byte unchanged (`git status` clean).
  Fault-injection: the moved code sorts attributes by name descending, and then it drops the `_opaque (function)_` default text.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/ash_sync_render_test.exs`.
- [ ] 3.2 Write `verification/FR-1147/S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/claude_dir_reads_test.exs`; red while `hooks_check.ex` reads the variable. Then make `hooks_check.ex` (`config_dir/0`) and `sessions.ex` ask `Gatehouse.ClaudeDir.path/1`, with the existing hooks-check and sessions tests as the characterization. Verify S4 and those tests. Oracle: `Gatehouse.Complexity.measure/1` lists no environment variable for `gatehouse_openspec`; a leftover `System.get_env("CLAUDE_CONFIG_DIR")` in either file fails S4.
  Fault-injection: `hooks_check.ex` keeps its own read, and then `sessions.ex` ignores the environment it is given.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/claude_dir_reads_test.exs`.
- [ ] 3.3 Run `mix gatehouse.complexity --write --package packages/gatehouse_openspec`, commit only that file if it changed, and run `mix gatehouse.limits`. Verify no complexity row of `gatehouse_openspec` is listed.
  {no-behavior: the writer lowers a row; the limits report is the evidence}

## 4. `lagrange_admin_kit`

- [ ] 4.1 Trim the moduledocs over 15 lines until `moduledocs_over_15` is at most 3 (the four now: `LagrangeAdminKit.Endpoint` 17, `LagrangeAdminWeb.ItemAction` 18, `LagrangeAdminWeb.PromptLive` 17 and one more), moving prose by design D1. Verify `mix gatehouse.limits` lists no complexity row of the package and `mix test` in the package passes with the same count of tests. Oracle: `git diff --stat` shows only comment and doc lines changed, and `mix docs` still holds the moved text.
  {no-behavior: moduledoc text only}

## 5. `lagrange_ai`

- [ ] 5.1 Write a characterization test first for `LagrangeAi.Fake.chat/2` (47 lines) in `packages/lagrange_ai/test/lagrange_ai/fake_chat_test.exs` if the existing tests do not fail when one reply field changes, green on `main`. Then split that function into private steps until `functions_over_40` is at most 1. Verify the package's tests and that `mix gatehouse.limits` lists no complexity row of the package. Oracle: `LagrangeAi.Fake.chat/2` returns equal values for the test's inputs before and after the split.
  Fault-injection: the split drops the last message of a multi-message input.
  Caught-by: `packages/lagrange_ai/test/lagrange_ai/fake_chat_test.exs`.

## 6. `lagrange_app`

- [ ] 6.1 Write a characterization test first for the function chosen from `LagrangeApp.Probe` (`navigation/1` 41 lines is the smallest overrun) in `packages/lagrange_app/test/lagrange_app/probe_navigation_test.exs` if the existing probe tests do not fail when one of its findings changes, green on `main`. Then split it into private steps until `functions_over_40` is at most 4. Verify the package's tests and that `mix gatehouse.limits` lists no complexity row of the package. Oracle: the findings list for the test's inputs is equal before and after.
  Fault-injection: the split reports the findings in reverse order.
  Caught-by: `packages/lagrange_app/test/lagrange_app/probe_navigation_test.exs`.

## 7. `lagrange_billing`

- [ ] 7.1 Run `mix gatehouse.complexity --write --package packages/lagrange_billing`, commit the new `packages/lagrange_billing/complexity.ceiling` alone, with no tail, as design D2 says, and run `mix gatehouse.limits`. Verify no complexity row of the package is listed and that no row was typed by hand (`git diff` shows the writer's six rows).
  {no-behavior: a first row written by the tool; `verification/FR-1145/S1` is the evidence}

## 8. `lagrange_engine`

- [ ] 8.1 Find the behaviours among the nine whose only implementer sits in the same package and has no seam outside it (`Lagrange.Engine.Observed`, `Lagrange.Engine.Port.AgentRuns`, `Lagrange.Engine.Prompt.Fragments`, `Lagrange.Engine.Roles.Role` are the candidates; the ports whose implementer lives in `lagrange_model_access` stay). Write a characterization test first for the callers of one of them if the existing tests would not fail when its output changes, green on `main`. Then inline that behaviour (drop the `@callback`s and `@behaviour`, call the module directly) until `single_impl_behaviours` is at most 8. Verify the package's tests, `mix gatehouse.surface` (no public change, or the tier of the removed behaviour is `:internal`) and `mix gatehouse.limits`. Oracle: the callers' tests give the same results and the `@behaviour` line is gone.
  Fault-injection: the inlined call returns the default role's options for every role.
  Caught-by: the characterization test written for the chosen behaviour, in `packages/lagrange_engine/test`.
- [ ] 8.2 Raise `config_keys` in `packages/lagrange_engine/complexity.ceiling` from 0 to 1 with the tail `# change: fit-every-package-under-its-complexity-ceiling`, as design D3 decides, and run `mix openspec.check` and `mix gatehouse.limits`. Verify neither lists the package.
  {no-behavior: a decided raise of a ceiling row}

## 9. `lagrange_gen`

- [ ] 9.1 Write characterization tests first for the functions chosen from `LagrangeGen.Accounts` (`new_files/4` 54, `edits/2` 49, `gated/4` 45) and `LagrangeGen.RecordPages` (the one over 40), in `packages/lagrange_gen/test/lagrange_gen/split_functions_test.exs`: the generated edit lists for fixed inputs, green on `main` unless the existing generator tests already fail when an edit changes. Then split four functions into private steps until `functions_over_40` is at most 7. Verify the package's tests and that `mix gatehouse.limits` lists no function row of the package. Oracle: the edit lists are equal before and after.
  Fault-injection: a split step drops the `config/config.exs` insert.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/split_functions_test.exs`.
- [ ] 9.2 Raise `config_keys` in `packages/lagrange_gen/complexity.ceiling` from 0 to 1 with the tail `# change: fit-every-package-under-its-complexity-ceiling`, as design D3 decides, and run `mix openspec.check` and `mix gatehouse.limits`. Verify neither lists the package.
  {no-behavior: a decided raise of a ceiling row}

## 10. `lagrange_host`

- [ ] 10.1 Write a characterization test first for `LagrangeHost.Playbook` (562 lines) in `packages/lagrange_host/test/lagrange_host/playbook_golden_test.exs`: the argument list and environment it builds for the inputs the existing tests use, asserted equal to committed text, green on `main`. Then split the module along its two or three cohesive halves into internal modules by design D1 until no module is over 400 lines. Verify the golden and the package's tests. Oracle: the golden is byte for byte unchanged; `LagrangeHost.Playbook` keeps its public functions.
  Fault-injection: a moved function builds `LAGRANGE_REPO_ROOT` from the wrong variable.
  Caught-by: `packages/lagrange_host/test/lagrange_host/playbook_golden_test.exs`.
- [ ] 10.2 Write characterization tests first for the six functions over 40 lines (`Mix.Tasks.Host.Converge.run/2` 69, `Mix.Tasks.Host.Deploy.run/2` 43, `Mix.Tasks.Host.Deploy.deploy/6` 41 and three more in the other `host.*` tasks), as the printed output and exit status for fixed arguments with the playbook and shell seams stubbed, in `packages/lagrange_host/test/mix/tasks/host_tasks_golden_test.exs`, green on `main`. Then split each into private steps until `functions_over_40` is 0. Verify the golden and the package's tests. Oracle: the printed lines are equal before and after.
  Fault-injection: a split step prints its line before the one it used to follow.
  Caught-by: `packages/lagrange_host/test/mix/tasks/host_tasks_golden_test.exs`.
- [ ] 10.3 Trim the five moduledocs over 15 lines (`LagrangeHost`, `LagrangeHost.Playbook`, `Mix.Tasks.Host.Converge`, `Mix.Tasks.Host.Deploy` and one more) by design D1 until `moduledocs_over_15` is 0. Verify `mix gatehouse.limits` lists no moduledoc row of the package and the package's tests pass.
  {no-behavior: moduledoc text only}
- [ ] 10.4 Raise `env_vars` in `packages/lagrange_host/complexity.ceiling` from 0 to 2 with the tail `# change: fit-every-package-under-its-complexity-ceiling`, as design D3 decides (`LAGRANGE_PATH`, `LAGRANGE_SERVICES_FILE`), then run `mix gatehouse.complexity --write --package packages/lagrange_host`, `mix openspec.check` and `mix gatehouse.limits`. Verify no complexity row of the package is listed.
  {no-behavior: a decided raise of a ceiling row}

## 11. `lagrange_hosting`

- [ ] 11.1 Run `mix gatehouse.complexity --write --package packages/lagrange_hosting`, commit the new `packages/lagrange_hosting/complexity.ceiling` alone, with no tail, as design D2 says, and run `mix gatehouse.limits`. Verify no complexity row of the package is listed and that no row was typed by hand.
  {no-behavior: a first row written by the tool; `verification/FR-1145/S1` is the evidence}

## 12. `lagrange_kernel`

- [ ] 12.1 Write characterization tests first for the three functions to split (`Lagrange.Platform.Repo.__using__/1` 50, `Lagrange.Product.Upgrade.leave_out_defaults/2` 43 and one more of the four over 40; `Lagrange.Platform.Kernel.config_keys/0`, a declarative list, stays) in `packages/lagrange_kernel/test/lagrange/split_functions_test.exs`: for the macro, the functions a module using it defines; for the others, input to output pairs; green on `main` unless existing tests already fail on a changed output. Then split them into private steps until `functions_over_40` is at most 1. Verify the package's tests and that `mix gatehouse.limits` lists no complexity row of the package. Oracle: the pairs are equal before and after; the macro still defines the same functions.
  Fault-injection: `leave_out_defaults/2` keeps a default it used to drop.
  Caught-by: `packages/lagrange_kernel/test/lagrange/split_functions_test.exs`.

## 13. `lagrange_loop` (after group 2)

- [ ] 13.1 Make `lib/lagrange/loop/skills.ex` (`config_dir/0`) ask `Gatehouse.ClaudeDir.path/1`, with a characterization test first in `packages/lagrange_loop/test/lagrange/loop/skills_config_dir_test.exs` for the set and unset cases (green on `main`) and one for the empty case that states the new answer (red on `main`, by design D4). Verify the test and the package's skills tests. Oracle: `Gatehouse.Complexity.measure/1` lists `LAGRANGE_LOOP_DATABASE_URL` alone for the package.
  Fault-injection: `config_dir/0` keeps `System.get_env("CLAUDE_CONFIG_DIR") ||`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/skills_config_dir_test.exs`.
- [ ] 13.2 Run `mix gatehouse.complexity --write --package packages/lagrange_loop`, commit the new `packages/lagrange_loop/complexity.ceiling` alone, with no tail, as design D2 says, and run `mix gatehouse.limits`. Verify no complexity row of the package is listed, that `env_vars` reads 1 and that no row was typed by hand.
  {no-behavior: a first row written by the tool; `verification/FR-1145/S1` is the evidence}

## 14. `lagrange_model_access`

- [ ] 14.1 Write characterization tests first for two of the four functions over 40 lines (`Lagrange.ModelAccess.Api.loop/4` 49 and `replied/2` 42 are the smallest overruns) in `packages/lagrange_model_access/test/lagrange/model_access/api_split_test.exs`, as the reply and the calls made with the provider stubbed, green on `main` unless the existing API tests already fail on a changed reply. Then split them into private steps until `functions_over_40` is at most 2. Verify the package's tests and `mix gatehouse.limits`. Oracle: the reply and the recorded provider calls are equal before and after.
  Fault-injection: the split loop stops one turn early.
  Caught-by: `packages/lagrange_model_access/test/lagrange/model_access/api_split_test.exs`.
- [ ] 14.2 Trim two of the eleven moduledocs over 15 lines (`Lagrange.ModelAccess.Api` 25 is the longest) by design D1 until `moduledocs_over_15` is at most 9. Verify `mix gatehouse.limits` lists no complexity row of the package and the tests pass.
  {no-behavior: moduledoc text only}

## 15. `lagrange_site`

- [ ] 15.1 Bring `LagrangeFonts.FontLicence` and `LagrangeFonts.Fonts` (both 401 lines) to 400 or fewer by moving one block of data or one function to a sibling module, with a golden test first in `packages/lagrange_site/test/lagrange_fonts/fonts_golden_test.exs` over what each module returns, green on `main`. Verify the golden and the package's tests. Oracle: both modules are at most 400 lines and the returned values are equal.
  Fault-injection: the moved block loses its last entry.
  Caught-by: `packages/lagrange_site/test/lagrange_fonts/fonts_golden_test.exs`.
- [ ] 15.2 Raise `config_keys` in `packages/lagrange_site/complexity.ceiling` from 0 to 1 with the tail `# change: fit-every-package-under-its-complexity-ceiling`, as design D3 decides, and run `mix gatehouse.complexity --write --package packages/lagrange_site` (which must keep the raised row), `mix openspec.check` and `mix gatehouse.limits`. Verify no complexity row of the package is listed.
  {no-behavior: a decided raise of a ceiling row}

## 16. `lagrange_storage`

- [ ] 16.1 Run `mix gatehouse.complexity --write --package packages/lagrange_storage`, commit the new `packages/lagrange_storage/complexity.ceiling` alone, with no tail, as design D2 says, and run `mix gatehouse.limits`. Verify no complexity row of the package is listed and that no row was typed by hand.
  {no-behavior: a first row written by the tool; `verification/FR-1145/S1` is the evidence}

## 17. `lagrange_test_kit`

- [ ] 17.1 Write a characterization test first for `LagrangeTestKit.start/1` (45 lines) in `packages/lagrange_test_kit/test/lagrange_test_kit/start_split_test.exs` if the existing tests would not fail when one of its steps is skipped, green on `main`. Then split it into private steps until `functions_over_40` is at most 2. Verify the package's tests and `mix gatehouse.limits`. Oracle: the steps run in the same order, recorded by the stubbed seams.
  Fault-injection: the split runs the logger step before the database step.
  Caught-by: `packages/lagrange_test_kit/test/lagrange_test_kit/start_split_test.exs`.
- [ ] 17.2 Trim `LagrangeTestKit.ScenarioReport` (24) or `LagrangeTestKit.TenantIsolation` (21) by design D1 until `moduledocs_over_15` is at most 1. Verify `mix gatehouse.limits` lists no moduledoc row of the package and the tests pass.
  {no-behavior: moduledoc text only}
- [ ] 17.3 Raise `config_keys` from 2 to 3 and `env_vars` from 4 to 5 in `packages/lagrange_test_kit/complexity.ceiling` with the tail `# change: fit-every-package-under-its-complexity-ceiling` on each, as design D3 decides, and run `mix openspec.check` and `mix gatehouse.limits`. Verify no complexity row of the package is listed.
  {no-behavior: a decided raise of two ceiling rows}

## 18. `lagrange_web_kit`

- [ ] 18.1 Write characterization tests first for two of the ten functions over 40 lines (`LagrangeWeb.Screen.Dsl.Check.transform/1` 52 and `LagrangeWeb.Shell.Router.lagrange_screens/1` 59 are candidates) in `packages/lagrange_web_kit/test/lagrange_web/split_functions_test.exs`: for the transformer, the DSL state it yields for a fixture screen; for the router macro, the routes a fixture router defines; green on `main` unless existing tests already fail on a change. Then split them into private steps until `functions_over_40` is at most 8. Verify the package's tests and `mix gatehouse.limits`. Oracle: the DSL state and the route table are equal before and after.
  Fault-injection: a split step registers a route under the wrong scope.
  Caught-by: `packages/lagrange_web_kit/test/lagrange_web/split_functions_test.exs`.
- [ ] 18.2 Trim five moduledocs over 15 lines (`LagrangeWeb.Plugs.BindOrganization` 21, `LagrangeWeb.Auth.IdentityForm` 17, `LagrangeWeb` 18 and two more) by design D1 until `moduledocs_over_15` is at most 48. Verify `mix gatehouse.limits` lists no complexity row of the package and the tests pass.
  {no-behavior: moduledoc text only}

## 19. `live_optimistic`

- [ ] 19.1 Run `mix gatehouse.complexity --write --package packages/live_optimistic`, commit the new `packages/live_optimistic/complexity.ceiling` alone, with no tail, as design D2 says, and run `mix gatehouse.limits`. Verify no complexity row of the package is listed and that no row was typed by hand.
  {no-behavior: a first row written by the tool; `verification/FR-1145/S1` is the evidence}

## 20. The whole tree

- [ ] 20.1 Run `mix gatehouse.limits` over the repository and `mix gatehouse.limits --diff --base main`. Verify the first lists no complexity row of any package and the second prints `limits: no limit got worse`; then run `mix gatehouse.complexity --write`, confirm it writes nothing that raises a row, and run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate fit-every-package-under-its-complexity-ceiling --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
- [ ] 20.2 For each of the five first rows of design D2, write a draft change that pays the package down with its own task groups, starting with `lagrange_loop` (`Runner` 1553 lines, 20 functions over 40), then `lagrange_billing` (`Subscriptions` 1069), `lagrange_storage` (`Objects` 963), `lagrange_hosting` (13 modules over 400 and 74 moduledocs over 15) and `live_optimistic`, reserving ids with `mix gatehouse.openspec.id_next` and naming this change as their dependency. Verify `openspec validate <each> --strict`.
  {no-behavior: drafts of later changes; no code}
