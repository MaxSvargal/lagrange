## 1. Measure

- [x] 1.1 On the server and the workstation record `uptime` and `systemd-cgtop` (or `top -l 2`) every minute for an hour during a proof with the loops running, and put the table in design.md with `MEASURED <date>`. {no-behavior: measurement only}
  Verify: design.md, "Measurement", holds the table of 60 samples per host from 2026-11-14 15:30 to 16:31 UTC with its conditions.

## 2. Admission

- [x] 2.1 Write `coding-loop/FR-412/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/load_admission_test.exs` with an injected load reader; S1 is red on the base, which starts the turn. Then add the reader (design D1), the wait (D2, D3) and the status line. Verify S1 to S3 and `accounts_test.exs`. Oracle: a check that also blocks the first turn fails S3.
  Verify: `load_admission_test.exs` S1 to S3 and `accounts_test.exs` pass (15 tests); on the base S1 and S2 fail (no load read, the turn starts).
  Fault-injection: (a) the idle skip `running == 0` dropped, so the first turn is checked too; (b) the comparison `reading.load > bound` replaced by `false`; (c) the hold's `lift` on admission removed.
  Caught-by: (a) `coding-loop/FR-412/S3` fails; (b) `coding-loop/FR-412/S1` and `S2` fail; (c) `coding-loop/FR-412/S2` fails (status still says `waiting: load`).
- [x] 2.2 After 2.1, write `coding-loop/FR-413/S1` first in the same file; red on the base. Then add the proof clause (design D4). Verify it.
  Verify: `load_admission_test.exs` passes (4 tests) with `accounts_test.exs`; before the clause `coding-loop/FR-413/S1` failed (the turn started at load 5 under the bound 8). `HostProfile.reading/0` on the workstation read `proof: true` while an Axonn `mix prepush` held the heavy-run seat.
  Fault-injection: the halving `if(reading.proof, do: 2, else: 1)` replaced by `1` in both branches.
  Caught-by: `coding-loop/FR-413/S1` fails (the turn starts at load 5 with an active proof).

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate admit-loop-turns-by-measured-load --strict`. Verify each exits 0. {no-behavior: gate runs}
  Verify: `mix gatehouse.openspec.ids` (0 collisions), `mix openspec.check` and `openspec validate --strict` exit 0; `mix precommit` is green except `loop.rehearsal`, which needs a signed-in agent CLI and fails on the workstation (MatchError in `Rehearsal.sandbox/1`); it runs on the host prepush.
