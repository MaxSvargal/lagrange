## 1. Read the cause

- [ ] 1.1 Write `coding-loop/FR-809/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/host_park_class_test.exs` over park rows built in the store; S1, S2, S4 and S5 are red on the base. Then add the reason-to-class function to `Lagrange.Loop.StreamCost`. Oracle: a classifier that reads every timeout as host fails S3. {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/host_park_class_test.exs` green, S1, S2, S4 and S5 red on the base.

## 2. Count the classes

- [ ] 2.1 After 1.1, write `coding-loop/FR-1502/S1` first in `packages/lagrange_loop/test/lagrange/loop/host_park_counts_test.exs`, then add the per-class counts to the host item in `Lagrange.Loop.Steward`. Oracle: a total count with no class fails S1. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/host_park_counts_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate classify-host-parks-by-refusal-timeout-and-db --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
