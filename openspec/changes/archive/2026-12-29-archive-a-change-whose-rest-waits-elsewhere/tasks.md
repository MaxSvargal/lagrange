## 1. The runner and status (`coding-loop/FR-10298`, `coding-loop/FR-10299`)

- [x] 1.1 `Lagrange.Loop.Followup.rest/2` and `write/5` move the held tasks of a change into `<change>-followup`; `Lagrange.Loop.Blocked.change_holds/2` names the runs held on a change; the runner's `finish/3` splits and archives in `packages/lagrange_loop/lib/lagrange/loop/runner.ex`; scenarios `coding-loop/FR-10298/S1` and `coding-loop/FR-10298/S2` in `packages/lagrange_loop/test/lagrange/loop/rest_elsewhere_test.exs`. {tokens: 30000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:1255 -- the `rest_elsewhere/4` clause of `finish/3` never taken
  Caught-by: packages/lagrange_loop/test/lagrange/loop/rest_elsewhere_test.exs:73 -- coding-loop/FR-10298/S1
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/rest_elsewhere_test.exs` green.
- [x] 1.2 `Lagrange.Loop.Status.archive_ready_lines/1` and the `Archive-ready:` block of the report, one query for the last finish event of each change; scenario `coding-loop/FR-10299/S1`. {tokens: 15000} {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/status.ex:715 -- a change whose rest waits elsewhere left out of the list
  Caught-by: packages/lagrange_loop/test/lagrange/loop/rest_elsewhere_test.exs:120 -- coding-loop/FR-10299/S1
  Verify: as 1.1.

## 2. The readonly step and an archive commit (`verification/FR-9202`)

- [x] 2.1 `Gatehouse.OpenSpec.ArchiveMove.written/3` passes the paths only an archive commit changed when the archive replayed on its parent writes them; scenarios `verification/FR-9202/S1` and `verification/FR-9202/S2` in `packages/gatehouse_openspec/test/gatehouse/open_spec/archive_move_test.exs`. {tokens: 20000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_move.ex:56 -- the staged archive over HEAD left out of the replay, as the loop finish's pre-commit sees it
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/archive_move_test.exs:173 -- verification/FR-9202/S1, the staged archive of a branch-added contract test and a new capability spec
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/archive_move_test.exs` green.

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate archive-a-change-whose-rest-waits-elsewhere --strict`. Verify each exits 0. {tokens: 5000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
