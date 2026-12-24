## 1. The hint and the refusal (target: 0 --from hints for a gone branch, 0 stack traces)

- [ ] 1.1 Test first: `coding-loop/FR-1598/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/from_hint_test.exs`, both red on the base. Then add one `from_hint/3` helper that checks the branch, use it in the six modules, and rescue the `ArgumentError` of `from/3` into a `Mix.raise` line in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`. Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/from_hint_test.exs --max-cases 2` green. Oracle: the base's inbox line holds `--from` for a gone branch and fails S1. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/watch.ex` -- leave one hint site unchecked; S1 finds `--from`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/from_hint_test.exs` (`coding-loop/FR-1598/S1`).
  Fault-injection: `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` -- drop the rescue; S2 sees a stack trace.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/from_hint_test.exs` (`coding-loop/FR-1598/S2`).

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate offer-from-only-for-a-loop-whose-branch-exists --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
