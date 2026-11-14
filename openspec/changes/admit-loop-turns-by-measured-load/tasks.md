## 1. Measure

- [ ] 1.1 On the server and the workstation record `uptime` and `systemd-cgtop` (or `top -l 2`) every minute for an hour during a proof with the loops running, and put the table in design.md with `MEASURED <date>`. {no-behavior: measurement only}

## 2. Admission

- [x] 2.1 Write `coding-loop/FR-412/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/load_admission_test.exs` with an injected load reader; S1 is red on the base, which starts the turn. Then add the reader (design D1), the wait (D2, D3) and the status line. Verify S1 to S3 and `accounts_test.exs`. Oracle: a check that also blocks the first turn fails S3.
  Verify: `load_admission_test.exs` S1 to S3 and `accounts_test.exs` pass (15 tests); on the base S1 and S2 fail (no load read, the turn starts).
  Fault-injection: (a) the idle skip `running == 0` dropped, so the first turn is checked too; (b) the comparison `reading.load > bound` replaced by `false`; (c) the hold's `lift` on admission removed.
  Caught-by: (a) `coding-loop/FR-412/S3` fails; (b) `coding-loop/FR-412/S1` and `S2` fail; (c) `coding-loop/FR-412/S2` fails (status still says `waiting: load`).
- [ ] 2.2 After 2.1, write `coding-loop/FR-413/S1` first in the same file; red on the base. Then add the proof clause (design D4). Verify it.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate admit-loop-turns-by-measured-load --strict`. Verify each exits 0. {no-behavior: gate runs}
