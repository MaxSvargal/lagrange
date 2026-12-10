## 1. The thin-task warning (`verification/FR-9146`)

- [x] 1.1 {tier: standard} {tokens: 20000} Write `verification/FR-9146/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/thin_task_test.exs`; then add the `:thin` warning to `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex`, reusing the path and scenario-id patterns of `Gatehouse.OpenSpec.Tier`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex -- the no-behavior exemption dropped.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/thin_task_test.exs -- `verification/FR-9146/S2` (warning reported).
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/thin_task_test.exs` green.
- [x] 1.2 {no-behavior: prompt text} {tier: mechanical} {tokens: 6000} Tell the planner prompt in `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` to name, on every task it writes, the files it touches and the scenario ids it proves.

## 2. The brief turn (`coding-loop/FR-2164`)

- [x] 2.1 {tier: deep} {tokens: 60000} Write `coding-loop/FR-2164/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/brief_turn_test.exs` with a stubbed agent; then add the brief prompt to `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`, the `brief:` setting to `packages/lagrange_loop/lib/lagrange/loop/config.ex`, and in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` run the brief turn before a thin `deep` task under the planner entry's limits, check its edit (only `tasks.md`, only that task, every old word kept, tier `standard` or `deep`) or discard it with `brief_rejected`, count brief attempts per task from the event store (at most two), keep a kept edit uncommitted in the worktree for the task's own commit, re-read the tier, and count brief tokens under the tier `brief` in the `coding-loop/FR-2159` figures.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:2377 -- the coder launched on the tier read before the brief (`start_sized` given the task as picked, the brief run for its side effect only).
  Caught-by: packages/lagrange_loop/test/lagrange/loop/brief_turn_test.exs:49 -- `coding-loop/FR-2164/S1` (coder launched on opus/high, sonnet/medium expected).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:2462 -- the edit check skipped (`brief_check` replaced by `{:kept, task}`).
  Caught-by: packages/lagrange_loop/test/lagrange/loop/brief_turn_test.exs:168 -- `coding-loop/FR-2164/S4` (task 2.2 rewritten, no `brief_rejected`); also :49 and :195.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:2474 -- the brief edit committed before the coder turn (`git commit -qam brief` in the kept outcome).
  Caught-by: packages/lagrange_loop/test/lagrange/loop/brief_turn_test.exs:49 -- `coding-loop/FR-2164/S1` (the coder's HEAD differs from the brief's).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/brief_turn_test.exs` green.

## 3. The light reviewer (`coding-loop/FR-2165`)

- [x] 3.1 {tier: standard} {tokens: 25000} Write `coding-loop/FR-2165/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/tier_route_test.exs`; then add `light_reviewer` to `@roles` and its default in `packages/lagrange_loop/lib/lagrange/loop/config.ex` and pick it in the review launch when every covered task last ran at `gate` or `mechanical` and the change is not `critical`; refuse a `light_reviewer` on the `mechanical` entry's model in `independent!`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:1218 -- the light reviewer picked when any task is `mechanical` (`Enum.all?` turned `Enum.any?` in `light_review?`; the pick lives in the runner's review launch, the role and default in `config.ex`).
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tier_route_test.exs:248 -- `coding-loop/FR-2165/S2` (sonnet/medium reviewer, opus/medium expected); also :60 and :264.
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tier_route_test.exs` green.
- [ ] 3.2 {no-behavior: docs text} {tier: mechanical} {tokens: 5000} Document `brief:`, `light_reviewer` and the briefed marker in `packages/gatehouse_openspec/usage-rules/` and `docs/agents/conventions.md`.

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} {tier: gate} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate brief-thin-tasks-for-sonnet --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
