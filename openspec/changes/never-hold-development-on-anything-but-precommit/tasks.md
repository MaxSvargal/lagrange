## 1. No landing hold (`coding-loop/FR-10026`, `coding-loop/FR-1959`, `coding-loop/FR-1968`, `coding-loop/FR-10027`)

- [x] 1.1 Write `coding-loop/FR-1959/S2` and `coding-loop/FR-10027/S1` in `packages/lagrange_loop/test/lagrange/loop/invariants_test.exs` and `coding-loop/FR-10026/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/runner_land_push_test.exs`; then remove the hold of `Invariants.main_finding/4`, `Land.held/2` and its callers in `land.ex`, `runner.ex`, `plan_run.ex`, `train.ex` and `steward/host_actions.ex`, and add `HoldLift.retired/0` to the watch's hold pass. {tokens: 40000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/invariants_test.exs,packages/lagrange_loop/test/lagrange/loop/runner_land_push_test.exs --wait 1500` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/land.ex -- the base `queued/5` with `held/2` refuses while a `landing:origin` hold is active.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_land_push_test.exs -- `coding-loop/FR-10026/S1`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- the base `main_finding/4` places `landing:lagrange`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- `coding-loop/FR-1959/S2`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/hold_lift.ex -- `lift/3` without the call to `retired/0`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- `coding-loop/FR-10027/S1`.
- [x] 1.2 Write `coding-loop/FR-10026/S3` in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_train_split_test.exs`, give `coding-loop/FR-850/S7` and `coding-loop/FR-1968/S3` an explicit `base_red: :rerun`, then default `base_red` to `:land` in `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex`. {tokens: 8000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/land_train_split_test.exs test/gatehouse/open_spec/land_main_record_test.exs test/gatehouse/open_spec/land_main_culprit_test.exs` prints `18 passed`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex -- `base_red: :rerun` as the default.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_train_split_test.exs -- `coding-loop/FR-10026/S3`.
- [x] 1.3 {no-behavior: text} Withdraw `gates/FR-011` in `openspec/changes/block-the-next-landing-on-a-red-full-run/proposal.md` and `verification/FR-1124` in `openspec/changes/keep-main-clean-at-each-landing/proposal.md`; write the rule once in the `lagrange-orchestrator` skill ("Holds and waits", `references/holds.md`, `references/lessons.md`). {tokens: 8000} {tier: mechanical}
  Verify: `git grep -n "hold landings\|landing hold" -- packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator` names only the rule.

## 2. The other refusals of the inventory

- [ ] 2.1 {later: replace-prepush-with-an-async-mix-check} Rewrite `coding-loop/FR-355/S3` in `packages/lagrange_loop/test/lagrange/loop/verdict_react_test.exs`: an env red opens the `verdict-env:` item and places no hold, and the run is queued again when the item closes; then `Lagrange.Loop.VerdictReact` keys `waiting` on the item. {tokens: 15000} {tier: standard}
- [ ] 2.2 {later: replace-prepush-with-an-async-mix-check} The queue lander's finish gate (`Gatehouse.OpenSpec.Land.Steps.gate_steps/0`) becomes the merged tree's `precommit`; `land_remote_proof_test.exs` and `watch_train_intake_test.exs` follow. {tokens: 25000} {tier: standard}
- [ ] 2.3 {later: replace-prepush-with-an-async-mix-check} `mix gatehouse.handback` grades the merged tree by `precommit` and no longer refuses on `pending-heavy`; the heavy tiers and the prepush run in the host's `mix check`. {tokens: 30000} {tier: standard}
- [ ] 2.4 {later: replace-prepush-with-an-async-mix-check} A train entry of a `migration: tests` change without a green report lands and opens one fix item for the report (`GO/land/train.ex:203`). {tokens: 10000} {tier: standard}
- [ ] 2.5 {later: replace-prepush-with-an-async-mix-check} The runner's default `finish_gate` becomes `precommit`. {no-behavior: pointer to another change's task} {tier: standard}

## 3. Gates

- [x] 3.1 {no-behavior: gate runs} `openspec validate never-hold-development-on-anything-but-precommit --strict`, `mix openspec.check` and one lane-gate precommit green. {tokens: 5000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
