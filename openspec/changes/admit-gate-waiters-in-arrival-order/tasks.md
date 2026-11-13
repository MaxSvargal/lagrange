## 1. Order

- [ ] 1.1 Write `testing/FR-1277/S1` to `S3` first in `packages/gatehouse/test/gatehouse/heavy_order_test.exs` with OS processes, one seat and a temp queue directory; S1 is red on the base, where the fastest retry wins. Then make `hold/3` take a ticket (design D1 to D3). Verify S1 to S3 and `heavy_run_test.exs`. Oracle: a ticket sorted newest first gives the seat to C in S1.
- [ ] 1.2 After 1.1, run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate admit-gate-waiters-in-arrival-order --strict`. Verify that each exits 0. {no-behavior: gate runs}
