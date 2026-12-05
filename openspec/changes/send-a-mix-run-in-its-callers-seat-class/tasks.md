## 1. The class and the installs of the loop host's mix (`deployment/FR-2040`, `deployment/FR-2041`)

- [ ] 1.1 The code and its tests landed as the hotfix of lane lgloopflow2-1205 (4c418349e7: `lagrange-mix`, the two
  tests "a run asks the lane gate for the class LAGRANGE_MIX_CLASS names, lane by default" and "local.hex, local.rebar
  and archive tasks run here with the real mix" in `packages/lagrange_host/test/loop_host_mix_test.exs`). Tag them with
  `deployment/FR-2040/S1` and `deployment/FR-2041/S1`.
  Verify: `mix test test/loop_host_mix_test.exs` in packages/lagrange_host passes.

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate send-a-mix-run-in-its-callers-seat-class --strict`. Verify each exits 0. {no-behavior: gate runs}
