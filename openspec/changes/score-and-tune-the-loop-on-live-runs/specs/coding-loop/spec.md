## ADDED Requirements

### Requirement: `coding-loop/FR-2190` - live stand runs are opt-in and stop at their budget

`mix lagrange.stand run SCENARIO --live --budget USD` SHALL play the catalog scenario through the real agent adapter with the configured model table and the same liveness check and expected end as the scripted run. It SHALL refuse to start without both `--live` and `--budget`, when a model of the table has no price, or when `CLAUDE_CONFIG_DIR` names a loop account. It SHALL halt the session at the call whose price takes the run's spend past the budget, and report `budget`. Tests that run live SHALL carry the tag `:live`, which every suite excludes unless asked.

#### Scenario: a live run without a budget is refused {#coding-loop/FR-2190/S1}
- **GIVEN** no `--budget`
- **WHEN** `mix lagrange.stand run limit_refused --live` runs
- **THEN** it exits non-zero naming `--budget` and no agent process starts

#### Scenario: the run halts at the call that crosses the budget {#coding-loop/FR-2190/S2}
- **GIVEN** a stubbed adapter whose calls cost 0.40 each and a budget of 1.00
- **WHEN** the live run plays
- **THEN** the session halts on the third call and the report says `budget` with spend 1.20

### Requirement: `coding-loop/FR-2191` - one score for every stand and real run

`mix lagrange.stand report` SHALL score each run from the loop's store: outcome, turns, tokens and dollars per model, wall time, review send-backs, surviving mutants and liveness failures, with its source `stand:<scenario>` or `host:<loop>`. It SHALL filter by scenario, window and setting variant, compare two groups side by side with each figure's change, and mark a group of fewer than 5 runs `too few`.

#### Scenario: two variants are compared with their sizes {#coding-loop/FR-2191/S1}
- **GIVEN** 6 recorded runs with `coder_effort=medium` and 6 with `coder_effort=high`
- **WHEN** `report --compare coder_effort` runs
- **THEN** it prints both groups with their sizes, dollars per landed task and send-backs, and the change of each figure

### Requirement: `coding-loop/FR-2192` - a tuning keeps or reverts itself by its guard

`mix lagrange.stand tune KEY=VALUE --guard METRIC<=LIMIT [--runs N]` SHALL set the loop setting, which the next turn reads, and record a `tuning` event with the old value, the guard, `N` (default 10) and the baseline score. After each run that read the new value, the health pass SHALL check the guard. On a breach it SHALL restore the old value, record `tuning_reverted` and raise the finding `tuning:<key>`. After `N` runs within the guard it SHALL record `tuning_kept`. A key SHALL have at most one open tuning.

#### Scenario: a breached guard restores the old value {#coding-loop/FR-2192/S1}
- **GIVEN** a tuning of `coder_effort=low` with guard `sendbacks_per_change<=0.5`
- **WHEN** a run after it records 2 send-backs on 1 change
- **THEN** the setting is back to its old value, `tuning_reverted` is recorded and `tuning:coder_effort` is raised

#### Scenario: a tuning within its guard is kept after N runs {#coding-loop/FR-2192/S2}
- **GIVEN** a tuning with `--runs 3` and a guard none of 3 runs breaches
- **WHEN** the third run ends
- **THEN** `tuning_kept` is recorded and the new value stays
