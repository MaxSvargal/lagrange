## 1. No turn waits on the load (`coding-loop/FR-1917`)

- [x] 1.1 Write `coding-loop/FR-1917/S1` first in `packages/lagrange_loop/test/lagrange/loop/turn_load_test.exs`. It is red on the base, where the second loop's turn waits while the first runs. Then drop `load_per_core:` from `account_turn/3` in `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, and `load_per_core:` and `load_reader:` from `Lagrange.Loop.Reviewer`. Fault-injection plan: pass `st.config[:load_per_core]` again in the runner (caught by FR-1917/S1: no second turn within 30 s, and a `load:` hold placed). {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/turn_load_test.exs test/lagrange/loop/load_admission_test.exs` green (run on 178).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/load_admission.ex -- a turn's admission waits while the load is over load_per_core
  Caught-by: packages/lagrange_loop/test/lagrange/loop/turn_load_test.exs -- "coding-loop/FR-1917/S1 a turn starts beside a running one over the load bound"

## 2. Products first by the host's order (`coding-loop/FR-1918`)

- [ ] 2.1 Write `coding-loop/FR-1918/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/watch_order_test.exs`. S1 and S3 are red on the base, which has no `order`. Then add `order` to `Lagrange.Loop.HostProfile`, `Lagrange.Loop.Limits.order/3` and `behind_wait/1`, the `ctx.order` of `Lagrange.Loop.Watch.tick/2`, the wait clause in `decide/2`, the empty plan list, and the `behind` filter of `over_share/3`. Fault-injection plan: drop the wait clause (caught by S1, `lagrange` starts `l1`); keep plans while behind (caught by S1, the plan list names `l2`); drop the `behind` filter (caught by S3, `resher` starts nothing with the order); rank an unnamed repository 0 (caught by S4); accept a repeated name (caught by S5). {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_order_test.exs test/lagrange/loop/watch_share_test.exs test/host_profile_test.exs` green (run on 178).
- [x] 2.2 Write `coding-loop/FR-1918/S6` first in `packages/lagrange_host/test/loop_host_profile_render_test.exs`, then render the row's `order` in `packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2`. Fault-injection plan: render the list without `to_json` (caught by S6, the profile does not evaluate); render an empty list (caught by S6, the key is present). {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_profile_render_test.exs` green (run on 178).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2 -- the row's order is rendered as an empty list
  Caught-by: packages/lagrange_host/test/loop_host_profile_render_test.exs -- "coding-loop/FR-1918/S6 the row's order reaches the host profile as a list of names"

## 3. Person and gates

- [ ] 3.1 {person} {no-behavior: deletion of dead code} Delete `packages/lagrange_loop/lib/lagrange/loop/load_admission.ex`, the `:load_per_core` and `:load_reader` options of `Lagrange.Loop.Accounts.turn/3`, and `load_admission_test.exs`, `load_admission_aged_test.exs` and the turn tests of `load_admission_steal_test.exs` (keep its `HostProfile.steal/2` and `on_host/2` cases), and mark `coding-loop/FR-412`, `FR-413` and `FR-605` removed in this delta. A person does this, because `test_integrity` refuses an agent's test deletion. Verify: `mix precommit` green. {tier: standard}
- [ ] 3.2 {no-behavior: gate runs; no logic} Run `MIX_ENV=test mix compile --warnings-as-errors`, `mix openspec.check`, `mix gatehouse.openspec.ids` and the 178 `step:affected` gate. Verify each exits 0. {tokens: 10000} {tier: standard}
