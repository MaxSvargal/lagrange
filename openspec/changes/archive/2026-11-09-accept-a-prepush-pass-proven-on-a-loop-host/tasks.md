## 1. The import

- [x] 1.1 Write `testing/FR-1111/S1` to `S4` first in `packages/gatehouse/test/gatehouse/pass_import_test.exs` through the `runner:` seam, over a fixture git repository; all red on `main`, where no import exists. Then add `Gatehouse.PassImport`, `mix gatehouse.passed.import`, and make `Gatehouse.Gates.clean_head/1` public (`@doc false`). Verify S1 to S4 and `push_record_test.exs`. Oracle: the local record holds `prepush<TAB>C<TAB>tree<TAB>from:<target>` and `mix gatehouse.passed prepush C` exits 0; a tree-blind import passes S1 and fails S2, a clean-blind one fails S3.
  Fault-injection: packages/gatehouse/lib/gatehouse/pass_import.ex -- `check_row/5` accepted any row for the commit regardless of tree, and separately `check_clean/3` returned `:ok` always; each variant turned the test file red (5 of 6 passed) and the restored file passed 6 of 6.
  Caught-by: packages/gatehouse/test/gatehouse/pass_import_test.exs -- "a remote row with another tree is refused" and "a tracked change in the local tree is refused before ssh runs".
- [x] 1.2 Name the import in `mix gatehouse.passed`'s refusal and add the line to `docs/agents/gates.md` with `(check: packages/gatehouse/test/gatehouse/pass_import_test.exs)`. Verify `push_record_test.exs` (the refusal still names `mix prepush` and the commit) and `mix precommit`.
  {no-behavior: message text and documentation}
