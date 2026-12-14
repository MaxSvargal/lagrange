## 1. Merge by memory as well as time

- [ ] 1.1 The runner records each lane's peak RSS against its test files.
- [ ] 1.2 `ItemMerge` keeps a bin's predicted peak under the lane cap less a margin.
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/item_merge_memory_test.exs` green, placing `testing/FR-1491/S1`.
