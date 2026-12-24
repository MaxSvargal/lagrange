## 1. Green follows a train's proved tree (`deployment/FR-1950`)

- [ ] 1.1 Write `deployment/FR-1950/S1` to `S3` first in `packages/lagrange_host/test/loop_host_trainq_green_move_test.exs`, driving the new step of `lagrange-trainq` against a bare fixture mirror and a fixture verdict stream; S1 is red on the base, where the train never moves green. Then add the step after the main push in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq`. Oracle: the fixture mirror's `refs/heads/green` and the stream rows. Fault-injection plan: drop the tree comparison (caught by S2); drop the old value of `update-ref` (caught by S3). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_trainq_green_move_test.exs` green on 178; S1 to S3 pass.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate move-green-to-the-tree-a-train-proved --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
