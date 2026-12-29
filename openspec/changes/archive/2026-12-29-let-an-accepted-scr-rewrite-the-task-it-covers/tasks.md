## 1. The rule

- [x] 1.1 Write `verification/FR-1135/S1` to `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_test.exs`, over the file's work-branch fixture with SCR files under `openspec/changes/grade/scr/`; S1 and S2 are red on `main`, where every text change is a finding. Then add `Gatehouse.OpenSpec.Scr` and the sanctioned anchors by design D1 to D3. Verify S1 to S5 and every existing `task_ledger_test.exs` test. Oracle: reading the SCR from the working tree for an agent passes S2 and fails S3; treating PersonQueue's "decided" as accepted fails S5.
  `Gatehouse.OpenSpec.Scr` reads `Covers:` and acceptance; `TaskLedger.run/2` computes the sanctioned anchors once per run and drops a changed-text finding whose anchor is among them. S1 and S2 were red before the change (each reported task 2.3); 16 tests pass after it, with `person_queue_test.exs` unchanged.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/scr.ex -- `Scr.read/4` reading the working tree for `:agent`; S3 fails.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/scr.ex -- `@accepted` widened to PersonQueue's decided rule; S5 fails.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_test.exs -- `task_ledger_test.exs`

## 2. Gates

- [x] 2.1 Run `mix precommit` on `lane/wave-risks` and verify `task_ledger` no longer reports tasks 8.2, 2.3 and 4.3 of the three accepted SCRs there; run `openspec validate let-an-accepted-scr-rewrite-the-task-it-covers --strict` and `mix gatehouse.openspec.ids`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
