## 1. The workstation seat (`coding-loop/FR-2034`)

- [ ] 1.1 Write `coding-loop/FR-2034/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/hosts_workstation_seat_test.exs` with a fixture hosts file, a fixture host admission and an injected load reader; S1 is red on the base, which has no `--host auto`. Then add the seat fields to `packages/lagrange_loop/lib/lagrange/loop/hosts.ex` and `--host auto` to the run command in `packages/lagrange_loop/lib/lagrange/loop/commands.ex`. Oracle: the started run's host, the `lane` ledger entry and the `hosts --json` row. Fault-injection plan: compare the raw load with the bound instead of load per core (caught by S2 on a 14-core fixture); start on the seat while the host admits (caught by S1's host-admits variant). {tokens: 50000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/hosts_workstation_seat_test.exs` green on 178; S1 to S3 pass.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate seat-loop-runs-on-the-workstation-under-a-load-bound --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
