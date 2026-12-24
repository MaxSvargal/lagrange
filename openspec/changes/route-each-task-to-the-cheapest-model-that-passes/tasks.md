## 1. The class entries and the command

- [ ] 1.1 Write `coding-loop/FR-200/S1`, `S6` and `S7` first over fixture settings, then accept `radii: []` in the class entry schema without changing `coding-loop/FR-165`'s other rules, add the six dispatch class names, `route: [dispatch_arms:]` with its validation, and `mix lagrange.loop dispatch CLASS` for an unrouted class and a refusal of an unknown one; verify S1, S6 and S7 and that `coding-loop/FR-165/S1` to `S4` still pass. Oracle: treating an empty `radii:` as "use the default radii" passes S2 later and fails S1, where the `coupled` task must stay on its radius's entry; refusing an unrouted class instead of printing the line fails S6.
- [ ] 1.2 Write `coding-loop/FR-200/S2` to `S5` and `S8` first over fixture events, then build the dispatch cell and its arms, call `Lagrange.Loop.Route.choose/2`, print the arm with its step and effort, append the `dispatch_choice` event, and handle `--radius critical`; verify S2 to S5 and S8. Oracle: reading the entry's model and skipping the choice passes S2 and fails S3; letting `critical` explore passes S3 and fails S5; computing the choice from a clock instead of the recorded events passes S2 and fails S8.
- [ ] 1.3 Write `coding-loop/FR-200/S9` first as a settings test, then add the `merge`, `draft` and `gate_fix` entries with `radii: []` to the repository's loop settings (starting guesses, see the design); verify S9. Oracle: adding a `review` entry fails S9.
  Blocked: needs `route-each-task-by-its-tier` and `route-turns-by-measured-results` on the tree (tasks 1.x of each).

## 2. The warning

- [ ] 2.1 Write `coding-loop/FR-201/S1` to `S8` first through the plugin test harness with fixture hook inputs and an exported settings copy, then add `dispatch-model.sh` (the class marker, the arm check against the exported entries and arms, the three `dispatch_warned` kinds, exit 0 on any error, `dispatch: [warn: false]`), the settings export of the entries and arms in `session-start.sh`, and the hook's entry in `hooks/hooks.json`; verify S1 to S8 and that `claude_plugin_test.exs` still passes. Oracle: a hook that prints `permissionDecision: deny` for a missing model passes S1 and fails S6; warning for a class with no entry passes S1 and fails S5; storing the description in the event passes S2 and fails S7. {tier: standard}
- [ ] 2.2 Write `coding-loop/FR-201/S9` first in the plugin test, then add the marker, the command and the warning rule to the orchestrator skill's `SKILL.md` and `references/lanes.md`, keeping `SKILL.md` under 300 lines, and extend `ops/test/orchestrator_skill_names_test.exs`; verify S9 and `coding-loop/FR-120/S1` to `S3`. Oracle: naming `gate-fix` in the skill and `gate_fix` in the settings passes S9's marker check and fails the name check. {tier: standard}

## 3. The record

- [ ] 3.1 Write `coding-loop/FR-202/S1` to `S3` and `S6` first with fixture parent and subagent transcripts, then extend the session ingest with the class read from the spawning tool use and the derived outcome, storing no description text; verify S1 to S3 and S6, and that `coding-loop/FR-168/S1` to `S5` still pass. Oracle: storing the whole description passes S1's class assertion and fails its absence assertion; deriving the outcome from the last message alone passes S2's failed case and fails its resumed case.
- [ ] 3.2 Write `coding-loop/FR-202/S4` and `S5` first, then add `mix gatehouse.dispatch.mark` with the five reason keys, the latest-mark rule in the one reader every report uses, and the refusal of free text; verify S4 and S5. Oracle: letting the first mark win passes S4's `rework` and fails its `failed`; checking the reason keys in the task but not in the reader passes S5 and lets a hand-written event with free text reach a report, so S5 also reads an event written without the task.

## 4. The table

- [ ] 4.1 Write `coding-loop/FR-203/S1` to `S3` first over a fixture events file, then make `Lagrange.Loop.Route` read classified `agent_usage` events with an outcome as finished tasks of the dispatch cell, charged their weighted tokens; verify S1 to S3. Oracle: dividing the spend by all tasks instead of accepted ones passes S1 and fails S2; counting an agent with no outcome passes S1 and fails S3.
- [ ] 4.2 Write `coding-loop/FR-203/S4` to `S6` first, then show the dispatch cells in `status`, `metrics --json` and the `metrics` tool from the one function, with `-` for repairs and reviewer rejections, and make a later mark change the table; verify S4 to S6 and that `coding-loop/FR-174/S1` and `S2` still pass. Oracle: formatting the dispatch row in `status` apart from the `metrics` function passes S4 and fails S5.
  Blocked: needs `route-turns-by-measured-results` on the tree (its tasks for `coding-loop/FR-172` to `FR-174`).

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate route-each-task-to-the-cheapest-model-that-passes --strict`; verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
