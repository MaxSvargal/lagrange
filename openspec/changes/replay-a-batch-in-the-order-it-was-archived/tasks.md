## 1. The replay follows the archives (`verification/FR-10637`, `verification/FR-9202`)

- [x] 1.1 Archive a batch in the order its deltas and the final specs give, for the working tree and for a commit (`verification/FR-10637/S1`, `S2`). {tokens: 60000} {tier: standard}
  Verify: `mix test test/gatehouse/open_spec/archive_order_test.exs test/gatehouse/open_spec/archive_batch_move_test.exs test/gatehouse/open_spec/archive_move_test.exs` in `packages/gatehouse_openspec`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_move.ex -- the batch is archived in name order, as before
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/archive_batch_move_test.exs -- "a batch archived out of name order passes, its changes opened on main"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_order.ex -- the final spec orders no appended requirements
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/archive_order_test.exs -- "each of these pairs is archived in the order that gives the final spec"
- [x] 1.2 Count a change as archived by a commit only when the commit moves its directory into the archive (`verification/FR-9202/S3`). {tokens: 20000} {tier: standard}
  Verify: `mix test test/gatehouse/open_spec/archive_batch_move_test.exs` in `packages/gatehouse_openspec`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_move.ex -- every change with a deleted file counts as archived, as before
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/archive_batch_move_test.exs -- "a file the archive commit deletes in an open change does not count it as archived"
