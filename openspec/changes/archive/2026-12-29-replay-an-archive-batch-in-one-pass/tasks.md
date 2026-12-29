## 1. Replay

- [x] 1.1 Read the moved files' blobs in batches and write the index and the lock once per replay in `packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_move.ex` and `archive.ex`. Verify `packages/gatehouse_openspec/test/gatehouse/open_spec/archive_move_test.exs` passes unchanged, and that a tree with 55 archives passes the same paths as before.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/archive_move_test.exs` (9 tests green); a tree with 144 archives passed the same 759 paths in 128 s that took 243 s before.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_move.ex:182 -- `moved/5` takes a moved file without comparing its blob
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/archive_move_test.exs:108 -- "a contract file edited in the move blocks"
