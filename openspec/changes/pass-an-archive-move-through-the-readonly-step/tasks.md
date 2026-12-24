## 1. The step (`verification/FR-9155`)

- [ ] 1.1 Write `verification/FR-9155/S1` to `S4` in `packages/gatehouse_openspec/test/gatehouse/open_spec/archive_move_test.exs` with git fixtures archived by `Gatehouse.OpenSpec.Archive`, then pass in `Gatehouse.Readonly` the paths an extension's `readonly_written/3` names, answered by `Gatehouse.OpenSpec.ArchiveMove.written/3`. Verify the new test, `readonly_test.exs`, `readonly_person_test.exs` and `readonly_draft_contract_test.exs`. {tokens: 40000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/readonly.ex -- `written/3` skipped every extension's `readonly_written/3`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/archive_move_test.exs:80 (verification/FR-9155/S1, S3)
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_move.ex -- `same?/4` dropped the blob comparison
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/archive_move_test.exs:88 (verification/FR-9155/S2)
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_move.ex -- `synced/5` dropped the comparison with the replayed archive
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/archive_move_test.exs:113 (verification/FR-9155/S4)

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate pass-an-archive-move-through-the-readonly-step --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
