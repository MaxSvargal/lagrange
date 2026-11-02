## 1. The gate step

- [x] 1.1 Add `Gatehouse.UsageRules.check/1` and `Gatehouse.Steps.step(:usage_rules)`. Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/usage_rules_test.exs`.
- [x] 1.2 Run the real step against a copy of a product tree, once in step and once with a page changed, with `MIX_ENV=test` exported, and measure it. Verify: the step passes and then fails naming the fix, and the numbers are in `design.md`.

## 2. Keeping it current

- [x] 2.1 Run the sync from `mix lagrange.upgrade` before `precommit`. Verify: `platform/FR-075/S3` and `S4` in `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs`.
- [x] 2.2 Name the step in the install's default gates and delete the hand-rerun sentence. Verify: `verification/FR-990/S5` in `packages/lagrange_gen/test/mix/lagrange_gen_install_test.exs`.
- [x] 2.3 Run `mix lagrange.upgrade` for real between two local refs in the product copy. Verify: the skill changes with the rule that changed and the gate after it passes.

## 3. The sources

- [x] 3.1 Correct the drift in `lagrange_kernel`, `lagrange_web_kit` and `lagrange_test_kit`, and add the pointer at `mix usage_rules.docs` and the DSL cheat sheets. Verify: a sync at this branch in the product copy shows the corrected titles, and the pointer's command and path both resolve there.
- [x] 3.2 Remove the `search_docs` advice from `docs/agents/conventions.md`, and settle whether the skill's `search_docs` section can be turned off. Verify: the answer and its evidence are in `design.md`.
