## 1. The thin-task warning (`verification/FR-9146`)

- [ ] 1.1 {tier: standard} {tokens: 20000} Write `verification/FR-9146/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/thin_task_test.exs`; then add the `:thin` warning to `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex`, reusing the path and scenario-id patterns of `Gatehouse.OpenSpec.Tier`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex -- the `{no-behavior:}` exemption dropped.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/thin_task_test.exs -- `verification/FR-9146/S2` (warning reported).
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/thin_task_test.exs` green.
- [ ] 1.2 {no-behavior: prompt text} {tier: mechanical} {tokens: 6000} Tell the planner prompt in `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` to name, on every task it writes, the files it touches and the scenario ids it proves.

## 2. The brief turn (`coding-loop/FR-2164`)

- [ ] 2.1 {tier: deep} {tokens: 60000} Write `coding-loop/FR-2164/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/brief_turn_test.exs` with a stubbed agent; then add the brief prompt to `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`, the `brief:` setting to `packages/lagrange_loop/lib/lagrange/loop/config.ex`, and in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` run the brief turn before a thin `deep` task, check its edit touches only that task's line and only appends, commit it, and re-read the tier.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the coder launched on the tier read before the brief.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/brief_turn_test.exs -- `coding-loop/FR-2164/S1` (coder on `deep`).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/brief_turn_test.exs` green.

## 3. The light reviewer (`coding-loop/FR-2165`)

- [ ] 3.1 {tier: standard} {tokens: 25000} Write `coding-loop/FR-2165/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/tier_route_test.exs`; then add `light_reviewer` to `@roles` and its default in `packages/lagrange_loop/lib/lagrange/loop/config.ex` and pick it in the review launch when every covered task is `gate` or `mechanical` and the change is not `critical`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/config.ex -- the light reviewer picked when any task is `mechanical`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tier_route_test.exs -- `coding-loop/FR-2165/S2` (sonnet reviewer).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tier_route_test.exs` green.
- [ ] 3.2 {no-behavior: docs text} {tier: mechanical} {tokens: 5000} Document `brief:`, `light_reviewer` and `{briefed:}` in `packages/gatehouse_openspec/usage-rules/` and `docs/agents/conventions.md`.

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} {tier: gate} Run `mix format --check-formatted`, `openspec validate brief-thin-tasks-for-sonnet --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`, and the precommit gate.
