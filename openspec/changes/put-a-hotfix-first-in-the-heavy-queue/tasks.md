## 1. Admission (`testing/FR-1499`)

- [x] 1.1 Write `testing/FR-1499/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_run/hotfix_queue_test.exs` over a tmp queue directory, red on the base. Then carry `hotfix: true` from `--hotfix` into the ticket, order `next/1` by it, and mark it in `status`. Oracle: oldest-first admission keeps S1 red. {tokens: 40000}
  Verify: `mix test test/gatehouse/heavy_run/hotfix_queue_test.exs` from packages/gatehouse passes (2 tests); S1 is red when admission ignores the mark (oldest first).
  Fault-injection: `next/1` ignores the hotfix mark
  Caught-by: testing/FR-1499/S1

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
