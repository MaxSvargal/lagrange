## 1. Supersede the class change

- [x] 1.1 {no-behavior: removes a superseded change; no logic} {tier: mechanical} {tokens: 8000} Remove `openspec/changes/pick-the-model-and-effort-by-task-class/` and repoint the citations in `openspec/changes/keep-loop-agents-silent-until-the-handoff/`, `openspec/changes/record-agent-work-in-one-event-shape/design.md` and `openspec/changes/report-cost-speed-and-quality-each-week/` to `route-each-task-by-its-tier`.
  Verify: `mix openspec.check` green.

## 2. The marker and its assignment (`verification/FR-9144`, `verification/FR-9145`)

- [x] 2.1 {tier: standard} {tokens: 30000} Write `verification/FR-9144/S1`, `S2` and `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/task_tier_test.exs`; then add `tiers:` to the defaults of `packages/gatehouse_openspec/lib/gatehouse/open_spec.ex`, the unknown-tier finding to the tree check, the `:tier` kind and the duplicate-marker warning to `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex`, and make the marker reader of `packages/lagrange_loop/lib/lagrange/loop/tasks.ex` skip braces inside backticks.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tasks.ex -- a backticked brace read as a marker.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_tier_test.exs -- `verification/FR-9144/S3` (tier read from the quoted text).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_tiers.ex -- the tier list read from the defaults, not the settings (the tree check holds the list; readiness only warns on a missing tier).
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_tier_test.exs -- `verification/FR-9144/S2` (`deep` not reported).
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/task_tier_test.exs` green.
- [x] 2.2 {tier: standard} {tokens: 40000} Write `verification/FR-9145/S1` and `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/task_tier_test.exs` and `S2` in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_tier_test.exs`; then add `Gatehouse.OpenSpec.Tier` (`assign/2`, `write/2`; the `deep` rule reads `openspec: [deep_capabilities:, tenant_fields:]` and raises a lower carried tier), call it from `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex` before the commit, and add `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.tier.ex`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/tier.ex -- an existing tier marker replaced by the rule's.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_tier_test.exs -- `verification/FR-9145/S1` (2.3 becomes `standard`).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/tier.ex -- a carried `standard` kept when the `deep` rule matches.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_tier_test.exs -- `verification/FR-9145/S1` (2.6 stays `standard`).
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/task_tier_test.exs test/gatehouse/open_spec/approve_tier_test.exs` green.

## 3. The loop routes by tier (`coding-loop/FR-2157` to `coding-loop/FR-2159`)

- [x] 3.1 {tier: deep} {tokens: 60000} Write `coding-loop/FR-2157/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/tier_route_test.exs`, S1 loading the shipped defaults through config; then add the `tiers:` table and its defaults, the `standard_reviewer` role with its independence check, and drop the `mechanical` key's default in `packages/lagrange_loop/lib/lagrange/loop/config.ex`, pick the reviewer entry by the highest tier last run, route `coder_entry/2`, batch formation, `--model` and the two-failure escalation counted per task and tier from the event log in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` by tier, read the tier in `packages/lagrange_loop/lib/lagrange/loop/launch_window.ex` in place of the kind marker and never fall back to a dearer model, and update `packages/lagrange_loop/test/lagrange/loop/mechanical_tier_test.exs` for `coding-loop/FR-1952/S1` to `S3` (the haiku default, the explicit sonnet setting, escalation to `standard`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `st.coder` applied to every tier.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tier_route_test.exs -- `coding-loop/FR-2157/S4` (the `mechanical` task on `sonnet` from `--model`, not its entry).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the escalation count kept in memory only.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tier_route_test.exs -- `coding-loop/FR-2157/S4` (no `deep` turn after the restart).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/config.ex -- one opus reviewer for every change.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tier_route_test.exs -- `coding-loop/FR-2157/S1` (independence error at load).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tier_route_test.exs test/lagrange/loop/mechanical_tier_test.exs test/lagrange/loop/launch_window_test.exs test/lagrange/loop/standing_config_test.exs` green.
- [x] 3.2 {tier: standard} {tokens: 40000} Write `coding-loop/FR-2158/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/gate_tier_test.exs`; then run a `gate` task's allowlisted commands in the runner without a shell on the check seat, tick it on green through the task commit, hand red to a `standard` turn, and send other text to a `mechanical` turn with a `gate_text` event.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- a red command ticks the task.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_tier_test.exs -- `coding-loop/FR-2158/S2` (task ticked).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the task text run through a shell.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_tier_test.exs -- `coding-loop/FR-2158/S3` (the `rm` command runs).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/gate_tier_test.exs` green.
- [x] 3.3 {tier: standard} {tokens: 20000} Write `coding-loop/FR-2159/S1` first in `packages/lagrange_loop/test/lagrange/loop/tokens_test.exs`; then add the tier and role to the rows and the tier lines, coder turns only, with cost per closed task when `turn` events carry `cost`, in `packages/lagrange_loop/lib/lagrange/loop/tokens.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tokens.ex -- an escalated task counted under its last tier.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tokens_test.exs -- `coding-loop/FR-2159/S1` (escalation under `standard`).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tokens_test.exs` green.
- [x] 3.4 {no-behavior: prompt and docs text} {tier: mechanical} {tokens: 8000} Tell the planner prompt to write a tier marker on each task, with a `Verify:` line of allowlisted commands on each gate task, and to keep same-tier tasks adjacent when order allows; document both tables in `packages/gatehouse_openspec/usage-rules/` and `docs/agents/conventions.md`.

## 4. Tier the open tasks

- [x] 4.1 {needs: person} {no-behavior: a backfill run over four repositories} {tier: mechanical} After landing: run `mix gatehouse.openspec.tier --write` in Lagrange, RESHER, Axonn and Reelsberry, each as its own commit through that repository's gates, and record the tier counts per repository in this change's design.md. {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 5. Gates

- [x] 5.1 {no-behavior: gate runs; no logic} {tier: gate} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate route-each-task-by-its-tier --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
