## Why

Owner, 2026-12-09 (translated): a stand "to judge the quality and efficiency of the work ... and, preferably hot, tune the system. Not only synthetic runs but real ones, where the lagrange orchestrator agent must have the tools and know how to work with them ... possible to run spending real money and test the real behaviour of the models."

`prove-no-run-stalls-on-the-simulation-stand` gives scripted scenarios that cost nothing. They prove the loop's code, not the models: today's tier routing, effort and prompts were judged by one manual run on RESHER 231 (2026-12-09), read by hand. Nothing scores a run the same way twice, compares two settings, or rolls back a setting that made things worse. Real loop runs on the hosts write every figure needed (`packages/lagrange_loop/lib/lagrange/loop/store/task_run.ex:1`, `Store.TaskRun`, `Store.Event`, the price table of `price-each-call-by-its-model`), but nobody reads them as a score.

## What Changes

- **`coding-loop/FR-2182`: live stand runs, opt-in, under a budget.** `mix lagrange.stand run SCENARIO --live --budget USD` plays a catalog scenario on the real agent CLI with the configured model table.
  - Live runs are refused without both flags.
  - A live run uses the account of `CLAUDE_CONFIG_DIR` and never a loop account.
  - It stops at the first call that takes spend past the budget.
  - Live tests carry the tag `:live`, which every suite excludes by default.
- **`coding-loop/FR-2183`: one score for every run, stand or real.** `mix lagrange.stand report` scores runs from the store:
  - outcome;
  - turns;
  - tokens and dollars per model;
  - wall time;
  - review send-backs;
  - surviving mutants;
  - liveness failures.

  It filters by scenario, by window (real host runs) or by setting variant, and compares two groups side by side with each figure's change.
- **`coding-loop/FR-2184`: hot tuning with a guard and automatic rollback.** `mix lagrange.stand tune KEY=VALUE --guard METRIC<=LIMIT --runs N` changes a loop setting, which the next turn reads, and records a tuning row with the baseline score.
  - After `N` runs that read the new value, it compares the score with the baseline.
  - A guard breach restores the old value and raises the finding `tuning:<key>`.
  - The orchestrator skill gets a reference page for these three commands.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2182`, `coding-loop/FR-2183`, `coding-loop/FR-2184` (added).

## Non-Goals

- An eval of models outside the loop. The score is per loop run, on loop tasks.
- Tuning keys outside the loop's settings (`Store.Setting`) and the model table. `.gatehouse.exs` changes stay commits.
- Spending without a budget. No default budget exists.

## Metric

- `dollars_per_landed_task`: dollars of all turns of runs that landed, divided by their tasks, over 14 days of real runs on the hosts.
  - Baseline: the first report after landing, over the 14 days before it.
  - Target: down 20% within 30 days of tuning.
  - Guards: review send-backs per change rise by at most 10%, and `stand_scenarios_ending_in_a_stall` stays 0.

## Impact

- `packages/lagrange_loop/lib/mix/tasks/lagrange.stand.ex`: `--live`, `report` and `tune`.
- `packages/lagrange_loop/lib/lagrange/loop/stand/score.ex` and `tuning.ex` (new); `Store.Setting` read at turn start in `packages/lagrange_loop/lib/lagrange/loop/runner.ex`.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/stand.md` (new) and a pointer in that skill's `SKILL.md`.
- Products: none has to change. A product runs live scenarios against its own repository in dev.
