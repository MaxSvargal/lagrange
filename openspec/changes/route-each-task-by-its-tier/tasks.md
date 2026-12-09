## 1. Supersede the class change

- [ ] 1.1 {no-behavior: removes a superseded change; no logic} {tier: mechanical} {tokens: 8000} Remove `openspec/changes/pick-the-model-and-effort-by-task-class/` and repoint the citations in `openspec/changes/keep-loop-agents-silent-until-the-handoff/`, `openspec/changes/record-agent-work-in-one-event-shape/design.md` and `openspec/changes/report-cost-speed-and-quality-each-week/` to `route-each-task-by-its-tier`.
  Verify: `mix openspec.check` green.

## 2. The marker and its assignment (`verification/FR-9144`, `verification/FR-9145`)

- [ ] 2.1 {tier: standard} {tokens: 30000} Write `verification/FR-9144/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/task_tier_test.exs`; then add `tiers:` to the defaults of `packages/gatehouse_openspec/lib/gatehouse/open_spec.ex`, the unknown-tier finding to the tree check and the `:tier` warning to `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex -- the tier list read from the defaults, not the settings.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_tier_test.exs -- `verification/FR-9144/S2` (`deep` not reported).
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/task_tier_test.exs` green.
- [ ] 2.2 {tier: standard} {tokens: 40000} Write `verification/FR-9145/S1` and `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/task_tier_test.exs` and `S2` in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_tier_test.exs`; then add `Gatehouse.OpenSpec.Tier` (`assign/2`, `write/2`), call it from `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex` before the commit, and add `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.tier.ex`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/tier.ex -- an existing `{tier:}` marker replaced by the rule's.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_tier_test.exs -- `verification/FR-9145/S1` (2.2 becomes `standard`).
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/task_tier_test.exs test/gatehouse/open_spec/approve_tier_test.exs` green.

## 3. The loop routes by tier (`coding-loop/FR-2157` to `coding-loop/FR-2159`)

- [ ] 3.1 {tier: deep} {tokens: 60000} Write `coding-loop/FR-2157/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/tier_route_test.exs`; then add the `tiers:` table and its defaults to `packages/lagrange_loop/lib/lagrange/loop/config.ex`, route `coder_entry/2`, batch formation and the two-failure escalation in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` by tier, read the tier in `packages/lagrange_loop/lib/lagrange/loop/launch_window.ex` in place of `{kind:}`, and update `packages/lagrange_loop/test/lagrange/loop/mechanical_tier_test.exs` for `coding-loop/FR-1952/S1` to `S3` (the haiku default, the explicit sonnet setting, escalation to `standard`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `st.coder` applied to every tier.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tier_route_test.exs -- `coding-loop/FR-2157/S4` (the `mechanical` task on `sonnet` from `--model`, not its entry).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tier_route_test.exs test/lagrange/loop/mechanical_tier_test.exs test/lagrange/loop/launch_window_test.exs` green.
- [ ] 3.2 {tier: standard} {tokens: 40000} Write `coding-loop/FR-2158/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/gate_tier_test.exs`; then run a `gate` task's commands in the runner on the check seat, tick it on green and hand red to a `standard` turn.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- a red command ticks the task.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_tier_test.exs -- `coding-loop/FR-2158/S2` (task ticked).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/gate_tier_test.exs` green.
- [ ] 3.3 {tier: standard} {tokens: 20000} Write `coding-loop/FR-2159/S1` first in `packages/lagrange_loop/test/lagrange/loop/tokens_test.exs`; then add the tier to the rows and the tier lines in `packages/lagrange_loop/lib/lagrange/loop/tokens.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tokens.ex -- an escalated task counted under its last tier.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tokens_test.exs -- `coding-loop/FR-2159/S1` (escalation under `standard`).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tokens_test.exs` green.
- [ ] 3.4 {no-behavior: prompt and docs text} {tier: mechanical} {tokens: 8000} Tell the planner prompt to write a `{tier:}` on each task and to keep same-tier tasks adjacent when order allows; document both tables in `packages/gatehouse_openspec/usage-rules/` and `docs/agents/conventions.md`.

## 4. Tier the open tasks

- [ ] 4.1 {needs: person} {no-behavior: a backfill run over four repositories} {tier: mechanical} After landing: run `mix gatehouse.openspec.tier --write` in Lagrange, RESHER, Axonn and Reelsberry, each as its own commit through that repository's gates, and record the tier counts per repository in this change's design.md.

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} {tier: gate} Run `mix format --check-formatted`, `openspec validate route-each-task-by-its-tier --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`, and the precommit gate
