## 1. The seat tells the truth

- [ ] 1.1 Write `testing/FR-935/S21` to `S24` first in `packages/gatehouse/test/gatehouse/heavy_run_liveness_test.exs` with OS processes, a fake step and an injected clock; S21 is red on the base, where the record is written once. The test never sleeps (the `sleep` source rule, `docs/agents/testing-practices.md` P3): it waits on events. Each OS process is a `Port` and the test waits with `assert_receive({^port, {:data, {:eol, line}}}, timeout)` on the line the process prints after it acts (the fake step's output line, the holder's "record written" line, the waiter's reprint line), as `host_heavy_seat_test.exs` does; the 15-second refresh, the one-minute reprint and the silent threshold are reached by moving the injected clock, never by waiting for wall time; a stale record's removal is awaited on the reader's "removed" line, after `System.cmd("kill", ...)` of the holder and an `assert_receive` of its port's `{:exit_status, _}`. Then add `step` and `output_at` to `Records`, the 15-second refresh, the one-minute reprint, `GATEHOUSE_HEAVY_SILENT_MINUTES` and the reader's removal of stale records (design D1 to D3). Verify the new test and the existing `heavy_run` tests.
- [ ] 1.2 After 1.1, write `testing/FR-1275/S1` to `S4` first in `packages/gatehouse/test/gatehouse/gate_marker_test.exs`; S1 is red on the base. Then add the worktree marker to `mix gatehouse.run` and `mix prepush` (design D4). Verify the test.
- [ ] 1.3 After 1.2, write `testing/FR-1276/S1` to `S3` first in `packages/gatehouse/test/gatehouse/gate_log_test.exs`; S1 is red on the base. Then add the per-run log path (design D5). Verify the test.

## 2. The protocol

- [ ] 2.1 After 1.3, write `verification/FR-1258/S1` and `S2` first, then add the gate-log section to `lagrange-lane-protocol` and its installed copies. Verify the skill tests.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-the-gate-seat-honest --strict`. Verify that each exits 0. {no-behavior: gate run}
