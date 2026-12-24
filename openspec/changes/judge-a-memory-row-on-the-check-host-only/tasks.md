## 1. Rows with a host kind (target: 0 loop commits refused by a check-host row)

- [ ] 1.1 Test first: `verification/FR-1587/S1` and `S2` in `packages/gatehouse/test/gatehouse/memory_host_kind_test.exs`. S1 is red on the base, which fails the 163 MB peak. Then add the kind to the row format and to the judgement in `packages/gatehouse/lib/gatehouse/memory.ex`, and to `mix gatehouse.memory --write`. Verify: `cd packages/gatehouse && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/gatehouse/memory_host_kind_test.exs --max-cases 2` green. Oracle: the base fails a loop-host peak against a check row and fails S1. {tier: standard}
  Fault-injection: `packages/gatehouse/lib/gatehouse/memory.ex` -- ignore the kind; S1 fails the step.
  Caught-by: `packages/gatehouse/test/gatehouse/memory_host_kind_test.exs` (`verification/FR-1587/S1`).
  Fault-injection: `packages/gatehouse/lib/gatehouse/memory.ex` -- never judge; S2 sees no failure.
  Caught-by: `packages/gatehouse/test/gatehouse/memory_host_kind_test.exs` (`verification/FR-1587/S2`).

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate judge-a-memory-row-on-the-check-host-only --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
