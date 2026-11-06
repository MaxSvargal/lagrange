## 1. The table and the dispatch command

- [ ] 1.1 Write `coding-loop/FR-200/S1`, `S6` and `S7` first over fixture tables and a fixture events file, then add `Gatehouse.OpenSpec.Dispatch` (the built-in rows, the table parser with line-numbered errors, the class check) and `mix gatehouse.dispatch CLASS` with the trial counter over `dispatch_choice` events and the `dispatch: [...]` settings keys with their validation; verify S1, S6 and S7. Oracle: counting trials from the number of table rows instead of from the events passes S6's first four runs and fails the eighth; building the built-in rows only when the file is empty, not when it is absent, passes S7 and fails S1.
- [ ] 1.2 Write `coding-loop/FR-200/S2` to `S5` first through the plugin test harness with fixture hook inputs, then add `dispatch-model.sh` (the class and override markers, the tier comparison from the exported settings, the deny line with the fix, the `unclassified`, `override` and `unranked` counts, exit 0 on any error) and its `PreToolUse` entry in `hooks/hooks.json`; verify S2 to S5 and that `claude_plugin_test.exs` still passes. Oracle: comparing models as strings instead of by tier position passes S2's `opus` and fails its `haiku`; a hook that denies an unlisted model passes S2 and fails S5.

## 2. The record

- [ ] 2.1 Write `coding-loop/FR-201/S1` to `S3` and `S6` first with fixture parent and subagent transcripts, then extend the session ingest with the class and override read from the spawning tool use, the duration, and the derived outcome, storing no description text; verify S1 to S3 and S6, and that `coding-loop/FR-168/S1` to `S5` still pass. Oracle: storing the whole description passes S1's assertions on the class and fails its last one, the absence of the description text from the file; deriving the outcome from the last message alone passes S2's failed case and fails its resumed case.
- [ ] 2.2 Write `coding-loop/FR-201/S4` and `S5` first, then add `mix gatehouse.dispatch.mark` with the five reason keys, the latest-mark rule in the one reader every report uses, and the refusal of free text; verify S4 and S5. Oracle: letting the first mark win passes S4's `rework` and fails its `failed`; a reason key list checked in the task but not in the reader passes S5 and lets a hand-written event with free text reach a report, so S5 also reads an event written without the task.

## 3. The review

- [ ] 3.1 Write `coding-loop/FR-202/S1` to `S6` and `S9` first over fixture events, tables and settings, then add `mix gatehouse.dispatch.review` (the window, the per-tier figures, list-price USD with the price date, the four rules in their order, the `n of min_sample` line, the `review` exclusion); verify S1 to S6 and S9. Oracle: checking `trial` before `up` passes S1 and fails S4, where a class with rework must not be offered a cheaper tier; computing the shares over all events instead of the window passes S1 and fails S2 once a fixture adds old rows; reading the clock inside the review passes S1 and fails S9.
- [ ] 3.2 Write `coding-loop/FR-202/S7` and `S8` first over a clean fixture repository, then add `--write` (the maintenance draft with `.openspec.yaml`, `proposal.md`, `tasks.md` and `routing-move.tsv`, the per-class and per-run caps, the open-draft suppression); verify S7 and S8. Oracle: writing a `specs/` directory or a contract passes S7's file list and fails its "no specs, no contract" assertion; applying the per-run cap before the open-draft suppression passes S8 for two classes and fails it for the class with an open draft.

## 4. The apply and the guard

- [ ] 4.1 Write `coding-loop/FR-203/S1` to `S5` first over a fixture repository, then add `mix gatehouse.dispatch.apply` (the move file, the status check, the stale-`from` check, the actor refusal, the one-row rewrite, the `routing_changed` event) and assert that no other task, hook or ingest writes the table; verify S1 to S5. Oracle: rewriting the whole table from the built-in rows passes S1 for the changed row and fails its other-rows assertion when a fixture row differs from the built-ins; checking the actor in the task and not in the library function passes S4 through the task and lets a library caller write, so S4 also calls the function.
- [ ] 4.2 Write `coding-loop/FR-203/S6` first through the plugin test harness, then add `ops/routing.tsv` to the contract guard's protected paths and name `mix gatehouse.dispatch.apply` in its denial; verify S6. Oracle: protecting the path only for the `Write` tool passes S6's write and fails an `Edit` of the same path, so S6 runs both.

## 5. The skill

- [ ] 5.1 Write `coding-loop/FR-200/S8` first in the plugin test, then add the marker, the table command and the override keys to the orchestrator skill's `SKILL.md` and `references/lanes.md`, keeping `SKILL.md` under 300 lines, and extend `ops/test/orchestrator_skill_names_test.exs` so the class names in the skill are the table's; verify S8 and `coding-loop/FR-120/S1` to `S3`. Oracle: naming `gate-fix` in the skill and `gate_fix` in the table passes S8's marker check and fails the name check.

## 6. Gates

- [ ] 6.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate route-each-task-to-the-cheapest-model-that-passes --strict`; verify each exits 0.
  {no-behavior: gate runs; no logic}
