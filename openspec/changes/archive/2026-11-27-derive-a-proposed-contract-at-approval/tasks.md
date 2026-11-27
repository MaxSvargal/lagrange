## 1. Derivation (`verification/FR-1395`)

- [x] 1.1 Write `verification/FR-1395/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_derive_test.exs` over a tmp OpenSpec tree, red on the base (the FR-1187 refusal). Then derive the file before the FR-1187 check. Oracle: approving without writing the file keeps S1 red. {tokens: 40000}
  Verify: `mix test test/gatehouse/open_spec/approve_derive_test.exs` from packages/gatehouse_openspec passes, red on the base.
  Fault-injection: every scenario placed in the first Verify path
  Caught-by: verification/FR-1395/S2

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
