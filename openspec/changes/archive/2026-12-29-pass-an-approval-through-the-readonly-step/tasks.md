## 1. The step (`verification/FR-9156`)

- [x] 1.1 Write `verification/FR-9156/S1` to `S4` in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_replay_test.exs` with git fixtures approved by `Gatehouse.OpenSpec.Approve`, then answer `Gatehouse.OpenSpec.readonly_written/3` with `Gatehouse.OpenSpec.ApproveReplay.written/3` too. Verify the new test, `archive_move_test.exs` and the gatehouse `readonly_test.exs`. {tokens: 40000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve_replay.ex:63 -- the replay skipped `Approve.approve/3`, comparing with the parent as it was
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_replay_test.exs:75 (verification/FR-9156/S1), approve_replay_test.exs:110 (S4)
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve_replay.ex:92 -- `same?/4` dropped the blob comparison with the replay
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_replay_test.exs:85 (verification/FR-9156/S2)
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve_replay.ex:35 -- `change/2` counted `archive/` as an open change, together with the `same?/4` fault above
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_replay_test.exs:97 -- `verification/FR-9156/S3`

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate pass-an-approval-through-the-readonly-step --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
