## 1. Windows

- [x] 1.1 `loop: [orchestrator: [window: [tokens:], runway_hours:, objectives:]]` in `Lagrange.Loop.Config`, defaults 200000, 4 and `[item_age_minutes: 10, runway_low_minutes: 0]`, `nil` or `[]` for off (`coding-loop/FR-753`, `coding-loop/FR-755`, `coding-loop/FR-757`).
  Fault-injection: the default window size set to 100000.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/orchestrator_window_test.exs`.
- [x] 1.2 `window open` and `window --check` in `Lagrange.Loop.Orchestrator`, the `window` command and MCP tool, the `window_opened` event with the opening size and each repository's last runway (`coding-loop/FR-753`).
  Fault-injection: `window open` records the last window's number again.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/orchestrator_window_test.exs`.
- [x] 1.3 The window trigger in `orchestrator-handoff.sh`, once per window, from the exported settings (`coding-loop/FR-753`).
  Fault-injection: the once-per-window marker dropped from both window triggers.
  Caught-by: `packages/gatehouse_openspec/test/claude_plugin_orchestrator_handoff_test.exs`.

## 2. Review

- [x] 2.1 `window close`: the figures, the runway at open beside the closed task-hours, the asleep count read from the count file, the `window_closed` event, the next window, the actor refusal (`coding-loop/FR-754`). Before 3.1 lands the runway figures print as unknown.
  Fault-injection: the actor refusal of `window close` removed.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/orchestrator_window_test.exs`.
- [x] 2.2 The brief's window line and last figures in the plan section, with the `reliability` mark and its objective (`coding-loop/FR-754`, `coding-loop/FR-757`).
  Fault-injection: the window lines dropped from the brief's plan section.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/orchestrator_window_test.exs`.
- [x] 2.3 The paired figures (reverts and send-backs beside landings), open changes, busy lanes, median change hours, drafts followed up, the objectives and the `reliability` mark on the next window (`coding-loop/FR-757`). Read reverts and send-backs from the events the loop records; where an event is missing, print the figure as unknown and file the gap as a draft.
  Fault-injection: reverted landings counted as 0.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/orchestrator_window_test.exs`.

## 3. Runway

- [x] 3.1 The runway per repository in `Lagrange.Loop.Watch` and the `runway` item in `Lagrange.Loop.Inbox`, per kind where declared, closing after 10 minutes at or above the setting (`coding-loop/FR-755`).
  Fault-injection: the 10-minute calm period set to 0.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/runway_test.exs`.

## 4. Skill

- [x] 4.1 `SKILL.md`, `references/handoff.md`, `references/tools.md`: the window cycle, the runway item, the background wait as the last act of a loop-mode turn, an outcome per plan entry, what is most likely to stop each stream, the priority 1 and 2 limit over the weekly pace; replace line 92's "With no background commands, wait between turns" (`coding-loop/FR-756`). After `hand-the-orchestrator-to-a-fresh-session` task 8.1, whose skill rules it builds on.
  Fault-injection: the priority 1 and 2 limit dropped from `SKILL.md`.
  Caught-by: `ops/test/orchestrator_skill_names_test.exs`.
- [x] 4.2 The wait marker in `Lagrange.Loop.Inbox` (written at the start of `--wait`, removed on exit), the `Stop` hook script and its `hooks.json` entry, the count file; tests for `coding-loop/FR-756/S2`, `S3`, `S4` in the plugin hook test and the inbox test (`coding-loop/FR-756`).
  Fault-injection: the wait keeps its marker on exit; the Stop hook ignores a live marker.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/inbox_wait_marker_test.exs`, `packages/gatehouse_openspec/test/claude_plugin_orchestrator_stop_test.exs`.
- [x] 4.3 `ops/test/orchestrator_skill_names_test.exs` lists `window` (`coding-loop/FR-756`).
  Fault-injection: the `window` row removed from `references/tools.md`.
  Caught-by: `ops/test/orchestrator_skill_names_test.exs`.
- [x] 4.4 Three cases in the skill's `evals/evals.json`: a `runway` item arrives (expect `plan` entries with outcomes and the person's questions in the same turn); `due: window` (expect `window close` with a note, a draft or lesson per miss, a new plan, no hand-off); a turn about to end (expect a background `inbox --for orchestrator --wait`).
  Fault-injection: none run; the cases are eval data no test executes.
  Caught-by: none.
