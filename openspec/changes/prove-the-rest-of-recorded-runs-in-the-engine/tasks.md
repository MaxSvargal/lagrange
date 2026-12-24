## 1. The proofs

- [ ] 1.1 Write `engine/FR-624/S1` in `packages/lagrange_engine/test/lagrange/engine/recorded_run_modes_test.exs`, replaying with the stage's prompt version raised (design D2). Verify the test passes, and fails when `Recording.miss/2` in `packages/lagrange_engine/lib/lagrange/engine/executor/recording.ex` returns every component. {tokens: 12000} {tier: standard}
  Fault-injection plan: packages/lagrange_engine/lib/lagrange/engine/executor/recording.ex -- `differing/2` returns every component: S1 fails on the list
- [ ] 1.2 Write `engine/FR-624/S2` in the same file, comparing each stage's account between the recorded and replayed runs and the tenant's spend before recording, after recording and after replay. Verify the test passes. {after: 1.1} {tokens: 12000}
  Fault-injection plan: packages/lagrange_engine/lib/lagrange/engine/changes/record_invocation.ex -- count a replayed invocation's cost: S2 fails on the spend after replay

## 2. Gates

- [ ] 2.1 Run the lane gate and `mix openspec.check`. Verify each exits 0. {after: 1.2} {no-behavior: gate runs} {tokens: 5000} {tier: standard}
