## 1. Route the lane push here

- [ ] 1.1 Write `deployment/FR-2203/S1` and `S2` first in `packages/lagrange_host/test/loop_host_mix_local_test.exs` with the shim's fake seat, red on the base, which sends the push to the seat. Then put `gatehouse.lane.push` on the local VM route of design D1 in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix` and name it in the header comment. Fault-injection plan: match `gatehouse.lane*`, sending `lane.note` here too; a sibling case that sends `lane.note` to the seat fails. Oracle: running the push with the real mix here, uncompiled, fails S1 on the fake seat's build call. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_mix_local_test.exs test/loop_host_mix_test.exs` green.

## 2. Gates

- [ ] 2.1 Run `mix openspec.check` and `openspec validate push-a-lane-from-its-own-worktree --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000} {tier: standard}
