## 1. The class and the installs of the loop host's mix (`deployment/FR-2040`, `deployment/FR-2041`)

- [x] 1.1 The code and its tests landed as the hotfix of lane lgloopflow2-1205 (4c418349e7: `lagrange-mix`, the two
  tests "a run asks the lane gate for the class LAGRANGE_MIX_CLASS names, lane by default" and "local.hex, local.rebar
  and archive tasks run here with the real mix" in `packages/lagrange_host/test/loop_host_mix_test.exs`). Tag them with
  `deployment/FR-2040/S1` and `deployment/FR-2041/S1`.
  Verify: `mix test test/loop_host_mix_test.exs` in packages/lagrange_host passes.
  Verified: `--only scenario:deployment/FR-2040/S1 --only scenario:deployment/FR-2041/S1` 2 passed; the whole file
  is 21/28 on macOS, its 7 fallback tests needing `flock`, which macOS lacks (base finding).
  Fault-injection: `packages/lagrange_host/test/loop_host_mix_test.exs` -- none, the task only tags existing tests (no behaviour change).
  Caught-by: `packages/lagrange_host/test/loop_host_mix_test.exs` -- `mix gatehouse.openspec.check` scenario links.

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate send-a-mix-run-in-its-callers-seat-class --strict`. Verify each exits 0. {no-behavior: gate runs} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
