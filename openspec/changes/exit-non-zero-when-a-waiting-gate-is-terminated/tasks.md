## 1. The status

- [x] 1.1 Write `testing/FR-1278/S1` and `S2` first in `packages/gatehouse/test/gatehouse/gate_term_test.exs` with an OS process and `kill -TERM`; S1 is red on the base, which exits 0. Then handle the signal (design D1, D2). Verify S1, S2 and `heavy_run_test.exs`. Oracle: a handler that halts with 0 passes the message check and fails the status check. {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex:1245 -- the SIGTERM handler halts with 0 instead of 143
  Caught-by: packages/gatehouse/test/gatehouse/gate_term_test.exs:101 -- testing/FR-1278/S1 and S2 fail on the exit status
- [ ] 1.2 After 1.1, run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate exit-non-zero-when-a-waiting-gate-is-terminated --strict`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
